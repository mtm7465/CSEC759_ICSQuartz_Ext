# Docker reproducibility: ICSQuartz final-v2

This document records the dependency and verification boundary for the published peer-review repository. It is **not** a claim that the entire study rebuilds from a fresh machine.

## Environment and dependency setup

**Recorded experimental host:** VMware-hosted Ubuntu 22.04.5 LTS (x86-64), eight logical CPUs, approximately 16 GiB RAM, Docker Engine 29.8.0. These values describe the original final evaluation, **not minimum requirements** for the CSV check or Rust unit tests. The full six-lane runner requires CPU IDs 1–6 to be available for LibAFL affinity and substantially more disk space for raw statistics.

**Python paths are separate:** The CSV-verification snippets and the final single-seed Bash/Docker runner use Python 3's standard library. Neither requires a virtual environment or third-party Python packages. The author reused an **existing virtual environment from the upstream ICSQuartz project**, rather than creating a new environment for `CSEC759_ICSQuartz_Ext`.

On **2026-12-03**, that existing `(venv)` reported Python **3.10.12**, `loguru==0.7.3`, `pandas==2.3.3`, and `tabulate==0.10.0`. These are *observed versions on that date*, not proven package versions for the original November experiments. The repository's inherited `requirements.txt` is unpinned.

For reviewers wanting an optional Python environment for the upstream ICSQuartz orchestration utilities (not needed for the CSV audit or P1 Bash runner), from the repository root:

```bash
# Requires Python 3 and the venv module (e.g., python3-venv on Ubuntu).
python3 -m venv .venv
source .venv/bin/activate
python -m pip install loguru==0.7.3 pandas==2.3.3 tabulate==0.10.0
python -m pip list --format=freeze | grep -E '^(loguru|pandas|tabulate)=='
```

The package versions above reproduce the observed Python environment only; they do not guarantee that every upstream orchestration path has all dependencies, and no clean-host installation of that workflow has been verified. Do not commit `.venv/` to the repository.

**Toolchains recorded in the committed build sources:**

| Component | Recorded version or reference | Source / boundary |
| --- | --- | --- |
| Host OS / Docker | Ubuntu 22.04.5 / Docker 29.8.0 | `final-work/environment/initial-environment.txt` |
| Rust build base | `rust:1.76.0` | `fuzzers/icsquartz/Dockerfile` |
| Rust nightly | `nightly-2024-07-02` | `fuzzers/icsquartz/Dockerfile` |
| `sccache` | `0.11.0` | `fuzzers/icsquartz/Dockerfile` |
| LibAFL | Commit `7c95afc42fd5e418a6efad3f39122bb915c0a10c` | `fuzzers/icsquartz/Dockerfile` |
| Fuzzer LLVM/Clang | LLVM/Clang 18 packages | `fuzzers/icsquartz/Dockerfile` |
| PLC compiler C++ compiler | `clang++-14` | `compiler/latest.Dockerfile` |
| PLC compiler base | `ghcr.io/corbanvilla/rusty-address-sanitizer:address-sanitizer-x86_64` | Tag only, **not pinned by digest** |
| A3 offline image | Local A2 P1 parent + `cargo build --release --locked --offline` | `fuzzers/icsquartz/Dockerfile.a3-offline` |

The Rust and PLC compiler images are different stages; do not assume one installed Clang version replaces both. These Dockerfile references identify intended build inputs but do not establish that an independent clean build succeeds on a new host.

For a read-only inventory on the original VM, without publishing a full `pip freeze` or private package indices:

```bash
python3 --version
python3 -m pip --version
python3 -m pip list --format=freeze | grep -E '^(loguru|pandas|tabulate)==' || true
command -v rustc >/dev/null && rustc --version || echo 'Host rustc not installed (acceptable for Docker-only fuzzing)'
docker --version
docker image inspect icsquartz-a3-rebuilt:p1 --format '{{.Id}}'
# Optional: inspect Rust inside the already-built fuzzer image (no host Rust installation):
docker run --rm --network none --entrypoint rustc icsquartz-a3-rebuilt:p1 --version
```

**Rust-toolchain distinction:** The host `rustc --version` command returned `Command 'rustc' not found` on 2026-12-03. This is **not evidence that Rust was absent from the Docker build**: the Dockerfile installs `nightly-2024-07-02` and the prebuilt P1 image can be queried independently. Host Rust is optional if running the existing Docker image; for standalone host-side unit tests, install a compatible Rust compiler separately. The existing P1 image was inspected with the network disabled and reported `rustc 1.81.0-nightly (cf2df68d1 2024-07-01)`; `/out/icsfuzz-demo` was present and executable. This verifies the inspected image, not a clean-host rebuild.

**Recommended lighter execution check (requires the already-built P1 image):**

```bash
# One target and one seed; three policies, each with a 120-second budget.
# The script never overwrites results; choose an UNUSED seed.
if [ -e final-work/formal/v2/p1/seed-1012 ]; then
  echo 'Seed 1012 already has output; choose a different unused seed.'
else
  bash final-work/scripts/run-final-seed-libafl6-v2.sh p1 1012 1
fi
```

This performs **three campaigns instead of 180**; it saves fresh raw results under `final-work/formal/v2/p1/seed-1012/`, requires allowed CPU ID 1 and Docker daemon access, and can consume nontrivial disk space. A successful run prints `PASS: p1/<policy> saved` for all three policies and `PASS: matched campaign complete`. The `1012` seed is an optional demonstration, **not part of the published ten-seed primary dataset (1002–1011)**. Different findings from a new randomized run do not, by themselves, invalidate the archived results. The required image is not distributed in this GitHub repository. The single-seed script will refuse to overwrite an existing run directory.

**Observed seed-1012 demonstration (2026-12-03, original VM):** All three P1 policies completed successfully with their 120-second budgets and expected timeout exit code `124`. B0 had 56,489,695 executions and 1 recorded objective (133,593 monitoring snapshots); B1 had 59,782,478 executions and 0 objectives (74,187 snapshots); H1 had 58,297,814 executions and 6 objectives (69,695 snapshots). For every policy, both `fuzzer_stats.json` and `console.log` passed their SHA-256 checks. Counts are observed LibAFL objectives, not independently confirmed unique vulnerabilities. A fresh randomized run may differ. This new seed is excluded from the original primary dataset and the generated raw evidence remains ignored by Git. The demonstration used an **already-built local P1 Docker image** and therefore does not establish clean-machine image reconstruction.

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

From the repository root, run the included `final-work/scripts/check-docker-prerequisites.sh`. It uses `docker info` and `docker image inspect`, checks the required source files, and reports missing prerequisites without building, starting, retagging, or deleting containers/images.

```bash
bash final-work/scripts/check-docker-prerequisites.sh
```

The preflight exits nonzero if a requested image or repository file is missing; this does not by itself mean the source code is broken. To save a local copy, redirect the output to a temporary file outside the repository. The VM used for the original runs had Ubuntu 22.04.5, eight logical CPUs, about 16 GiB RAM, and Docker 29.8.0.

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
