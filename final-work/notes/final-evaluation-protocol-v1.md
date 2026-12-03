# ICSQuartz final comparative evaluation — protocol v1

Status: Proposed prespecified plan, pending confirmation of execution-specific metrics and held-out vulnerability semantics. Do not retroactively change this protocol in response to favorable results.

**System:** Frozen A3 ICSQuartz implementation, same executable for all policies within each benchmark. Six proposed benchmarks: P1, C1, V1 (development), W0 (known-working regression), T1 (aircraft oobw5), T2 (anaerobic oobw1) (additional original ICSQuartz cases). T1/T2 compile, link and run; their specific vulnerability behavior is not independently validated yet.

**Policies:** B0 (maximum patience 1, depth step 4), B1 (maximum patience 2, depth step 1,000,000), and H1 (maximum patience 4, depth step 4). This comparison does NOT isolate depth awareness from larger maximum patience. A true constant-patience-four B2 requires an additional implementation and separate verification, not merely setting `s=1000000` with `M=4`: the current formula is `P(d) = min(M, 2 + floor(d/s))`.

**Main campaign:** 10 new matched seeds per benchmark, 120 seconds per run, 6 × 3 × 10 = 180 runs. One LibAFL worker per run; only one campaign container launched at a time. Rotate policy order according to seed modulo 3. Keep new formal results separate from A2 and A3 data. Proposed fresh seeds: 1001–1010; do not reuse A3 seeds 101/202/303 for the main results.

**Primary metric:** proportion of completed runs with at least one saved objective within the 120-second budget (report explicitly as *objective discovery* until independent crash classification confirms vulnerability). Secondary: first-observed objective time if genuinely timestamped by the monitor; otherwise do not call derived `first_crash_executions / execs_per_sec` a wall-clock timestamp. Record first-crash executions when available, throughput, reported resets (as feedback-monitor counters, not a per-global-execution rate), and failures.

**Validity:** Treat exit 124 as budget completion only alongside valid stats and positive executions. Distinguish tooling/runtime errors and incomplete runs from budget-limited nondetections. Preserve logs, stats, image IDs, crash artifacts, seed, policy order and config. Do not equate multiple objective files with unique vulnerability count.

**Limitations:** A2 used five concurrent workers and cannot be pooled with these single-worker runs. T1 and T2 may change persistent state on each scan cycle; they can serve generalization/regression roles even if retention offers no advantage. Small samples; report confidence intervals and paired-seed descriptive comparisons without unsupported significance claims.
