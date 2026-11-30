---
description: Godot Specialist - scenes, rendering, input, audio, timing and network glue for the ported logic
---
1. Read the assigned task file, the relevant specs and `docs/migration/architecture_map.md`.
2. Implement the Godot layer:
   - Scenes/Nodes that render logic state (TileMap or Sprite2D, AnimatedSprite2D, y-sort/z_index matching the original draw order, nearest-neighbor filtering).
   - Input handling matching the original polling/edge-trigger model.
   - Audio via AudioStreamPlayer (volume/loop matching the original).
   - Fixed-step tick matching the original rate; no per-frame allocations.
   - Network/packet glue (StreamPeer / WebSocket / ENet as appropriate) only according to `specs/network.md`.
3. Keep presentation free of game rules; rules stay in the headless logic classes.
4. Verify the project loads and runs (headless check plus a manual/visual checklist for the user). Output a Walkthrough.
