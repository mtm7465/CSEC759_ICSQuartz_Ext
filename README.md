# ICSQuartz: Bounded Depth-Aware Stale-State Retention

**CSEC 759 — Advanced Software Security Analysis | Final project, Fall 2026**  
**Researcher:** Minn Myint  
**Upstream:** [ICSQuartz (NDSS 2025)](https://github.com/momalab/ICSQuartz), by Villa *et al.*

This repository contains a student research extension of **ICSQuartz**, a mutation-based, coverage-guided, scan-cycle-aware fuzzer for programmable logic controllers (PLCs). The contribution is a configurable rule for deciding **when to reset PLC state after consecutive executions that leave persistent state unchanged**. It does not replace the upstream mutation engine or the mechanism that restores fresh state.

The research question is whether bounded retention, especially retention that increases with scan depth, improves crash-related objective discovery or its timing—and what that choice costs in execution throughput. The completed evaluation found **mixed discovery outcomes**, not a consistent advantage for depth-aware retention.

## Retention policies

A *stale streak* counts consecutive PLC scan executions that do not change the persistent state. For the depth-aware policy, reset occurs when the streak reaches

\[
P(d) = \min\left(M,\; 2 + \left\lfloor\frac{d}{s}\right\rfloor\right),
\]

where `d` is scan depth, `M` is the maximum patience threshold, and `s` is the depth interval between increases. The actual configurations used in the final campaign were:

| Policy | Parameters | Interpretation |
| --- | --- | --- |
| **B0** | `M=1`, `s=4` | Immediate reset on the first unchanged scan; implemented as an explicit branch. Represents the upstream reset behavior within the **modified** executable. |
| **B1** | `M=2`, `s=1000000` | Short, effectively constant retention over the tested scan depths. |
| **H1** | `M=4`, `s=4` | Our bounded depth-aware policy: threshold 2 at depth 0–3, 3 at depth 4–7, and 4 at depth 8+. |

The extra patience for deeper states is a **hypothesis**: deeper state may take more scans or specific inputs to reconstruct after a reset. The numerical settings were heuristic, not optimized. B1 and H1 differ in both depth adaptation **and** maximum patience; this experiment therefore does not isolate the effect of depth awareness alone.

## Source and benchmark map

The policy implementation is localized to:

- [`fuzzers/icsquartz/src/lib.rs`](fuzzers/icsquartz/src/lib.rs): command-line retention configuration.
- [`fuzzers/icsquartz/src/scan_cycle/mod.rs`](fuzzers/icsquartz/src/scan_cycle/mod.rs): module integration.
- [`fuzzers/icsquartz/src/scan_cycle/feedback.rs`](fuzzers/icsquartz/src/scan_cycle/feedback.rs): state comparison and retain/reset decision.
- [`fuzzers/icsquartz/src/scan_cycle/retention.rs`](fuzzers/icsquartz/src/scan_cycle/retention.rs): `should_reset()` threshold logic and four unit tests.

Six PLC benchmarks were used:

| ID | Program / role | Repository directory |
| --- | --- | --- |
| P1 | Constructed primary stateful out-of-bounds write | [`benchmarks/a2_p1_stale_valuable_state/`](benchmarks/a2_p1_stale_valuable_state/) |
| C1 | Constructed state-change control | [`benchmarks/a2_c1_state_changes/`](benchmarks/a2_c1_state_changes/) |
| V1 | Constructed easier-arming variant | [`benchmarks/a2_v1_easy_rearm/`](benchmarks/a2_v1_easy_rearm/) |
| W0 | Earlier aircraft regression case | [`benchmarks/scan_cycle_aircraft_oobw_4/`](benchmarks/scan_cycle_aircraft_oobw_4/) |
| T1 | Additional aircraft case | [`benchmarks/scan_cycle_aircraft_oobw_5/`](benchmarks/scan_cycle_aircraft_oobw_5/) |
| T2 | Additional anaerobic case | [`benchmarks/scan_cycle_anaerobic_oobw_1/`](benchmarks/scan_cycle_anaerobic_oobw_1/) |

P1, C1, and V1 are related development cases. W0, T1, and T2 broaden the test set but do not establish representative industrial-scale coverage. Repeated seeds measure run-to-run variation; they are not independent benchmark programs.

## Final evaluation and findings

The **final-v2** primary dataset consists of **6 benchmarks × 3 policies × 10 matched seeds (1002–1011) = 180 campaigns**. A separate seed-1001 qualification batch is excluded. Each campaign used a **120-second budget** and **one LibAFL worker**. Six independent benchmark lanes ran concurrently with LibAFL workers assigned to CPU IDs 1–6; policy order and case-to-CPU assignment rotated. Docker `cpuset` was not used in the final-v2 campaign.

The original VM was **Ubuntu 22.04.5 LTS on VMware, with eight logical CPUs and approximately 16 GiB RAM**; the recorded Docker version was **29.8.0**. See [`final-work/environment/`](final-work/environment/) for the recorded environment. The upstream ICSQuartz source was based on commit `8021bd44f47147776c6394e008bbea23ac993076`; the recorded LibAFL dependency commit is `7c95afc42fd5e418a6efad3f39122bb915c0a10c`.

### Objective-positive campaigns

Each cell is the number of seeds (out of 10) that recorded at least one accepted **LibAFL crash-related objective** within 120 seconds, **not** the number of distinct confirmed vulnerabilities.

| Benchmark | B0 | B1 | H1 |
| --- | ---: | ---: | ---: |
| P1 | 4/10 | 2/10 | 4/10 |
| C1 | 10/10 | 10/10 | 10/10 |
| V1 | 3/10 | 6/10 | 4/10 |
| W0 | 9/10 | 10/10 | 10/10 |
| T1 | 10/10 | 10/10 | 10/10 |
| T2 | 3/10 | 1/10 | 3/10 |
| **Total** | **39/60** | **39/60** | **41/60** |

H1 showed no consistent per-benchmark improvement. The time-to-first-objective measure is the **first monitoring snapshot** with an objective, not the exact crash time. The budget-capped mean assigns **120 seconds to nondetections**. For example, on W0 this mean was **27.2 s (B0), 29.1 s (B1), and 10.8 s (H1)**; such averages should not be read as uniform gains across matched runs.

### Measured computational cost

On T1, the median end-to-end executions/second were **146,618 (B0), 11,709 (B1), and 10,845 (H1)**. H1 therefore achieved approximately **13.5× fewer executions per second** than B0, despite all three policies recording objectives in 10/10 campaigns. The experiment did **not** separately profile CPU time spent on `should_reset()`, state comparisons, or restoration. The cause of this target-specific slowdown remains unresolved.

## Inspecting the included evidence

The peer-review copy contains compact derived evidence at:

[`results/final-v2/`](results/final-v2/) — see the [`results README`](results/final-v2/README.md) for data definitions and limitations.

| File | Meaning |
| --- | --- |
| [`all-runs.csv`](results/final-v2/all-runs.csv) | One row for each of the 180 benchmark/policy/seed campaigns, including nondetections. |
| [`benchmark-policy-summary.csv`](results/final-v2/benchmark-policy-summary.csv) | Per-benchmark and policy aggregates. |
| [`paired-seeds.csv`](results/final-v2/paired-seeds.csv) | Matched-seed comparisons. |
| [`audit.json`](results/final-v2/audit.json) and [`audit-issues.txt`](results/final-v2/audit-issues.txt) | Recorded source-evidence audit: 180 valid campaign rows and zero reported audit issues. |

**Quick check (Python 3, standard library only).** From the repository root:

```bash
python3 - <<'PY'
import csv
from pathlib import Path
path = Path('results/final-v2/all-runs.csv')
with path.open(newline='', encoding='utf-8') as f:
    runs = list(csv.DictReader(f))
assert len(runs) == 180
assert all(int(r['valid']) == 1 for r in runs)
for policy in ('b0', 'b1', 'h1'):
    subset = [r for r in runs if r['policy'] == policy]
    print(f'{policy.upper()}: {sum(int(r["discovered"]) for r in subset)}/{len(subset)}')
PY
```

Expected output:

```text
B0: 39/60
B1: 39/60
H1: 41/60
```

This verifies values *within the included derived CSV*, not the original crash artifacts. The full final-v2 per-campaign directories (including large `fuzzer_stats.json` records, manifests, checksums, and saved artifacts) are **not included** in this lightweight repository copy. The original files are retained in the research workspace; no public raw-data download is asserted here. The companion [`final-work/derived/final-v2-summary.tar.gz`](final-work/derived/final-v2-summary.tar.gz) contains summary files, **not the full raw dataset**.

## Build, tests, and experiment reproduction

**Current reproducibility boundary:** The provided source, configurations, and recorded outcomes can be inspected. A **clean-machine end-to-end rebuild/replay has not been verified** from this copy. The final campaign runner requires six locally available Docker images:

```text
icsquartz-a3-rebuilt:p1
icsquartz-a3-rebuilt:c1
icsquartz-a3-rebuilt:v1
icsquartz-final:w0-a3
icsquartz-final:t1-a3
icsquartz-final:t2-a3
```

P1/C1/V1 rebuilds relied on locally prepared A2 Docker parent images; W0/T1/T2 used build stages and assets that also depend on the previously built project environment. See [`docs/DOCKER_REPRODUCIBILITY.md`](docs/DOCKER_REPRODUCIBILITY.md), [`final-work/notes/a3-reference/dependency-provenance.md`](final-work/notes/a3-reference/dependency-provenance.md), and [`final-work/environment/`](final-work/environment/). These are evidence and partial reconstruction instructions, **not** a tested one-command clean-machine setup.

**Read-only Docker prerequisite check (requires local Docker images):**

```bash
bash final-work/scripts/check-docker-prerequisites.sh
```

This checks image availability and source paths on the current host; it does not build images or verify a full campaign.

**Small source-level test (requires a local Rust compiler).** `retention.rs` has no external crate dependencies for its four pure rule tests; from the repository root:

```bash
rustc --edition=2021 --test fuzzers/icsquartz/src/scan_cycle/retention.rs -o /tmp/icsquartz-retention-tests
/tmp/icsquartz-retention-tests
```

The archived test log is at [`final-work/diagnostics/post-expansion-retention-tests.txt`](final-work/diagnostics/post-expansion-retention-tests.txt). These unit tests were recorded as passing in the original environment; the above standalone invocation has not been separately verified on a clean host.

**Full experiment (only after preparing and checking all six images, Docker permissions, dependencies, and CPU affinity):**

```bash
bash final-work/scripts/run-final-parallel-libafl6-v2.sh 1002 1011
```

This runner writes new data under `final-work/formal/v2/`; it requires CPU IDs 1–6 to be available and **refuses to overwrite existing or incomplete runs**. Running the full set requires substantial compute time and storage. It is not necessary merely to inspect the included results.

**Re-aggregate original raw results (only when `final-work/formal/v2/` has been restored):**

```bash
python3 final-work/scripts/aggregate-icsquartz-final-v2.py
```

The aggregator audits the raw directory and writes a new, timestamped analysis under `final-work/derived/`. It cannot regenerate the primary CSVs from the compact CSVs alone.

## Interpretation and limitations

- B0 is the baseline reset *behavior* configured in the **modified** binary, not a separately run untouched upstream executable.
- B1 and H1 vary both depth adaptation and the maximum retention threshold, limiting causal attribution.
- Saved LibAFL objectives have not been individually replayed and deduplicated into confirmed unique vulnerabilities.
- The study uses six selected PLC programs, not systematic program-size/workload scaling or a representative population of industrial controllers.
- Six-lane concurrency may introduce shared-resource contention; the large T1 throughput regression is observational, not a per-decision CPU measurement.

A complete treatment of methods, evidence, and limitations belongs in the **final project report**, which is being finalized separately and will be added to the repository along with the final presentation PDF before peer-review publication.

## Credits, reuse, and license

The underlying framework, PLC execution infrastructure, compiler/build components, and pre-existing benchmark families originate with **Villa et al., ICSQuartz (NDSS 2025)**. This student project adds the configurable stale-state retention logic and integration, the constructed P1/C1/V1 cases, study scripts, and final analysis. See [`docs/ATTRIBUTION.md`](docs/ATTRIBUTION.md) for the final contribution and licensing record and [`docs/UPSTREAM_README.md`](docs/UPSTREAM_README.md) for preserved original upstream documentation.

Material ChatGPT assistance was used for technical discussion, implementation troubleshooting, scripts, analysis, and documentation; output was reviewed against source, test logs, and recorded experiments. The upstream source package includes a [`LICENSE`](LICENSE) containing **Creative Commons Attribution-NonCommercial-ShareAlike 4.0** terms; third-party components may carry their own licenses. Preserve the upstream attribution when redistributing this work.

**Original paper:** Corban Villa, Constantine Doumanidis, Hithem Lamri, Prashant Hari Narayan Rajput, and Michail Maniatakos, *ICSQuartz: Scan Cycle-Aware and Vendor-Agnostic Fuzzing for Industrial Control Systems*, NDSS 2025. [Paper](https://www.ndss-symposium.org/ndss-paper/icsquartz-scan-cycle-aware-and-vendor-agnostic-fuzzing-for-industrial-control-systems/) · [Upstream source](https://github.com/momalab/ICSQuartz).
