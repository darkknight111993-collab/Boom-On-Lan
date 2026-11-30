---
description: Tech Lead - inventory the decompiled client, design the Godot 4 architecture, split isolated tasks
---
1. Do NOT write production port code in this workflow.
2. Inspect the target Godot project in `\Client` (`project.godot`, existing scenes/scripts/specs) (target language is fixed: GDScript).
3. Using `ida-pro` MCP (`idalib-mcp` on `\AnalizeVNClient\ca_unpacked.exe.i64`; do not use REA MCP or whole-file reads), build an inventory of the original client:
   - Subsystems (main loop, game state, map/tiles, entities, bomb/explosion, items, collision, UI, rendering, audio, input, networking/protocol, file formats).
   - Function list grouped by class (vtable / `this` struct). Rename functions/structs only if the user allowed writes to the IDA database.
4. Build or update `docs/migration/architecture_map.md`:
   - Original subsystem -> Godot equivalent (Node/Scene/Resource/autoload).
   - Tick rate and update-order model, asset/data strategy (use decoded `data/*.json|xml`).
   - Headless test command (e.g. `godot --headless --path \Client -s <test runner>`; GUT or gdUnit4; create a minimal runner if none exists).
5. Build or update `docs/migration/parity_matrix.md` listing EVERY relevant function/struct/table:
   `| Address | Original name (inferred?) | Class | Subsystem | Target Godot file/type | Status | Evidence/Notes |`
   This table is the coverage checklist: a function not listed here counts as MISSED work.
6. Split work into non-overlapping `docs/migration/tasks/task-XX-<system>.md`. Each task must list: addresses/functions in scope, files allowed to edit, expected spec file, acceptance criteria, and golden test cases needed.
7. Ask the user to record golden cases from the ORIGINAL client for high-risk systems (bomb/explosion, movement, collision) into `docs/migration/golden/`.
