use super::*;

use std::{borrow::Cow, cell::UnsafeCell, time::Duration};

use core::marker::PhantomData;

use libafl::{
    corpus::Testcase,
    events::{Event, EventFirer},
    executors::ExitKind,
    feedbacks::Feedback,
    monitors::{AggregatorOps, UserStats, UserStatsValue},
    observers::ObserversTuple,
    state::{HasExecutions, HasStartTime, State},
    Error, HasMetadata, SerdeAny,
};
use libafl_bolts::{current_time, Named};
use serde::{Deserialize, Serialize};
use std::sync::{
    atomic::{AtomicUsize, Ordering},
    OnceLock,
};

static A3_TRACE_LIMIT: OnceLock<usize> = OnceLock::new();
static A3_TRACE_COUNT: AtomicUsize = AtomicUsize::new(0);

fn a3_trace_decision(
    depth_before: usize,
    stale_streak: usize,
    max_patience: usize,
    depth_step: usize,
    reset_required: bool,
    depth_after: usize,
) {
    let limit = *A3_TRACE_LIMIT.get_or_init(|| {
        std::env::var("A3_TRACE_LIMIT")
            .ok()
            .and_then(|value| value.parse::<usize>().ok())
            .unwrap_or(0)
            .min(100)
    });

    if limit == 0 || A3_TRACE_COUNT.load(Ordering::Relaxed) >= limit {
        return;
    }

    let index = A3_TRACE_COUNT.fetch_add(1, Ordering::Relaxed);

    if index < limit {
        eprintln!(
            "A3_TRACE index={} policy={} changed=false depth_before={} \
             streak={} max_patience={} depth_step={} decision={} depth_after={}",
            index,
            if max_patience == 1 { "B0" } else { "H1" },
            depth_before,
            stale_streak,
            max_patience,
            depth_step,
            if reset_required { "RESET" } else { "RETAIN" },
            depth_after,
        );
    }
}

// Separate diagnostic limit for non-fresh PLC states.
static A3_MEMORY_TRACE_LIMIT: OnceLock<usize> = OnceLock::new();
static A3_MEMORY_TRACE_COUNT: AtomicUsize = AtomicUsize::new(0);

fn a3_memory_limit() -> usize {
    *A3_MEMORY_TRACE_LIMIT.get_or_init(|| {
        std::env::var("A3_MEMORY_TRACE_LIMIT")
            .ok()
            .and_then(|value| value.parse::<usize>().ok())
            .unwrap_or(0)
            .min(30)
    })
}

// Capture persistent bytes only when State differs from its fresh value.
fn a3_capture_nonfresh_state() -> Option<Vec<u8>> {
    let limit = a3_memory_limit();

    if limit == 0
        || A3_MEMORY_TRACE_COUNT.load(Ordering::Relaxed) >= limit
    {
        return None;
    }

    unsafe {
        let len = program_state_size as usize;

        if len == 0 {
            return None;
        }

        let current = std::slice::from_raw_parts(
            program_state_start as *const u8,
            len,
        );

        let fresh = std::slice::from_raw_parts(
            program_state_fresh as *const u8,
            len,
        );

        // State is the first field in the persistent region.
        if current[0] == fresh[0] {
            return None;
        }

        Some(current.to_vec())
    }
}

fn a3_trace_memory(
    before: &[u8],
    action: &str,
    depth: usize,
    streak: usize,
) {
    let index = A3_MEMORY_TRACE_COUNT.fetch_add(1, Ordering::Relaxed);

    if index >= a3_memory_limit() {
        return;
    }

    unsafe {
        let len = before.len();

        let after = std::slice::from_raw_parts(
            program_state_start as *const u8,
            len,
        );

        let fresh = std::slice::from_raw_parts(
            program_state_fresh as *const u8,
            len,
        );

        let prefix_len = len.min(8);

        eprintln!(
            "A3_MEMORY index={} action={} depth={} streak={} \
             state_before={} state_after={} state_fresh={} \
             before_eq_after={} after_eq_fresh={} \
             head_before={:02x?} head_after={:02x?} head_fresh={:02x?}",
            index,
            action,
            depth,
            streak,
            before[0] as i8,
            after[0] as i8,
            fresh[0] as i8,
            before == after,
            after == fresh,
            &before[..prefix_len],
            &after[..prefix_len],
            &fresh[..prefix_len],
        );
    }
}

#[derive(Debug, SerdeAny, Serialize, Deserialize)]
pub struct ScanCycleMetadata {
    pub scan_cycles: usize,
    // pub time_to_find: Duration,
}

/// Records the number of scan cycles for a given testcase.
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ScanCycleCountFeedback {}

impl<S> Feedback<S> for ScanCycleCountFeedback
where
    S: State + HasMetadata + HasStartTime,
{
    fn is_interesting<EM, OT>(
        &mut self,
        _state: &mut S,
        _manager: &mut EM,
        _input: &S::Input,
        _observers: &OT,
        _exit_kind: &ExitKind,
    ) -> Result<bool, Error>
    where
        EM: EventFirer<State = S>,
        OT: ObserversTuple<S>,
    {
        Ok(false)
    }

    #[inline]
    fn append_metadata<EM, OT>(
        &mut self,
        state: &mut S,
        _manager: &mut EM,
        _observers: &OT,
        testcase: &mut Testcase<S::Input>,
    ) -> Result<(), Error> {
        // let now = current_time();
        // let start = state.start_time();
        testcase.add_metadata(ScanCycleMetadata {
            scan_cycles: unsafe { scan_cycle as usize },
            // time_to_find: now - *start,
        });
        Ok(())
    }
}

impl Named for ScanCycleCountFeedback {
    #[inline]
    fn name(&self) -> &Cow<'static, str> {
        static NAME: Cow<'static, str> = Cow::Borrowed("ScanCycleCountFeedback");
        &NAME
    }
}

impl ScanCycleCountFeedback {
    #[must_use]
    pub fn new() -> Self {
        Self {}
    }
}

/// Allow scan cycle reset data to be stored in the state.
#[derive(Debug, SerdeAny, Serialize, Deserialize)]
pub struct ScanCycleResetMetadata {
    pub reset_count: usize,
    pub stale_count: usize,
    pub soft_max: usize,
    pub stale_streak: usize,
}

/// Scan Cycle Reset Feedback
/// Resets the current scan cycle when necessary.
/// Always returns not interesting (NOP feedback).
pub struct ScanCycleResetFeedback {}

impl ScanCycleResetFeedback {
    pub fn new() -> Self {
        Self {}
    }
    fn update_execs<S, EM>(
        &self,
        state: &mut S,
        manager: &mut impl EventFirer<State = S>,
    ) -> Result<(), Error>
    where
        S: State + HasExecutions,
        EM: EventFirer<State = S>,
    {
        manager.fire(
            state,
            Event::UpdateUserStats {
                name: Cow::from("executions_"),
                value: UserStats::new(
                    UserStatsValue::Number(*state.executions()),
                    AggregatorOps::Sum,
                ),
                phantom: PhantomData,
            },
        )?;

        Ok(())
    }
}

impl<S> Feedback<S> for ScanCycleResetFeedback
where
    S: State + HasMetadata + HasExecutions,
{
    fn init_state(&mut self, state: &mut S) -> Result<(), Error> {
        // Init the state with some initial metadata
        state.add_metadata(ScanCycleResetMetadata {
            reset_count: 0,
            stale_count: 0,
            soft_max: 0,
            stale_streak: 0,
        });

        Ok(())
    }

    fn is_interesting<EM, OT>(
        &mut self,
        state: &mut S,
        manager: &mut EM,
        _input: &S::Input,
        _observers: &OT,
        _exit_kind: &ExitKind,
    ) -> Result<bool, Error>
    where
        EM: EventFirer<State = S>,
        OT: ObserversTuple<S>,
    {
        // Allow scan cycle max to increase if state is moving forward
        unsafe {
            if SCAN_CYCLE_SOFT_MAX <= 2 {
                // Ensure that we persist softmax between restarts
                let metadata: &mut &mut ScanCycleResetMetadata =
                    &mut state.metadata_mut::<ScanCycleResetMetadata>().unwrap();

                // Initial case
                if metadata.soft_max <= 2 {
                    metadata.soft_max = 2;
                }
                SCAN_CYCLE_SOFT_MAX = metadata.soft_max;
            }

            // Run safety check
            if STATE_CHANGED == true
                && (scan_cycle as usize) >= SCAN_CYCLE_SOFT_MAX
                && (scan_cycle as usize) < SCAN_CYCLE_HARD_MAX
            {
                // Fetch and store count from metadata
                let new_count = {
                    let metadata: &mut &mut ScanCycleResetMetadata =
                        &mut state.metadata_mut::<ScanCycleResetMetadata>().unwrap();
                    metadata.soft_max = (scan_cycle as usize) + 1;
                    SCAN_CYCLE_SOFT_MAX = (scan_cycle as usize) + 1;

                    // scan_cycle_max = SCAN_CYCLE_SOFT_MAX;

                    metadata.soft_max
                };

                // Fire a state reset event
                if new_count % 5 == 0 {
                    self.update_execs::<S, EM>(state, manager)?;
                    manager.fire(
                        state,
                        Event::UpdateUserStats {
                            name: Cow::from("soft_scan_cycle_limit_increase_"),
                            value: UserStats::new(
                                UserStatsValue::Number(new_count as u64),
                                AggregatorOps::Sum,
                            ),
                            phantom: PhantomData,
                        },
                    )?;
                }
            }
        }

	// Apply the original or depth-aware stale-state reset policy.
	unsafe {
	    if STATE_CHANGED {
		// Any actual persistent-state change breaks the stale streak.
		let metadata = state
		    .metadata_mut::<ScanCycleResetMetadata>()
		    .unwrap();
		metadata.stale_streak = 0;
	    } else if ENABLE_STATE_RESETS {
		// An unchanged execution contributes to the consecutive streak.
		let stale_streak = {
		    let metadata = state
		        .metadata_mut::<ScanCycleResetMetadata>()
		        .unwrap();

		    metadata.stale_streak =
		        metadata.stale_streak.saturating_add(1);

		    metadata.stale_streak
		};

		// Patience = 1 preserves B0's immediate-reset behavior.
		// Larger values enable the H1 depth-aware decision.
		let depth_before = scan_cycle as usize;
		let reset_required = if STALE_MAX_PATIENCE == 1 {
		    true
		} else {
		    retention::should_reset(
		        stale_streak,
		        scan_cycle as usize,
		        STALE_DEPTH_STEP,
		        STALE_MAX_PATIENCE,
		    )
		};
		// Capture the non-fresh PLC state before a possible reset.
		let a3_memory_before = a3_capture_nonfresh_state();

		if reset_required {
		    // Preserve the original fresh-state reset operation.
		    std::ptr::copy(
		        program_state_fresh,
		        program_state_start,
		        program_state_size as usize,
		    );

		    STATE_CHANGED = true;
		    scan_cycle = 0;

		    let new_count = {
		        let metadata = state
		            .metadata_mut::<ScanCycleResetMetadata>()
		            .unwrap();

		        metadata.reset_count =
		            metadata.reset_count.saturating_add(1);

		        metadata.stale_streak = 0;

		        metadata.reset_count
		    };

		    // Preserve the original periodic reset statistics.
		    if new_count % 1000 == 0 {
		        self.update_execs::<S, EM>(state, manager)?;

		        manager.fire(
		            state,
		            Event::UpdateUserStats {
		                name: Cow::from("stale_state_"),
		                value: UserStats::new(
		                    UserStatsValue::Number(new_count as u64),
		                    AggregatorOps::Sum,
		                ),
		                phantom: PhantomData,
		            },
		        )?;
		    }
		}

		if let Some(before) = a3_memory_before.as_deref() {
		    a3_trace_memory(
		        before,
		        if reset_required { "RESET" } else { "RETAIN" },
		        depth_before,
		        stale_streak,
		    );
		}

		a3_trace_decision(
		    depth_before,
		    stale_streak,
		    STALE_MAX_PATIENCE,
		    STALE_DEPTH_STEP,
		    reset_required,
		    scan_cycle as usize,
		);

		// If reset_required is false, retain persistent PLC state.
		// The next harness execution will use the retained state.
	    } else {
		// Original behavior when --state-resets is disabled.
		let new_count = {
		    let metadata = state
		        .metadata_mut::<ScanCycleResetMetadata>()
		        .unwrap();

		    metadata.stale_streak = 0;
		    metadata.stale_count =
		        metadata.stale_count.saturating_add(1);

		    metadata.stale_count
		};

		if new_count % 1000 == 0 {
		    self.update_execs::<S, EM>(state, manager)?;

		    manager.fire(
		        state,
		        Event::UpdateUserStats {
		            name: Cow::from("stale_state_"),
		            value: UserStats::new(
		                UserStatsValue::Number(new_count as u64),
		                AggregatorOps::Sum,
		            ),
		            phantom: PhantomData,
		        },
		    )?;
		}
	    }
	}

        // Update executions (testrun)
        let executions = state.executions();
        if executions % 10000 == 0 {
            self.update_execs::<S, EM>(state, manager)?;
        }

        // Always return false
        Ok(false)
    }
}

impl Named for ScanCycleResetFeedback {
    #[inline]
    fn name(&self) -> &Cow<'static, str> {
        static NAME: Cow<'static, str> = Cow::Borrowed("ScanCycleRestFeedback");
        &NAME
    }
}
