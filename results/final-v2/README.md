# Final-v2 evaluation results

This directory contains the **compact derived evidence** for the completed ICSQuartz stale-state retention study. The primary experiment consists of **6 PLC benchmarks × 3 retention policies × 10 matched seeds (1002–1011) = 180 campaigns**, each with a 120-second budget and one LibAFL worker. Six benchmark lanes ran concurrently. The separate seed-1001 qualification batch is excluded.

## Files

| File | Contents |
| --- | --- |
| `all-runs.csv` | One record for each benchmark/policy/seed combination, including objective-negative runs, execution throughput, monitor observations, image IDs, and recorded audit fields. |
| `benchmark-policy-summary.csv` | Per-benchmark/policy discovery counts and rates, descriptive timing and throughput summaries, and confidence intervals. |
| `paired-seeds.csv` | Pairwise objective-positive/negative counts on the same ten seeds for each benchmark and policy comparison (`both`, `left_only`, `right_only`, `neither`). |
| `audit.json` | Aggregator audit summary and limitations; reports 180 valid records, zero issues. Its `source_root` is the original research VM path, **not** a directory included here. |
| `audit-issues.txt` | Human-readable audit output (`PASS: no audit issues`). |

The three policies are **B0** (immediate reset), **B1** (short constant retention, `M=2`, `s=1000000`), and **H1** (depth-aware retention, `M=4`, `s=4`). B0 uses an explicit immediate-reset branch in the modified executable; it is not a separately run upstream build.

## Primary results

| Benchmark | B0 | B1 | H1 |
| --- | ---: | ---: | ---: |
| P1 | 4/10 | 2/10 | 4/10 |
| C1 | 10/10 | 10/10 | 10/10 |
| V1 | 3/10 | 6/10 | 4/10 |
| W0 | 9/10 | 10/10 | 10/10 |
| T1 | 10/10 | 10/10 | 10/10 |
| T2 | 3/10 | 1/10 | 3/10 |
| **Total** | **39/60** | **39/60** | **41/60** |

Each cell is the number of campaigns with at least one accepted LibAFL objective out of ten seeds, **not** a count of unique confirmed vulnerabilities. H1 does not show a consistent per-benchmark discovery advantage. On T1, median throughput was 146,618 (B0), 11,709 (B1), and 10,845 (H1) executions/second. The source of this slowdown was not independently profiled.

## Check the included data

From the repository root, run with Python 3 (standard library only):

```bash
python3 - <<'PY'
import csv
from pathlib import Path
p = Path('results/final-v2/all-runs.csv')
with p.open(newline='', encoding='utf-8') as f:
    rows = list(csv.DictReader(f))
assert len(rows) == 180
assert len({(r['benchmark'], r['policy'], r['seed']) for r in rows}) == 180
assert all(r['valid'] == '1' for r in rows)
for policy in ('b0', 'b1', 'h1'):
    subset = [r for r in rows if r['policy'] == policy]
    assert len(subset) == 60
    print(f'{policy.upper()}: {sum(int(r["discovered"]) for r in subset)}/60')
PY
```

Expected output: `B0: 39/60`, `B1: 39/60`, `H1: 41/60`.

## Interpretation and evidence boundary

- `discovered` indicates at least one recorded objective. The individual objective artifacts have not all been independently replayed, deduplicated, or established as distinct vulnerabilities.
- `first_seen_seconds` is the first **monitor snapshot** reporting an objective, not an exact crash timestamp. Nondetections have an empty first-seen value; the budget-capped mean in the summary assigns those runs 120 seconds.
- The reported `stale_state_raw` value is a feedback-monitor observation, **not** an exact count of global resets.
- `valid` and `checksum_ok` reflect the original aggregation/audit process; their presence does not independently verify omitted raw artifacts.
- B1 and H1 differ in both the patience cap and depth dependence. Six concurrent workers could also share resource contention. These results cannot isolate the causal effect of depth adaptation.

**Raw data are excluded from this lightweight repository:** the original `final-work/formal/v2/` directories contain large `fuzzer_stats.json` histories, logs, manifests, checksums, and saved artifacts. The originals were retained in the research workspace. The aggregator, [`final-work/scripts/aggregate-icsquartz-final-v2.py`](../../final-work/scripts/aggregate-icsquartz-final-v2.py), requires that raw directory to regenerate these CSVs; it cannot reconstruct them from the compact summaries alone.
