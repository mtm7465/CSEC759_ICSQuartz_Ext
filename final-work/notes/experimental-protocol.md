# Final Project Experimental Protocol

Date: 2026-11-24
Status: Preliminary protocol

## Research questions

RQ1: Effectiveness of bounded stale-state retention.
RQ2: Additional contribution of depth awareness.
RQ3: Computational cost and trade-offs.
RQ4: Scalability with benchmark complexity.

## Comparison policies

B0: Immediate-reset configuration.
B1: Constant bounded retention.
H1: Depth-aware bounded retention.

## Experimental controls

- Comparable resource allocations and campaign budgets.
- Independent, recorded random seeds.
- Randomized policy execution order.
- Identical benchmark executable within each comparison.
- Separate development and formal evaluation evidence.
- Frozen implementation before formal evaluation.
- Preserve successful and unsuccessful outcomes.
- Preserve original raw records.

## Measurements

- Discovery proportion.
- First positive monitor snapshot time.
- First positive snapshot execution count.
- Reported execution throughput.
- Reported cumulative reset count.
- Wall-clock runtime.

## Analysis requirements

- Report per-benchmark results.
- Report uncertainty alongside discovery proportions.
- Treat nondetections as budget-limited outcomes.
- Do not equate saved objectives with unique vulnerabilities.
- Do not interpret reported reset counts divided by global
  executions as an exact reset probability.
- Report negative and mixed findings.

## Scope and limitations

- Use authorized, isolated benchmark environments only.
- Distinguish development, regression and held-out cases.
- Keep historical A3 results separate from final results.
- B0 is a configuration of the modified executable.
- Independent clean-machine reconstruction is unverified.
- B1 and H1 differ in both maximum patience and adaptation.
- Benchmark suitability remains to be established.

## Planned workload

Parameter sensitivity: 30 campaigns.
Main comparison: 180 campaigns.
Scalability: 60 campaigns.

Total planned: 270 campaigns.

The workload remains subject to feasibility and validation.
