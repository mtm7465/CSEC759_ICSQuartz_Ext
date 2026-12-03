# Attribution and Contributions

## Project participants

Student(s): Minn Myint (mtm7465)

## Original research and software

This work builds on ICSQuartz, developed by its
original authors.

Repository:
https://github.com/momalab/ICSQuartz

Pinned upstream commit:
8021bd44f47147776c6394e008bbea23ac993076

The original ICSQuartz framework, LibAFL integration,
scan-cycle infrastructure, and existing compiler/build
components are reused rather than claimed as original work.

Pinned LibAFL commit:
7c95afc42fd5e418a6efad3f39122bb915c0a10c

The upstream repository includes a CC BY-NC-SA 4.0
license. Individual dependency licensing may differ.

## A2 and A3 research work

The research continuation uses three controlled PLC cases:

- P1: Primary stale-state retention benchmark
- C1: Matched state-change control
- V1: Easier re-arming variant

The A3 implementation adds configurable stale-state
retention decisions to ICSQuartz.

Relevant modified source:

- src/icsquartz/lib.rs
- src/icsquartz/scan_cycle/feedback.rs
- src/icsquartz/scan_cycle/mod.rs
- src/icsquartz/scan_cycle/retention.rs

The frozen-source patch contains all differences from
upstream, including any work inherited from A2.

The precise A2/A3 authorship boundary should be confirmed
against earlier development records.

## Material AI assistance

ChatGPT was used for substantial technical assistance,
including:

- Explaining ICSQuartz and research methodology.
- Discussing and refining retention-policy behavior.
- Assisting with implementation and debugging.
- Preparing shell and Python experiment scripts.
- Designing verification and reproduction checks.
- Assisting with result interpretation and documentation.

AI-generated suggestions were not accepted as experimental
evidence by themselves.

## Verification of incorporated output

Verification included:

- Four passing Rust retention-policy unit tests.
- Controlled state-retention mechanism checks.
- Successful formal B0/H1 and B1 experiments.
- AddressSanitizer evidence examination.
- 21-run raw evidence inventory.
- SHA-256 verification of 498 packaged evidence files.
- Recalculation of all 21 metric rows.
- Frozen-source patch reconstruction.
- Byte-identical rebuilds of all three fuzzer executables.

The experiment records include negative and timeout results.

## Contributions requiring final confirmation

This was a solo submission, I contributed all of the work with
the assistance of ChatGPT, which was heavily reviewed each
time it was used. 
