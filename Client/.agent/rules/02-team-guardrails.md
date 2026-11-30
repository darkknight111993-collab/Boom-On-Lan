# Multi-Agent Team Guardrails

## 1. Scope & Read-Only Source
- `\AnalizeVNClient` is READ-ONLY. Do not modify, move or delete `ca.exe.c`, `ca.exe.g.c`, or the `.i64` file.
  Exception: renaming functions / defining structs inside the IDA database via MCP, ONLY if the user explicitly allows it.
- Only modify files listed in the assigned task spec under `docs/migration/tasks/`.
- Never edit shared files (`project.godot`, autoloads, main scene) in parallel agents without an explicit spec assignment.
- Never commit directly to `main`; work on a feature branch or git worktree.

## 2. Verification & Anti-Loop Limits
- Run the headless test suite before declaring any task complete (see the command in `architecture_map.md`).
- Never delete, skip, or weaken test assertions to make tests pass.
- Retry a failing build/test at most 3 times, then stop and report root cause, logs, hypotheses.

## 3. Anti-Fabrication
- No behavior without evidence. Use `UNKNOWN` instead of guessing.
- Tests must NOT be the only proof: expected values must come from the original code evidence or from `docs/migration/golden/` (recorded from the original client), not only from the agent's own interpretation.
- Do not mark a row `Verified` unless an independent check passed (see `/review` and `/qa-parity`).

## 4. Artifact Handoff
- Update `parity_matrix.md` status (`Not Started` -> `In Progress` -> `Ported` -> `Verified`) only for symbols actually completed and tested.
- At the end of every task, output a short Walkthrough: functions traced, specs written, Godot files created/updated, commands run, results, and the list of open `UNKNOWN`s.
- Ask the user only for: an `UNKNOWN` that affects behavior, two plausible readings of the same code, a rename/struct write into the IDA database that tools cannot do, or broken tool configuration.
