#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

final="$PWD/final-work"
target="scan_cycle_aircraft_oobw_4"

compiler_image="plc-compiler-latest:$target"
fuzzer_image="icsquartz-final:w0-a3"

source_dockerfile="$final/environment/Dockerfile.t1-a3"
w0_dockerfile="$final/environment/Dockerfile.w0-a3"

echo "=== Verify existing prerequisites ==="

docker image inspect "$compiler_image" >/dev/null
docker image inspect "icsquartz-a3-rebuilt:p1" >/dev/null
test -s "$source_dockerfile"

echo "PASS: Required images and Dockerfile found"

echo
echo "=== Prepare W0-specific Dockerfile ==="

if [[ -e "$w0_dockerfile" ]]; then
    echo "Existing Dockerfile preserved: $w0_dockerfile"
else
    sed \
      's/scan_cycle_aircraft_oobw_5/scan_cycle_aircraft_oobw_4/g' \
      "$source_dockerfile" > "$w0_dockerfile"
fi

echo
echo "=== Build W0 A3 image ==="

if docker image inspect "$fuzzer_image" >/dev/null 2>&1; then
    echo "Existing image preserved: $fuzzer_image"
else
    docker build \
      --progress=plain \
      --file "$w0_dockerfile" \
      --build-context "icsbuild=docker-image://$compiler_image" \
      --build-context "fuzztarget=$PWD/benchmarks/$target" \
      --tag "$fuzzer_image" \
      fuzzers/icsquartz/ \
      2>&1 | tee "$final/environment/w0-a3-build.log"
fi

echo
echo "=== Verify executable ==="

docker run --rm \
    --entrypoint /bin/sh \
    "$fuzzer_image" \
    -c '
        test -s /build/libs/libmain.a &&
        test -s /build/harness.c &&
        test -x /out/icsfuzz-demo &&
        echo "PASS: W0 A3 executable present" &&
        sha256sum /out/icsfuzz-demo
    '

echo
echo "PASS: W0 A3 build verified"
