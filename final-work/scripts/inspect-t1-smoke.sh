#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."

echo "=== T1 SMOKE TEST DIAGNOSTICS ==="

mapfile -t runs < <(
    find final-work/tuning \
        -maxdepth 1 \
        -type d \
        -name 't1-smoke-*' \
        | sort
)

if (( ${#runs[@]} == 0 )); then
    echo "No previous T1 smoke tests found."
    exit 0
fi

start=$(( ${#runs[@]} > 2 ? ${#runs[@]} - 2 : 0 ))

for ((i=start; i<${#runs[@]}; i++)); do
    root="${runs[$i]}"

    echo
    echo "================================"
    echo "Experiment: $root"
    echo "================================"

    for policy in b0 b1 h1; do
        dir="$root/$policy"

        echo
        echo "--- POLICY: $policy ---"

        if [[ ! -d "$dir" ]]; then
            echo "Not started"
            continue
        fi

        if [[ -f "$dir/exit-code.txt" ]]; then
            echo "Exit code:"
            cat "$dir/exit-code.txt"
        else
            echo "Exit code not recorded"
        fi

        if [[ -f "$dir/fuzzer_stats.json" ]]; then
            echo "Statistics file exists"
            wc -c "$dir/fuzzer_stats.json"
        else
            echo "Statistics file missing"
        fi

        if [[ -f "$dir/console.log" ]]; then
            echo "Last 25 console lines:"
            tail -n 25 "$dir/console.log"
        else
            echo "Console log missing"
        fi
    done
done

echo
echo "=== DIAGNOSTIC INSPECTION COMPLETE ==="
