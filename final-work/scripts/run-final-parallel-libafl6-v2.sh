#!/usr/bin/env bash
# CSEC 759 ICSQuartz: six independent, single-core campaigns in parallel.
# Use only after the seed-1001 sequential qualification batch has finished.
# Default: ten matched seeds 1002..1011 (six cases, three policies each).
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

if [[ $# -gt 2 || ( $# -ge 1 && ! "$1" =~ ^[1-9][0-9]*$ ) || ( $# -eq 2 && ! "$2" =~ ^[1-9][0-9]*$ ) ]]; then
    echo "Usage: bash final-work/scripts/run-final-parallel-libafl6-v2.sh [FIRST_SEED [LAST_SEED]]" >&2
    exit 2
fi
first="${1:-1002}"
last="${2:-1011}"
if (( first > last )); then
    echo "ERROR: first seed must be <= last seed" >&2
    exit 2
fi
# Verify all six requested CPU IDs are permitted for this VM session.
python3 - <<'PY_AFFINITY'
import os
allowed = os.sched_getaffinity(0)
required = set(range(1, 7))
if not required.issubset(allowed):
    raise SystemExit(f"ERROR: CPUs 1..6 required, permitted CPUs: {sorted(allowed)}")
print(f"PASS: CPUs 1..6 are available (permitted: {sorted(allowed)})")
PY_AFFINITY
runner="final-work/scripts/run-final-seed-libafl6-v2.sh"
test -s "$runner"
bash -n "$runner"

# Assign LibAFL workers to CPU IDs 1..6. Docker cpuset is not used.
# Each campaign uses one LibAFL worker pinned by --cores; no Docker cpuset.
# Rotate each benchmark's lane across seeds to avoid benchmark/CPU confounding.
cases=(p1 c1 v1 w0 t1 t2)
root="$PWD/final-work/formal/v2"
logdir="$root/parallel-logs"
mkdir -p "$logdir"

echo "Starting matched campaigns (seeds $first..$last); lanes CPU1..CPU6"
echo "Each experiment remains 120 seconds, with exactly one LibAFL worker."

# This detects completed runs and refuses to touch a partially completed run.
check_existing() {
    local dir="$1"
    [[ -f "$dir/manifest.txt" ]] || return 1
    grep -q '^finish_utc=' "$dir/manifest.txt" || return 1
    local policy
    for policy in b0 b1 h1; do
        [[ -f "$dir/$policy/checksums.sha256" ]] || return 1
        (cd "$dir/$policy" && sha256sum --status -c checksums.sha256) || return 1
    done
}

pids=()
for lane in 0 1 2 3 4 5; do
    (
        cpu=$((lane+1))
        for ((seed=first; seed<=last; seed++)); do
            for i in "${!cases[@]}"; do
                # Every case rotates lanes as seed changes, independent of
                # which subset of seeds is launched in this invocation.
                assigned=$(( (i + seed - 1002) % 6 ))
                (( assigned == lane )) || continue
                case_id="${cases[$i]}"
                dest="$root/$case_id/seed-$seed"
                log="$logdir/${case_id}-seed-${seed}-cpu-${cpu}.log"
                if [[ -e "$dest" ]]; then
                    if check_existing "$dest"; then
                        echo "SKIP: complete $case_id/$seed (already present)"
                        continue
                    fi
                    echo "ERROR: incomplete/invalid existing result, not overwritten: $dest" >&2
                    exit 1
                fi
                echo "START: $case_id seed=$seed CPU=$cpu"
                if bash "$runner" "$case_id" "$seed" "$cpu" > "$log" 2>&1; then
                    echo "PASS: $case_id seed=$seed CPU=$cpu; log=$log"
                else
                    echo "ERROR: $case_id seed=$seed CPU=$cpu; log=$log" >&2
                    tail -n 30 "$log" >&2
                    exit 1
                fi
            done
        done
    ) &
    pids+=("$!")
done

# Wait for every lane, including when another lane encounters an error.
failed=0
for pid in "${pids[@]}"; do
    if ! wait "$pid"; then
        failed=1
    fi
done
if ((failed)); then
    echo "ERROR: At least one lane failed. All completed results are retained." >&2
    exit 1
fi
echo "PASS: Parallel batch finished. Results: $root"
