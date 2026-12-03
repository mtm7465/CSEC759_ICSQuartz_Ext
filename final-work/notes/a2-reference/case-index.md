# A2 Case Index

P1_stale_valuable_state
Role: Primary failed case
Difference of interest: useful ARMED state remains byte-stable after wrong candidates.
Expected behavior: reachable OOB write after ARM + trigger sequence.

C1_state_changes
Role: Matched control
Derived from: P1
Change: adds RetryHeartbeat update while ARMED.
Purpose: make unsuccessful ARMED executions state-changing without changing the vulnerability.

V1_easy_rearm
Role: Additional variant
Derived from: P1
Change: widens ARM interval from 4.00–4.10 to 3.00–5.00.
Pre-run prediction: easier reacquisition should improve discovery if reacquisition cost dominates.
