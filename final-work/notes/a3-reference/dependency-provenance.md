# Dependency Provenance and Reconstruction

## Recorded experimental environment

Host: Ubuntu 22.04.5 LTS
Architecture: x86_64
Logical processors: 8
Memory: approximately 16 GB
Docker server version: 29.8.0

See environment-record.txt for image IDs,
hardware details, and library hashes.

## Upstream software

ICSQuartz commit:
8021bd44f47147776c6394e008bbea23ac993076

LibAFL commit:
7c95afc42fd5e418a6efad3f39122bb915c0a10c

The original build uses Rust and Clang/LLVM 18.

Local environment stabilization included:
- nightly-2024-07-02
- sccache 0.11.0

## Benchmark-specific A2 parents

P1:
icsquartz-scan-cycle-mutators:a2_p1_stale_valuable_state

C1:
icsquartz-scan-cycle-mutators:a2_c1_state_changes

V1:
icsquartz-scan-cycle-mutators:a2_v1_easy_rearm

The parent images supply:

- ICSQuartz build dependencies
- Cargo manifests and cached packages
- Compiled PLC libraries
- Benchmark-specific harnesses

These parent images were built locally and are not
included in the distributable package.

Image IDs are recorded in environment-record.txt.

## A3 reconstruction

The Dockerfile:

environment/Dockerfile.rebuild-from-a2

overlays the frozen A3 Rust source onto an A2 parent,
recompiles ICSQuartz offline, and relinks the target.

The rebuild was tested on P1, C1, and V1.

All three reconstructed /out/icsfuzz-demo executables
matched the corresponding formal executable SHA-256 hashes.

These tests establish reproducibility using the existing
A2 parents, not a fully independent clean-machine rebuild.

## Benchmark assets

Complete benchmark input directories are included under:

cases/p1/build-inputs/
cases/c1/build-inputs/
cases/v1/build-inputs/

Each contains the original Structured Text source,
harness files, CODESYS application artifacts,
and related configuration files.

The included benchmark assets match the earlier
staged source and harness files.

## Compiled PLC library provenance

The formal images contain:

- libmain.a
- libiec61131std.a
- libglibcWrappers.a

The benchmark-specific libmain.a hashes match the
recorded values.

The two supporting runtime archives were identical
across all three benchmark images.

The binary archives were retained outside the final
staging directory pending redistribution review.

Their hashes remain in:
environment/prebuilt-libs-sha256.txt

The archives are not included in the distributable
package, and their availability cannot be inferred
from the hash manifest alone.

## Current reproduction limits

1. The A2 parent images must be available to rebuild
   the identical A3 executable using the tested path.

2. Reconstructing A2 parents from a clean machine
   may require additional compiler and PLC runtime setup.

3. The package independently supports retention
   unit tests, raw evidence verification, and
   21-run metrics recalculation.

4. Exact discovery outcomes are not guaranteed
   on reruns because fuzzing is randomized.

5. Original corpus files were intentionally omitted,
   but recorded crash artifacts and experiment logs
   are preserved.
