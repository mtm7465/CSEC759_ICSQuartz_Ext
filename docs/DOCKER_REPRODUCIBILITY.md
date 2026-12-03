# Docker reproducibility: ICSQuartz final-v2 (working notes)

This document describes the *actual known dependencies* in the lightweight peer-review archive. It is intended to be placed at `docs/DOCKER_REPRODUCIBILITY.md` after the image inventory is confirmed. It is **not** a claim that the entire study rebuilds from a fresh machine.

## What is already reproducible from the repository

- `fuzzers/icsquartz/src/scan_cycle/retention.rs` has four pure-Rust tests that can be run with `rustc --edition=2021 --test ...` without Docker.
- `final-work/derived/final-v2-analysis-20261124T172425Z/` contains the 180-run derived data and audit. These can be checked with the Python standard library (see root README).
- The final experiment commands, CPU affinity scheme, policy parameters, and analysis script are included. Re-running the full 180 campaigns is **not** necessary for simply inspecting the reported results.

## Images actually referenced by the final-v2 runner

| Target | Image tag | Rebuild dependency |
|---|---|---|
| P1 | `icsquartz-a3-rebuilt:p1` | Locally built A2 P1 image |
| C1 | `icsquartz-a3-rebuilt:c1` | Locally built A2 C1 image |
| V1 | `icsquartz-a3-rebuilt:v1` | Locally built A2 V1 image |
| W0 | `icsquartz-final:w0-a3` | Rebuilt P1 A3 image and W0 compiler stage |
| T1 | `icsquartz-final:t1-a3` | Rebuilt P1 A3 image and T1 compiler stage |
| T2 | `icsquartz-final:t2-a3` | Rebuilt P1 A3 image and T2 compiler stage |

The three locally built A2 parent tags are:

- `icsquartz-scan-cycle-mutators:a2_p1_stale_valuable_state`
- `icsquartz-scan-cycle-mutators:a2_c1_state_changes`
- `icsquartz-scan-cycle-mutators:a2_v1_easy_rearm`

The W0, T1, and T2 compiler-stage tags are:

- `plc-compiler-latest:scan_cycle_aircraft_oobw_4`
- `plc-compiler-latest:scan_cycle_aircraft_oobw_5`
- `plc-compiler-latest:scan_cycle_anaerobic_oobw_1`

**Important:** Docker image tags and image IDs recorded on the author's VM are not downloadable image locations. No image tarball or registry URL is supplied in this lightweight repository. `final-work/environment/available-images.txt` is not an image export.

## Read-only inventory before attempting a build

Place `ICSQuartz_Docker_Preflight.sh` in `final-work/scripts/check-docker-prerequisites.sh`, or run it directly from the repository root. It uses `docker info` and `docker image inspect`, checks the required source files, and reports missing prerequisites without building, starting, retagging, or deleting containers/images.

```bash
bash final-work/scripts/check-docker-prerequisites.sh \
  | tee final-work/environment/docker-preflight-local.txt
```

If using `tee`, a nonzero exit code means that at least one requested image or repository file is missing. Review the output rather than assuming a failed check means the code is broken. The VM used for the original runs had Ubuntu 22.04.5, eight logical CPUs, about 16 GiB RAM, and Docker 29.8.0.

## Existing build sources and tested boundary

1. For P1/C1/V1, the A3 process **recompiled the final Rust source over existing, benchmark-specific A2 Docker images** using cached dependencies and relinked the PLC harness. The repository's `fuzzers/icsquartz/Dockerfile.a3-offline` uses a hardcoded P1 A2 parent. The A3 archive also documented a parameterized Dockerfile (`ARG A2_TAG`). Rebuilding the three A3 images was tested in the recorded local environment, not on a clean machine.
2. For W0/T1/T2, `final-work/environment/Dockerfile.{w0,t1,t2}-a3` starts with `FROM icsquartz-a3-rebuilt:p1` and copies benchmark-specific PLC library and harness content from named build contexts, `icsbuild` and `fuzztarget`. The `icsbuild` context is a PLC compiler image, generally produced using `compiler/latest.Dockerfile` and the appropriate benchmark source.
3. `final-work/scripts/build-w0-a3.sh` checks for a W0 compiler image and the P1 A3 parent; `build-t2-a3.sh` can build the T2 compiler stage if necessary. No complete T1 build orchestration script exists in the lightweight package. **Several scripts skip rebuilding an image when its tag already exists**, so running them does not by itself prove a clean reproduction.
4. The base PLC compiler uses `ghcr.io/corbanvilla/rusty-address-sanitizer:address-sanitizer-x86_64`. External registry access, upstream dependencies, and the compiled PLC runtime must be available. A new host may require additional setup.

## Safe verification sequence on the original VM

- **First:** run the read-only inventory. Confirm all six final runner images and their parent/compiler images. Save the output locally.
- **Second:** check that each recorded image has `/out/icsfuzz-demo`, preferably in a short, network-disabled container without running the fuzzer. Record its SHA-256 hash and compare it with original environment/build manifests if available. **A present image is not proof of binary identity.**
- **Third:** separately test rebuilding an image under a *new temporary tag* (e.g., `icsquartz-review-check:p1`) after confirming the correct parent image. Never overwrite the frozen tags used for the completed evaluation. Compare executable hashes, and document any differences.
- **Fourth:** test a single small campaign with its own new seed/output path if desired; note that randomized fuzzing need not reproduce exactly the same discoveries. Do not invoke `run-final-parallel-libafl6-v2.sh` merely to check dependencies: it launches 180 campaigns by default, writes very large files, and expects CPUs 1–6.

## Full final experiment and analysis commands

The executed final-v2 experiment was driven by:

```bash
bash final-work/scripts/run-final-parallel-libafl6-v2.sh 1002 1011
```

Each case/seed runs B0, B1, H1 in rotated order with a 120-second timeout per policy, one LibAFL worker, and six independent benchmark lanes. The runner uses LibAFL `--cores` without Docker `cpuset` and writes to `final-work/formal/v2/`. It refuses to overwrite existing results, and it calls `git rev-parse HEAD`, so a new cloned GitHub repository will record the **new submission commit**, not the historical upstream commit. The original upstream revision should be documented separately.

Given the *excluded raw directory*, the following command will only work when the complete `final-work/formal/v2/` data has been restored:

```bash
python3 final-work/scripts/aggregate-icsquartz-final-v2.py
```

## What remains unresolved

A fully fresh-machine build has not been executed. To make this truly portable, either (a) supply a tested way to rebuild the A2 parent images and all PLC compiler/runtime dependencies, or (b) share legally redistributable, immutable image artifacts with verified digests and reproducible commands. Neither is established by the current archive. Do not present image IDs as accessible binaries or claim that the 180-run CSVs can be recreated from the compact CSVs alone.
