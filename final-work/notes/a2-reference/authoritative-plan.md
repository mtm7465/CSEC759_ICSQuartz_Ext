# A2 Authoritative Experiment Plan

Date frozen: 2026-10-02

## Baseline

ICSQuartz commit:

`8021bd44f47147776c6394e008bbea23ac993076`

Fuzzer configuration:

`ICSQuartzScanCycleMutators`

The existing A1 compatibility patch is retained. It changes toolchain/dependency compatibility only and does not modify the fuzzing algorithm, mutation logic, scan-cycle reset logic, benchmark behavior, crash detection, or result aggregation.

## Research question

When vulnerability discovery requires preserving a valuable persistent PLC state across scan cycles, does ICSQuartz handle the case poorly when unsuccessful candidate inputs leave that persistent state unchanged and therefore trigger stale-state resetting?

## Security property

The evaluated security property is memory safety.

All three constructed cases contain the same reachable out-of-bounds write. P1's expected behavior has been independently validated through source reasoning, generated LLVM IR inspection, and a deterministic sentinel-corruption checker.

## Case roles

### W0 — Known-working baseline check

`scan_cycle_aircraft_oobw_4`

Purpose:
Confirm that the relevant ICSQuartz scan-cycle-mutator path operates correctly in the current environment.

Status:
Completed successfully.

This case is not part of the randomized primary/control comparison.

### P1 — Primary case

`a2_p1_stale_valuable_state`

Behavior:
A narrow ARM condition reaches a persistent ARMED state. Unsuccessful trigger inputs leave persistent program state byte-for-byte unchanged.

Expected consequence:
ICSQuartz may classify these executions as stale and reset the valuable accumulated state.

### C1 — Matched control

`a2_c1_state_changes`

Behavior:
Same ARM condition, trigger condition, CrashIndex, Buffer, and out-of-bounds write as P1.

Difference:
An irrelevant persistent `RetryHeartbeat` increments during ARMED executions.

Purpose:
Change the suspected stale-state trigger without changing the security-relevant path.

### V1 — Additional variant

`a2_v1_easy_rearm`

Behavior:
Same byte-stable ARMED behavior and same vulnerability as P1.

Difference:
The ARM condition is widened from:

`4.00 < In[0] < 4.10`

to:

`3.00 < In[0] < 5.00`

Pre-run prediction:
If P1 is handled poorly partly because the valuable ARMED state is expensive to reacquire after stale-state resets, V1 should improve vulnerability discovery relative to P1 under the same budget.

The prediction was recorded before V1 fuzzing.

## Development/calibration results

The earlier 30-second seed-0 runs are development evidence only and are not part of the authoritative comparison.

Observed during calibration:

- P1: no crash within 30 seconds; approximately 99% reset rate.
- C1: crash discovered; approximately 0.2% reset rate.
- V1: no crash within 30 seconds; approximately 99% reset rate.

These observations were used only to select a reasonable authoritative budget.

## Authoritative run configuration

### P1

- Trials: 10
- Seeds: 0–9
- Per-run budget: 120 seconds
- Concurrent workers: 5
- CPUs: 1–5

### C1

- Trials: 10
- Seeds: 0–9
- Per-run budget: 120 seconds
- Concurrent workers: 5
- CPUs: 1–5

### V1

- Trials: 5
- Seeds: 0–4
- Per-run budget: 120 seconds
- Concurrent workers: 5
- CPUs: 1–5

All compared runs use the same ICSQuartz baseline configuration.

## Primary metrics

1. Vulnerability discovery proportion within the fixed budget:
   `successful runs / total runs`

2. `first_crash_executions` for successful runs.

## Secondary metrics

- `state_resets`
- `state_resets / execs_total`
- `execs_total`
- `execs_per_sec`

`first_crash_time` is retained but is not a primary metric because the artifact derives it from `first_crash_executions / execs_per_sec` rather than recording a literal first-crash wall-clock timestamp.

## Interpretation constraints

Failure to discover the vulnerability within 120 seconds means only:

"not discovered within the stated 120-second budget."

It does not establish that ICSQuartz can never discover the vulnerability.

The primary failure/control interpretation will be based on repeated P1 versus C1 results, not an individual seed.

The development runs will not be merged into the authoritative run counts.

## Follow-up decision rule

If the 10 P1 and 10 C1 runs show clear separation, the main comparison will stop at these runs.

If the results substantially overlap or remain ambiguous, additional independent seeds at the same 120-second budget will be preferred over immediately increasing runtime.

A longer-budget sensitivity experiment may be added only if it answers a remaining question after the main comparison. A likely form would be three matched P1/C1 seeds at 300 seconds each.

No additional benchmark or fuzzer will be added unless the authoritative results reveal a specific unresolved explanation that requires one.
