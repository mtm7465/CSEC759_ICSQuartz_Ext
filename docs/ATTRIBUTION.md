# Attribution, reuse, and contributions

**Project:** CSEC759_ICSQuartz_Ext — Bounded Depth-Aware Stale-State Retention  
**Student researcher:** Minn Myint  
**Course:** CSEC 759, Fall 2026

## Original research and reused code

This project extends **ICSQuartz**, developed by Corban Villa, Constantine Doumanidis, Hithem Lamri, Prashant Hari Narayan Rajput, and Michail Maniatakos:

> Villa et al., *ICSQuartz: Scan Cycle-Aware and Vendor-Agnostic Fuzzing for Industrial Control Systems*, Network and Distributed System Security Symposium (NDSS), 2025.

- Original source: <https://github.com/momalab/ICSQuartz>
- Research paper: <https://www.ndss-symposium.org/ndss-paper/icsquartz-scan-cycle-aware-and-vendor-agnostic-fuzzing-for-industrial-control-systems/>
- Upstream source revision recorded for this study: `8021bd44f47147776c6394e008bbea23ac993076`
- Preserved original instructions: [`UPSTREAM_README.md`](UPSTREAM_README.md)
- Original distribution license: [`../LICENSE`](../LICENSE) — Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0)

The original ICSQuartz fuzzing architecture, LibAFL integration, PLC scan-cycle execution and reset machinery, compiler infrastructure, and existing benchmark families are reused components, **not** claimed as new student contributions. The recorded LibAFL dependency revision is `7c95afc42fd5e418a6efad3f39122bb915c0a10c` (<https://github.com/AFLplusplus/LibAFL>).

## Contributions in this course project

The work contributed during the A2/A3/final-project sequence includes:

1. **Retention mechanism:** a configurable stale-state reset policy with constant and depth-aware modes, integrated into the existing ICSQuartz feedback path. The relevant source is `fuzzers/icsquartz/src/lib.rs`, `fuzzers/icsquartz/src/scan_cycle/mod.rs`, `fuzzers/icsquartz/src/scan_cycle/feedback.rs`, and the added `fuzzers/icsquartz/src/scan_cycle/retention.rs` (including four rule unit tests).
2. **Constructed PLC benchmarks:** P1 (`benchmarks/a2_p1_stale_valuable_state/`), C1 (`benchmarks/a2_c1_state_changes/`), and V1 (`benchmarks/a2_v1_easy_rearm/`). W0, T1, and T2 are pre-existing or reused scan-cycle benchmark cases and are not claimed as newly developed targets.
3. **Experimental tooling and build adaptations:** project-specific Dockerfile adjustments, local build/smoke-test scripts, environment and dependency records, and the final six-lane evaluation scripts under `final-work/`.
4. **Study and analysis:** the B0/B1/H1 comparison on six PLC benchmarks with ten matched seeds per combination (180 primary campaigns), the summary CSVs, audit records, interpretation, report, and presentation.

The policy changes *when* the existing state-restoration mechanism is invoked, not how PLC state is restored or how upstream LibAFL mutates inputs. B0 represents the original immediate-reset behavior **configured within the modified executable**, rather than a separately evaluated untouched upstream binary. Saved LibAFL objectives are not presented as independently confirmed unique vulnerabilities.

These contributions are listed at the **combined course-project level**. The precise change-by-change chronological boundary between A2 and A3 is not asserted here; earlier notes remain in `final-work/notes/a3-reference/` for provenance.

## AI-assisted work and verification

ChatGPT provided material assistance with research comprehension, implementation troubleshooting, experiment scripts, analysis discussions, documentation, and repository preparation. The student reviewed and integrated this assistance. The reported findings are based on the recorded source, test outputs, campaign data, and audit artifacts—not on AI-generated claims alone. Reviewers should use the included evidence and stated reproducibility limitations to assess the results.

## Licensing and third-party notices

The upstream ICSQuartz project identifies its distribution license as **CC BY-NC-SA 4.0**. The original [`LICENSE`](../LICENSE) is retained. For upstream material and adaptations covered by that license, preserve author credit, a link to the license and original source, and an indication that changes were made; observe the noncommercial and ShareAlike conditions. See <https://creativecommons.org/licenses/by-nc-sa/4.0/>.

**Third-party content may be governed by separate terms.** For example, the bundled OSCAT library has its own license at [`../compiler/libs/oscat/LICENSE`](../compiler/libs/oscat/LICENSE) and asks distributors to credit **OSCAT** and link to <https://www.oscat.de/>. Other bundled tools and dependencies, including LibAFL, may have independent notices or licenses. Nothing in this document replaces or overrides those licenses, and inclusion here does not imply that all files share one license.

This repository is an independent educational research extension and is **not an official ICSQuartz release or an endorsement by the upstream authors**.
