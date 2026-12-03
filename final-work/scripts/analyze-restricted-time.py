import csv
import math
import sys
from collections import defaultdict
from statistics import mean

BUDGET = 120.0

with open(sys.argv[1], newline="") as f:
    rows = list(csv.DictReader(f))

groups = defaultdict(list)
seen = set()

for row in rows:
    key = (
        row["benchmark"],
        row["policy"],
        row["seed"]
    )

    if key in seen:
        raise ValueError(f"Duplicate campaign: {key}")

    seen.add(key)

    if row["exit_code"] != "124":
        raise ValueError(
            f"Review campaign completion status: {key}"
        )

    if row["discovered"] == "1":
        t = float(row["first_seen_seconds"])

        if not math.isfinite(t) or not 0 <= t <= BUDGET:
            raise ValueError(f"Invalid observation time: {key}")

    elif row["discovered"] == "0":
        t = BUDGET

    else:
        raise ValueError(f"Invalid discovery status: {key}")

    groups[(row["benchmark"], row["policy"])].append(t)

print("=== RESTRICTED TIME ANALYSIS ===")
print(f"Observation horizon: {BUDGET:.0f} seconds")
print(f"Total campaigns: {len(rows)}")

for (case, policy), times in sorted(groups.items()):
    print(
        f"{case.upper()} / {policy.upper()}: "
        f"{mean(times):.3f} seconds "
        f"(n={len(times)})"
    )

print()
print("Nondetections contribute the observation horizon.")
print("Lower restricted mean time is preferable.")
print("This is not the mean time among successful runs.")
print("Campaign completion must be verified separately.")
