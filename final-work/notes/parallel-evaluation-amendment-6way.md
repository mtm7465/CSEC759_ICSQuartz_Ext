# CSEC 759 Final Evaluation — Parallel Execution Amendment

Date: 2026-11-24

## Motivation

Seed 1001 was run sequentially as a qualification and end-to-end integration batch. The primary evaluation will use a uniform six-lane concurrency regime on the dedicated Ubuntu VM (8 vCPUs; 16 GiB RAM).

## Primary dataset

- Benchmarks: P1, C1, V1, W0, T1, T2.
- Policies: B0 (M=1, s=4), B1 (M=2, s=1,000,000), H1 (M=4, s=4).
- **Primary seeds: 1002 through 1011 inclusive (10 seeds).** Seed 1001 is retained as qualification data only and not pooled into the primary dataset.
- 120 seconds per campaign, with one LibAFL worker per campaign.
- Six simultaneous *independent* campaigns on CPU IDs 1 through 6; Docker `--cpuset-cpus` and LibAFL `--cores` agree. CPU IDs 0 and 7 remain unassigned for host and container overhead.
- Each case/seed runs B0, B1 and H1 sequentially on one assigned CPU, with policy order rotated by both seed and case (to balance concurrent policies); each case rotates assigned CPU across seeds.
- Outputs remain under `final-work/formal/v1/{case}/seed-{seed}/`; the parallel coordinator's logs are in `final-work/formal/v1/parallel-logs/`.
- Existing results are never overwritten. Completed jobs may be skipped only after checking their manifests and SHA-256 checksums; partial jobs require explicit investigation.

## Controls and interpretation

- The runner uses the same image and CLI settings for a benchmark across policies except for the retention parameters.
- Parallel campaigns can contend for memory bandwidth, storage and Docker resources. Compare throughput with a consistent concurrency regime; review CPU load and memory pressure during a pilot batch.
- Objectives are not necessarily distinct vulnerabilities; classify saved crashes before claims about vulnerability discovery.
- B1 versus H1 is not a causal test isolating depth awareness because maximum patience differs. A true matched constant-four policy would require a separately versioned implementation and protocol change.
- T1 and T2 are relevant original scan-cycle benchmarks but their intended vulnerability mechanisms still require independent validation for final claims.

## Validation before scale-up

1. Finish and preserve all seed-1001 qualification runs.
2. Run a small pinned parallel pilot (`run-final-parallel6.sh 1002 1002`).
3. Confirm CPU affinity, positive executions, correct time budgets, artifact validity and no significant resource contention.
4. Continue seeds 1003–1011 under the same six-lane configuration if CPU utilization, available RAM, and throughput remain stable; do not change concurrency mid-primary-dataset without documenting the change.

## Pilot acceptance note

Six-lane execution is provisional until the seed-1002 pilot verifies process completion, checksums, CPU affinity, nonzero execution counts, adequate memory headroom, and no material per-campaign throughput collapse. The previous three-lane runner remains available as a fallback, but switching lane counts after formal collection starts requires recording an explicit design change or restarting the primary seed set.
