#!/usr/bin/env bash
# One 25-second diagnostic campaign on LibAFL CPU 2, without Docker cpuset.
# Output goes to final-work/tuning; no formal data are created.
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
image="icsquartz-final:t2-a3"
image_id="$(docker image inspect "$image" --format '{{.Id}}')"
root="$PWD/final-work/tuning/cpu2-libafl-probe-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$root"
printf 'image=%s\nimage_id=%s\ncpu=2\nseed=2002\nbudget_seconds=25\ndocker_cpuset=none\n' "$image" "$image_id" > "$root/manifest.txt"
echo "Probe: $root"
echo 'Launching exactly one T2/B0 LibAFL worker on requested CPU 2; Docker cpuset unset.'
cid="$(docker create --network bridge --cap-add SYS_NICE --init \
  --entrypoint /bin/bash "$image_id" -c '
  timeout --signal=TERM --kill-after=5s 25s \
    /out/icsfuzz-demo \
    --seed 2002 --cores 2 --mutator-pow 4 \
    --state-resets --dynamic-scan-cycle \
    --scan-cycle-max 10000 --min-input-generation 128 \
    --stale-max-patience 1 --stale-depth-step 4 \
    --fuzzer-log fuzzer_log
')"
printf '%s\n' "$cid" > "$root/container-id.txt"
start_rc=0
docker start -a "$cid" > "$root/console.log" 2>&1 || start_rc=$?
rc="$(docker inspect -f '{{.State.ExitCode}}' "$cid")"
printf '%s\n' "$rc" > "$root/exit-code.txt"
printf '%s\n' "$start_rc" > "$root/docker-start-exit-code.txt"
echo "Container exit: $rc (124 expected)"
if ! docker cp "$cid:/out/fuzzer_stats.json" "$root/fuzzer_stats.json" 2> "$root/stats-copy-error.log"; then
  echo "FAIL: Missing statistics. Container preserved: $cid"
  tail -n 35 "$root/console.log"
  exit 1
fi
docker cp "$cid:/out/fuzzer_log" "$root/fuzzer_log" 2>/dev/null || true
if ! python3 - "$root/fuzzer_stats.json" <<'PY'
import json, sys
records = []
with open(sys.argv[1], encoding='utf-8') as f:
    for line in f:
        try:
            data = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(data, dict) and isinstance(data.get('executions'), (int, float)):
            records.append(data)
if not records or records[-1]['executions'] <= 0:
    print(f"FAIL: no positive execution statistics; valid_snapshots={len(records)}")
    sys.exit(1)
print(f"PASS: executions={records[-1]['executions']}, snapshots={len(records)}, objectives={records[-1].get('objectives')}")
PY
then
  echo "Container preserved: $cid"
  tail -n 35 "$root/console.log"
  exit 1
fi
if [[ "$rc" != 124 ]]; then
  echo "FAIL: Unexpected container exit $rc. Container preserved: $cid"
  exit 1
fi
(cd "$root" && sha256sum console.log fuzzer_stats.json > checksums.sha256)
docker rm "$cid" >/dev/null
echo 'PASS: CPU 2 LibAFL probe; container removed after evidence saved.'
echo "Results: $root"
