# A3 Technical Decisions and Investigation

## Evidence status

This is a retrospective summary of the implemented prototype,
verified source, and recorded experiments. It is not a
contemporaneous development diary.

Primary evidence:
- notes/implementation-investigation-retry.txt
- patches/frozen-vs-upstream.patch
- patches/patch-validation.txt
- tests/smoke-retention-output.txt
- derived/all-runs-with-b1.csv
- raw/ experimental logs

## Decision 1: Bounded stale-state retention

The original behavior resets PLC state when an execution leaves
persistent state unchanged.

This can discard an intermediate state needed by a later input.

The A3 prototype introduces a stale-state streak counter and
a configurable reset threshold.

The depth-aware threshold is:

    P(d) = min(M, 2 + floor(d / s))

where:
- d is scan depth,
- s is the depth step,
- M is maximum patience.

The reset decision occurs when the stale streak reaches P(d).

The implemented immediate-reset configuration has a special
case for maximum patience = 1.

Relevant source:
- src/icsquartz/scan_cycle/retention.rs
- src/icsquartz/scan_cycle/feedback.rs
- src/icsquartz/lib.rs

Verification:
Four retention-policy unit tests passed.

## Decision 2: Shared executable for baseline and prototype

B0 and H1 use the same compiled executable for each benchmark.

B0 is the immediate-reset behavior configured with
maximum patience = 1.

H1 uses maximum patience = 4 and depth step = 4.

B1 is the constant-retention control, using maximum
patience = 2 and depth step = 1000000.

B1 was tested on P1 only.

The comparison controls executable differences within each
benchmark, but B0 is not an unmodified upstream binary.

## Decision 3: PLC state-size ABI correction

The Rust/C boundary was checked to ensure the PLC state-size
declaration matched the C ABI.

The corrected implementation uses the corresponding unsigned
integer ABI representation and converts the size to usize
for the memory-copy operation.

Source evidence:
- src/icsquartz/lib.rs
- src/icsquartz/scan_cycle/feedback.rs

Verification:
- Frozen source compiled in formal Docker builds.
- All three package-based rebuilds succeeded.
- Rebuilt executables matched formal executable hashes.

The exact historical debugging chronology should be supported
by original records where available, rather than inferred
from the final working code.

## Decision 4: Frozen formal implementation

The formal campaigns used the frozen non-tracing A3 source.

Later diagnostic instrumentation in the development working
tree was not used to generate formal comparison results.

The frozen source was preserved independently and compared
against the pinned ICSQuartz upstream revision.

Verification:
- Source patch applied successfully.
- Reconstructed files matched the frozen source byte-for-byte.
- P1, C1, and V1 executable rebuild hashes matched.

## Decision 5: Counter interpretation

LibAFL's Sum aggregator combines the current user-statistic
values across clients rather than accumulating all historical
monitor updates.

The experiments used one active client per campaign.

The stale_state_ measurement is therefore treated as the
latest published cumulative feedback-level counter.

The counter is published periodically and may lag the actual
number of events.

It is not assumed that one reset equals one LibAFL
globally counted execution.

## Pilot interpretation

The H1 mechanism changes reset behavior, but its
vulnerability-discovery advantage was inconsistent.

The constant-retention B1 ablation succeeded on all three
P1 seeds, while H1 succeeded on two.

This does not establish statistical superiority with only
three seeds.

Important limitations:
- Small number of seeds.
- Fixed B0-before-H1 experiment order.
- B1 tested subsequently.
- Controlled synthetic PLC benchmarks.
- Saved crash objectives are not unique vulnerability counts.
- First discovery time comes from monitor snapshots.

## Further investigation

The final evaluation should include:
- More independent seeds.
- Randomized or counterbalanced policy order.
- Previously unseen stateful PLC cases.
- Additional retention thresholds and depth steps.
- Wall-clock cost and throughput comparisons.
- Scaling with increasing PLC state complexity.
