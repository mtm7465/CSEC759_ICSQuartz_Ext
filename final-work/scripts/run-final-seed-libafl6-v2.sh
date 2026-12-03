#!/usr/bin/env bash
# CSEC 759 ICSQuartz -- one matched-seed, three-policy campaign.
# Single-worker affinity: LibAFL --cores selects the guest CPU; Docker cpuset is intentionally unset.
# This script never overwrites an existing case/seed directory.
# Run from any working directory. Requires Docker and Python 3.
set -Eeuo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
if [[ $# -ne 3 || ! "$2" =~ ^[1-9][0-9]*$ || ! "$3" =~ ^[0-9]+$ ]]; then
  echo "Usage: bash final-work/scripts/run-final-seed-libafl6-v2.sh {p1|c1|v1|w0|t1|t2} SEED CPU_ID" >&2
  exit 2
fi
case_id="$1"
seed="$2"
cpu="$3"
case "$case_id" in
  p1) image=icsquartz-a3-rebuilt:p1; case_slot=0 ;;
  c1) image=icsquartz-a3-rebuilt:c1; case_slot=1 ;;
  v1) image=icsquartz-a3-rebuilt:v1; case_slot=2 ;;
  w0) image=icsquartz-final:w0-a3; case_slot=3 ;;
  t1) image=icsquartz-final:t1-a3; case_slot=4 ;;
  t2) image=icsquartz-final:t2-a3; case_slot=5 ;;
  *) echo "Unknown case: $case_id" >&2; exit 2 ;;
esac
image_id="$(docker image inspect "$image" --format '{{.Id}}')"
root="$PWD/final-work/formal/v2/$case_id/seed-$seed"
if [[ -e "$root" ]]; then
  echo "Refusing to overwrite existing run: $root" >&2
  exit 3
fi
mkdir -p "$root"
{
  printf 'case=%s\nseed=%s\nimage_tag=%s\nimage_id=%s\n' "$case_id" "$seed" "$image" "$image_id"
  printf 'budget_seconds=120\nworker_cores=1\nnetwork=bridge\nexecution_mode=parallel6_libafl_affinity\ndocker_cpuset=none\nassigned_cpu=%s\n' "$cpu"
  printf 'start_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'git_commit=%s\n' "$(git rev-parse HEAD)"
} > "$root/manifest.txt"

# Rotate policy order by seed AND benchmark to avoid all six lanes
# running the same policy at once. Two of six lanes start on each policy.
policies=(b0 b1 h1)
for (( j=0; j<3; j++ )); do
  policy="${policies[$(((seed + case_slot + j) % 3))]}"
  case "$policy" in
    b0) patience=1; step=4 ;;
    b1) patience=2; step=1000000 ;;
    h1) patience=4; step=4 ;;
  esac
  dir="$root/$policy"
  mkdir -p "$dir"
  printf 'policy=%s\nstale_max_patience=%s\nstale_depth_step=%s\n' \
    "$policy" "$patience" "$step" > "$dir/policy.txt"
  echo "=== $case_id seed=$seed policy=$policy ==="

  cid="$(docker create --network bridge --cap-add SYS_NICE --init \
    --entrypoint /bin/bash "$image_id" -c '
      timeout --signal=TERM --kill-after=5s 120s \
        /out/icsfuzz-demo \
        --seed "$1" --cores "$4" --mutator-pow 4 \
        --state-resets --dynamic-scan-cycle \
        --scan-cycle-max 10000 --min-input-generation 128 \
        --stale-max-patience "$2" --stale-depth-step "$3" \
        --fuzzer-log fuzzer_log
    ' _ "$seed" "$patience" "$step" "$cpu")"
  echo "$cid" > "$dir/container-id.txt"
  docker_start_rc=0
  docker start -a "$cid" > "$dir/console.log" 2>&1 || docker_start_rc=$?
  echo "$docker_start_rc" > "$dir/docker-start-exit-code.txt"
  rc="$(docker inspect -f '{{.State.ExitCode}}' "$cid")"
  echo "$rc" > "$dir/exit-code.txt"
  echo "container exit=$rc (124 expected)"

  if ! docker cp "$cid:/out/fuzzer_stats.json" "$dir/fuzzer_stats.json" \
      2> "$dir/stats-copy-error.log"; then
    echo "ERROR: No statistics; container retained: $cid" >&2
    tail -n 20 "$dir/console.log" >&2
    exit 1
  fi
  docker cp "$cid:/out/crashes" "$dir/crashes" 2> "$dir/crashes-copy-error.log" || true
  docker cp "$cid:/out/fuzzer_log" "$dir/fuzzer_log" 2> "$dir/worker-copy-error.log" || true
  python3 - "$dir/fuzzer_stats.json" "$policy" <<'PY'
import json, sys
path, policy = sys.argv[1:]
valid = 0
last = None
with open(path, encoding="utf-8") as f:
    for line in f:
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(record, dict) and isinstance(record.get("executions"), (int, float)):
            valid += 1
            last = record
if not valid or last["executions"] <= 0:
    raise SystemExit(f"FAIL: {policy}: missing or zero execution data")
print(f"PASS: {policy}: executions={last['executions']}, "
      f"objectives={last.get('objectives', 'N/A')}, snapshots={valid}")
PY
  if [[ "$rc" != "124" || ( "$docker_start_rc" != "0" && "$docker_start_rc" != "124" ) ]]; then
    echo "ERROR: unexpected exit (container=$rc, docker-start=$docker_start_rc); retained $cid" >&2
    exit 1
  fi
  (
    cd "$dir"
    sha256sum fuzzer_stats.json console.log > checksums.sha256
  )
  docker rm "$cid" > /dev/null
  echo "PASS: $case_id/$policy saved"
done
printf 'finish_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$root/manifest.txt"
echo "PASS: matched campaign complete: $root"
