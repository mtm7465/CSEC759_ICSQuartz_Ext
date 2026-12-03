#!/usr/bin/env bash
# Read-only Docker image and source preflight for the CSEC 759 ICSQuartz final-v2 study.
# Does NOT build, run, tag, push, or remove images or launch fuzzing campaigns.
set -Eeuo pipefail

if [[ -f fuzzers/icsquartz/src/scan_cycle/retention.rs && -d final-work/scripts ]]; then
  repo="$PWD"
elif [[ -f ../../fuzzers/icsquartz/src/scan_cycle/retention.rs ]]; then
  repo="$(cd ../.. && pwd)"
else
  echo 'ERROR: Run from the root of CSEC759_ICSQuartz_Ext (or place this script in final-work/scripts/).' >&2
  exit 1
fi
cd "$repo"
printf 'ICSQuartz final-v2 Docker preflight (read-only)\n'
printf 'Repository: %s\n' "$PWD"
printf 'Date (UTC): %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if ! command -v docker >/dev/null 2>&1; then
  echo 'ERROR: Docker CLI is missing.' >&2
  exit 1
fi
if ! server_version="$(docker info --format '{{.ServerVersion}}' 2>/dev/null)"; then
  echo 'ERROR: Docker daemon unavailable or current account lacks permission.' >&2
  exit 1
fi
printf 'Docker server: %s\n' "$server_version"
if command -v python3 >/dev/null 2>&1; then
  python3 - <<'PY'
import os
allowed = sorted(os.sched_getaffinity(0)) if hasattr(os, 'sched_getaffinity') else []
required = set(range(1, 7))
print('Allowed host CPUs:', ','.join(map(str, allowed)) if allowed else 'unknown')
print('Original six-lane affinity:', 'available' if required.issubset(allowed) else 'NOT available')
PY
fi

printf '\n%-15s %-63s %s\n' 'ROLE' 'IMAGE TAG' 'STATUS / IMAGE ID (prefix)'
printf '%s\n' '-----------------------------------------------------------------------------------------------------------'
missing=0
check_img() {
  local role="$1" tag="$2" id
  if id="$(docker image inspect --format '{{.Id}}' "$tag" 2>/dev/null)"; then
    printf '%-15s %-63s PRESENT %s\n' "$role" "$tag" "${id:0:25}"
  else
    printf '%-15s %-63s MISSING\n' "$role" "$tag"
    missing=$((missing+1))
  fi
}

check_img 'A2 parent' 'icsquartz-scan-cycle-mutators:a2_p1_stale_valuable_state'
check_img 'A2 parent' 'icsquartz-scan-cycle-mutators:a2_c1_state_changes'
check_img 'A2 parent' 'icsquartz-scan-cycle-mutators:a2_v1_easy_rearm'
check_img 'A3 target' 'icsquartz-a3-rebuilt:p1'
check_img 'A3 target' 'icsquartz-a3-rebuilt:c1'
check_img 'A3 target' 'icsquartz-a3-rebuilt:v1'
check_img 'PLC compiler' 'plc-compiler-latest:scan_cycle_aircraft_oobw_4'
check_img 'PLC compiler' 'plc-compiler-latest:scan_cycle_aircraft_oobw_5'
check_img 'PLC compiler' 'plc-compiler-latest:scan_cycle_anaerobic_oobw_1'
check_img 'Final target' 'icsquartz-final:w0-a3'
check_img 'Final target' 'icsquartz-final:t1-a3'
check_img 'Final target' 'icsquartz-final:t2-a3'

printf '\nRequired repository files:\n'
missing_files=0
for f in \
  fuzzers/icsquartz/Dockerfile.a3-offline \
  fuzzers/icsquartz/src/scan_cycle/retention.rs \
  fuzzers/icsquartz/src/scan_cycle/feedback.rs \
  compiler/latest.Dockerfile \
  final-work/environment/Dockerfile.w0-a3 \
  final-work/environment/Dockerfile.t1-a3 \
  final-work/environment/Dockerfile.t2-a3 \
  final-work/scripts/run-final-seed-libafl6-v2.sh \
  final-work/scripts/run-final-parallel-libafl6-v2.sh \
  final-work/scripts/aggregate-icsquartz-final-v2.py \
  benchmarks/a2_p1_stale_valuable_state/src/program.st \
  benchmarks/a2_c1_state_changes/src/program.st \
  benchmarks/a2_v1_easy_rearm/src/program.st \
  benchmarks/scan_cycle_aircraft_oobw_4/src/program.st \
  benchmarks/scan_cycle_aircraft_oobw_5/src/program.st \
  benchmarks/scan_cycle_anaerobic_oobw_1/src/program.st
  do
    if [[ -s "$f" ]]; then printf 'PRESENT %s\n' "$f"; else printf 'MISSING %s\n' "$f"; missing_files=$((missing_files+1)); fi
  done

printf '\nSUMMARY: missing Docker image tags=%d; missing required repository files=%d\n' "$missing" "$missing_files"
printf 'This does not verify binary identity, executable behavior, clean builds, or fuzzing results.\n'
if (( missing || missing_files )); then exit 2; fi
