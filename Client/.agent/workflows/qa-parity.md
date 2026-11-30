---
description: QA Parity Engineer - verify coverage and behavior equivalence with the original client
---
1. Read `parity_matrix.md` and the finished task spec.
2. Coverage check: compare the matrix/function list against the spec's "Functions covered" and the Godot code. Report every function in scope that is not covered (missed work).
3. Search for leftover `TODO`, `FIXME`, `pass`-only branches, commented-out logic, or unresolved `UNKNOWN`s.
4. Parity tests:
   - Run all test vectors, preferring `docs/migration/golden/` (recorded from the original client) over agent-written vectors.
   - Where golden cases are missing for a high-risk system, produce a precise request for the user: scenario to play in the original client and what to record.
5. Run the full headless suite. Mark rows `Verified` ONLY when tests pass AND `/review` has no Critical/Major finding for that system. Otherwise file a structured Bug Report (address/spec line vs Godot file/line, repro steps).
