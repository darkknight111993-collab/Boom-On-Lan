---
description: Independent Reviewer (fresh session) - re-check specs against the original functions and audit the diff
---
1. Do not trust the existing spec. Re-fetch the same functions via `ida-pro` MCP (`ca_unpacked.exe.i64`; do not use REA MCP) — and cross-check `ca.exe.c` / `ca.exe.g.c` snippets if needed — then compare statement by statement with `docs/migration/specs/<system>.md`. Report mismatches, missing branches, wrong constants, or evidence that does not support its claim.
2. Run `git diff main...HEAD` and compare the Godot code with the spec.
3. Hunt for decompile/porting pitfalls: wrong integer width or signedness, missing wrap-around, sign extension mistakes, float32/double confusion, off-by-one in pointer-to-index conversion, shallow vs deep copy, update-order differences, hidden per-frame allocations, leaked nodes/resources.
4. Check that no spec claim lacks evidence and that `UNKNOWN`s were not silently resolved by guessing.
5. Report findings by severity: **Critical (breaks parity/crash)**, **Major (subtle bug/perf)**, **Minor (style/clarity)**. Do NOT edit files unless explicitly told to.
