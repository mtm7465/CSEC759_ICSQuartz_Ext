#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

tag="icsquartz-final:t1-a3"
root="$PWD/final-work/tuning/t1-smoke-safe-$(date -u +%Y%m%dT%H%M%SZ)"

mkdir -p "$root"

docker image inspect "$tag" >/dev/null

printf 'image=%s\nseed=404\nbudget=15\n' \
    "$(docker image inspect "$tag" --format '{{.Id}}')" \
    > "$root/manifest.txt"

for config in "b0 1 4" "b1 2 1000000" "h1 4 4"; do

    read -r policy patience step <<< "$config"
    dir="$root/$policy"
    mkdir -p "$dir"

    echo
    echo "=== Running T1 / $policy ==="

    cid=$(docker create \
        --network none \
        --cpuset-cpus 1 \
        --cap-add SYS_NICE \
        --init \
        --entrypoint /bin/bash \
        "$tag" \
        -c '
            timeout --signal=TERM --kill-after=5s 15s \
                /out/icsfuzz-demo \
                --seed 404 \
                --cores 1 \
                --mutator-pow 4 \
                --state-resets \
                --dynamic-scan-cycle \
                --scan-cycle-max 10000 \
                --min-input-generation 128 \
                --stale-max-patience "$1" \
                --stale-depth-step "$2" \
                --fuzzer-log fuzzer_log
        ' _ "$patience" "$step")

    echo "$cid" > "$dir/container-id.txt"

    # A timeout is expected; collect the actual container exit code.
    docker start -a "$cid" > "$dir/console.log" 2>&1 || true

    rc=$(docker inspect -f '{{.State.ExitCode}}' "$cid")
    echo "$rc" > "$dir/exit-code.txt"

    echo "Exit code: $rc"

    # Copy results before removing the stopped container.
    if ! docker cp \
        "$cid:/out/fuzzer_stats.json" \
        "$dir/fuzzer_stats.json" \
        2>"$dir/copy-error.log"; then

        echo "ERROR: Statistics unavailable for $policy"
        cat "$dir/copy-error.log"
        tail -n 25 "$dir/console.log"
        echo "Preserved container: $cid"
        echo "Results: $dir"
        exit 1
    fi

    # Preserve available artifacts.
    docker cp "$cid:/out/crashes" "$dir/crashes" \
        2>/dev/null || true

    docker cp "$cid:/out/fuzzer_log" "$dir/fuzzer_log" \
        2>/dev/null || true

    python3 - "$dir/fuzzer_stats.json" "$policy" <<'PY'
import json
import sys

path, policy = sys.argv[1:]

latest = None
valid = 0

with open(path, encoding="utf-8") as f:
    for line in f:
        try:
            item = json.loads(line)
        except json.JSONDecodeError:
            continue

        if isinstance(item, dict) and "executions" in item:
            latest = item
            valid += 1

if latest is None:
    raise SystemExit(
        f"FAIL: No valid statistics snapshots for {policy}"
    )

executions = latest["executions"]

print(
    f"PASS: {policy} | "
    f"executions={executions} | "
    f"objectives={latest.get('objectives', 'N/A')} | "
    f"snapshots={valid}"
)

if executions <= 0:
    raise SystemExit("FAIL: Zero executions")
PY

    if [[ "$rc" != "124" ]]; then
        echo "WARNING: Unexpected exit code: $rc"
        echo "Preserved container: $cid"
        exit 1
    fi

    docker rm "$cid" >/dev/null

done

echo
echo "PASS: All three T1 smoke tests completed."
echo "Results: $root"
