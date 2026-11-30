---
description: Core Porting Developer - implement specs as headless-testable Godot 4 logic
---
1. Read the assigned task file and the spec in `docs/migration/specs/`. Do NOT read the decompile directly; if the spec is insufficient, send the question back to `/analyst` or mark `UNKNOWN`.
2. Follow `.agent/rules/01-c-to-godot4-porting-standards.md`.
3. Implement the logic as pure, headless-testable classes (no scene tree needed), faithful to the spec (bit widths, ordering, edge cases). No TODO stubs.
4. Write tests from the spec's test vectors (and `docs/migration/golden/` when available). Run the headless suite (max 3 retries).
5. Update parity_matrix rows to `Ported` and output a Walkthrough.
