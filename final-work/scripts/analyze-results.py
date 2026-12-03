import csv
import math
import sys
from collections import defaultdict
from statistics import mean, median

def wilson(successes, total):
    z = 1.95996398454
    p = successes / total
    denominator = 1 + z*z/total
    center = (p + z*z/(2*total)) / denominator
    margin = (
        z * math.sqrt(
            p*(1-p)/total + z*z/(4*total*total)
        ) / denominator
    )
    return max(0, center-margin), min(1, center+margin)

with open(sys.argv[1], newline="") as f:
    rows = list(csv.DictReader(f))

groups = defaultdict(list)
seen = set()

for row in rows:
    key = (row["benchmark"], row["policy"], row["seed"])
    if key in seen:
        raise ValueError(f"Duplicate campaign: {key}")
    seen.add(key)

    if row["discovered"] not in ("0", "1"):
        raise ValueError(f"Invalid discovery status: {key}")

    groups[(row["benchmark"], row["policy"])].append(row)

print("=== DISCOVERY AND COST ANALYSIS ===")
print(f"Total campaigns: {len(rows)}")

for (case, policy), runs in sorted(groups.items()):
    n = len(runs)
    found = sum(int(r["discovered"]) for r in runs)
    low, high = wilson(found, n)

    times = [
        float(r["first_seen_seconds"])
        for r in runs
        if r["discovered"] == "1"
    ]

    throughput = mean(
        float(r["exec_per_sec"]) for r in runs
    )

    resets = mean(
        int(r["stale_state_raw"]) for r in runs
    )

    print(f"\n{case.upper()} / {policy.upper()}")
    print(f"  Discovery: {found}/{n} ({100*found/n:.1f}%)")
    print(f"  95% Wilson CI: {100*low:.1f}%–{100*high:.1f}%")
    print(f"  Nondetections: {n-found}")

    if times:
        print(f"  Median first seen: {median(times):.3f} s")
    else:
        print("  Median first seen: N/A")

    print(f"  Mean executions/sec: {throughput:,.1f}")
    print(f"  Mean reported resets: {resets:,.1f}")

print("\n=== PAIRED-SEED OUTCOMES ===")

for case in sorted({r["benchmark"] for r in rows}):
    for left, right in (
        ("b0", "b1"),
        ("b0", "h1"),
        ("b1", "h1")
    ):
        a = {
            r["seed"]: int(r["discovered"])
            for r in groups.get((case, left), [])
        }
        b = {
            r["seed"]: int(r["discovered"])
            for r in groups.get((case, right), [])
        }

        shared = sorted(a.keys() & b.keys())

        if not shared:
            continue

        both = sum(a[s] == 1 and b[s] == 1 for s in shared)
        only_a = sum(a[s] == 1 and b[s] == 0 for s in shared)
        only_b = sum(a[s] == 0 and b[s] == 1 for s in shared)
        neither = sum(a[s] == 0 and b[s] == 0 for s in shared)

        print(f"\n{case.upper()}: {left.upper()} vs {right.upper()}")
        print(f"  Matched seeds: {len(shared)}")
        print(f"  Both discovered: {both}")
        print(f"  Only {left.upper()}: {only_a}")
        print(f"  Only {right.upper()}: {only_b}")
        print(f"  Neither discovered: {neither}")
        print(f"  Unmatched seeds: {len(a.keys() ^ b.keys())}")

print("\n=== INTERPRETATION NOTES ===")
print("Wilson intervals describe individual discovery proportions.")
print("Paired comparisons are descriptive, not significance tests.")
print("First-seen medians include successful campaigns only.")
print("Reported resets are cumulative monitor measurements.")
print("Nondetection does not establish absence of a vulnerability.")

