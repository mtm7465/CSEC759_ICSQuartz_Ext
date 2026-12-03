#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

final="$PWD/final-work"
target="scan_cycle_anaerobic_oobw_1"

compiler_image="plc-compiler-latest:$target"
fuzzer_image="icsquartz-final:t2-a3"

mkdir -p "$final/environment"

echo "=== T2: Compiler build ==="

if docker image inspect "$compiler_image" >/dev/null 2>&1; then
    echo "Compiler image exists; preserving it."
else
    docker build \
        --progress=plain \
        --file compiler/latest.Dockerfile \
        --build-context "fuzztarget=$PWD/benchmarks/$target" \
        --tag "$compiler_image" \
        compiler/ \
        2>&1 | tee "$final/environment/t2-compiler-build.log"
fi

echo
echo "=== T2: Compiler library verification ==="

docker run --rm \
    --entrypoint /bin/sh \
    "$compiler_image" \
    -c '
        test -s /build/libs/libmain.a &&
        test -s /build/libs/libiec61131std.a &&
        test -s /build/libs/libglibcWrappers.a &&
        echo "PASS: T2 compiler libraries"
    '

echo
echo "=== T2: Create benchmark-specific Dockerfile ==="

test -s "$final/environment/Dockerfile.t1-a3"

sed \
    's/scan_cycle_aircraft_oobw_5/scan_cycle_anaerobic_oobw_1/g' \
    "$final/environment/Dockerfile.t1-a3" \
    > "$final/environment/Dockerfile.t2-a3"

echo
echo "=== T2: A3 fuzzer image build ==="

if docker image inspect "$fuzzer_image" >/dev/null 2>&1; then
    echo "Fuzzer image exists; preserving it."
else
    docker build \
        --progress=plain \
        --file "$final/environment/Dockerfile.t2-a3" \
        --build-context "icsbuild=docker-image://$compiler_image" \
        --build-context "fuzztarget=$PWD/benchmarks/$target" \
        --tag "$fuzzer_image" \
        fuzzers/icsquartz/ \
        2>&1 | tee "$final/environment/t2-a3-link-build.log"
fi

echo
echo "=== T2: Executable verification ==="

docker run --rm \
    --entrypoint /bin/sh \
    "$fuzzer_image" \
    -c '
        test -s /build/libs/libmain.a &&
        test -s /build/harness.c &&
        test -x /out/icsfuzz-demo &&
        echo "PASS: T2 A3 executable" &&
        sha256sum /build/libs/libmain.a /out/icsfuzz-demo
    '

echo
echo "PASS: T2 build and verification complete"
