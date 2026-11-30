---
description: Reverse-engineering analyst - trace functions via IDA/MCP and write evidence-backed specs
---
1. Read the assigned task file. Use `ida-pro` MCP (`ca_unpacked.exe.i64`) to fetch ONLY the functions in scope (decompile, xrefs, strings, structs), and cross-check targeted snippets in `ca.exe.c` (`sub_<HEX>`) / `ca.exe.g.c` (`FUN_<08x>` lowercase, same base `0x00400000`) when helpful. Never read `ca.exe.c` or `ca.exe.g.c` as a whole.
2. Group functions by class (vtable / `this` struct) and note inferred names.
3. Write `docs/migration/specs/<system>.md` with this template:
   ```
   # <System>
   ## Behavior summary
   ## Class / state (original class (inferred) -> Godot class); fields and methods with addresses
   ## Formulas and constants (with addresses)
   ## Flow / state machine
   ## Test vectors (input -> expected output; mark source: code-evidence or golden)
   ## Functions covered (address list)  <- used for the coverage check
   ## UNKNOWN
   ```
4. Every statement must cite evidence. Ambiguity -> `UNKNOWN`. Do not write Godot code in this workflow.
5. Update parity_matrix rows to `In Progress` and list all `UNKNOWN`s in the Walkthrough.
