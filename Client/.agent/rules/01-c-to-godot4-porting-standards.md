# Decompiled C to Godot 4 Porting Standards

## 1. Source of Truth & Evidence
- Sources (all share image base `0x00400000`):
  1. **Sole RE MCP tool:** `ida-pro` MCP (`idalib-mcp`, headless) on `\AnalizeVNClient\ca_unpacked.exe.i64`. REA MCP is set aside and NOT used for static porting.
  2. **Decompile exports (targeted grep/line-range only):** `\AnalizeVNClient\ca.exe.c` (IDA Pro / Hex-Rays, ~73,971 `sub_` defs) and `\AnalizeVNClient\ca.exe.g.c` (Ghidra, ~57,571 `FUN_` defs, 36,977 exact address overlaps — useful for cross-checking types/branches).
  3. **Ground truth:** recorded behavior of the original client (`docs/migration/golden/`).
- **Address & naming mapping:**
  - IDA (`ca_unpacked.exe.i64`, `ca.exe.c`): `sub_<HEX_UPPER>` without leading zeros (e.g. `sub_40114F`), vtables `off_<HEX>` (e.g. `off_C10510`).
  - Ghidra (`ca.exe.g.c`): `FUN_<8_hex_lower>` zero-padded lowercase (e.g. `FUN_0040114f`) or `thunk_FUN_<8_hex_lower>`, vtables `PTR_LAB_<8_hex_lower>` (e.g. `PTR_LAB_00c10510`), plus demangled names (e.g. `std::exception::exception`). Small thunks/wrappers in IDA (e.g. `sub_401007`) may be absent or named differently in `ca.exe.g.c`.
- NEVER read `ca.exe.c` or `ca.exe.g.c` as a whole file. Look up only the needed functions via `ida-pro` MCP or targeted grep/line-range reads.
- Every claim in a spec MUST cite evidence: function address/name + short pseudocode excerpt.
- If evidence is missing or ambiguous, write `UNKNOWN: <question>`. Never guess or invent behavior.
- Hex-Rays output can be wrong (types, merged variables, wrong signedness). Cross-check with assembly when a result looks suspicious.

## 2. Behavior Parity over Structure Parity
- Preserve exact mechanics: timings, state machines, collision math, ordering of updates, edge cases.
- Do NOT force the Godot class layout to mirror the original. Match behavior, not structure.
- Never leave `TODO`, `pass` placeholders, or stubbed branches in a task marked complete.

## 3. Decompiler Artifact Translation Rules
- Map Hex-Rays types carefully: `_BYTE`/`_WORD`/`_DWORD`/`_QWORD`, `__int16`, `LOBYTE/HIBYTE/LOWORD/HIWORD`, `BYTE1(x)`, `SHIDWORD` etc. Keep signedness and bit width exactly.
- GDScript `int` is 64-bit signed: emulate 8/16/32-bit wrap-around and unsigned behavior explicitly with helper functions (masks, sign extension), e.g. `u8()`, `s16()`, `u32()`, kept in one shared utility script. GDScript `float` is 64-bit: emulate float32 rounding where the original uses float32 (e.g. via `PackedFloat32Array` round-trip).
- Floating point: note whether the original uses float32 or double (x87). Mind rounding/truncation (`ftol`, `fistp`).
- Recover classes: group functions by vtable or by the struct that `this` points to (`(*(_DWORD *)this + N)` patterns). Record `original class (inferred) -> Godot class` in the spec. Mark names as inferred when no RTTI exists.
- Binary data/packets: parse field by field with `StreamPeerBuffer` / `FileAccess` (explicit endianness and padding). Never assume struct layout.
- Fixed-size char buffers and legacy code pages: preserve where formats/protocol depend on them.

## 4. Godot 4 Architecture Rules
- Decouple simulation from presentation: pure logic in `RefCounted`/`Resource` classes or plain scripts, testable headless with no scene tree. Scenes/Nodes only render and forward input.
- Match the original tick rate with a fixed-step accumulator in `_physics_process`, or set `Engine.physics_ticks_per_second` accordingly. Keep deterministic update ordering.
- Load static data (tiles, items, stats) from the already decoded `data/*.json|xml` into `Resource`s.
- Avoid per-frame allocations in hot paths (`_process`, `_physics_process`): reuse arrays, avoid creating Dictionary/Array/String each frame.
- Verify coordinate origin, pixel snapping, texture filter (`TEXTURE_FILTER_NEAREST` for pixel art), draw order (z_index/y-sort) against the original.
- Free resources properly (`queue_free`, no leaked nodes/signals when changing scenes).

## 5. Language & Comments
- Target language is **GDScript only** (Godot 4). Do not add C# or GDExtension code.
- Use static typing everywhere (`var x: int`, typed function signatures, typed arrays, `class_name` for logic classes). Prefer `PackedByteArray`/`PackedInt32Array` for binary/tile data.
- Logic classes extend `RefCounted` (or `Resource` for data) so they can be tested headless; only presentation scripts extend `Node`.
- Concise, polite English comments focused on non-obvious decisions and original references (e.g. `# From sub_4A1230 (Bomb::Explode)`).
