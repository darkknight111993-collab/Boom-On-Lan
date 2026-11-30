# Golden Cases — Map Items Lifecycle (`CGOItem`, `CPlayMap`, `CItemMan` / `CGameItemMan`, Task 26)

> Source: `AnalizeVNClient/ca_unpacked.exe.i64` (`0x5B589E`, `0x5B5940`, `0x5B5C2A`, `0x5B617B`, `0x5B61F3`, `0x5B6282`, `0x5BF711`, `0x71FC77`, `0x89C202`, `0x89C7B1`, `0x89C8C2`, `0x89D093`).

## G-MI1: Box Break Pop-Out & Pickup Guard (`0x5BF711`, `0x5B5C2A`, `0x5B589E`, `0x5B6282`)
- **Setup:** Break a `CGOTileFixedBox` containing `Item/ItemBomb` (bóng nước) with `spawn_delay = 3` ticks while a bomber stands adjacent ready to step in.
- **Expected:**
  - Ticks `0..2`: item is hidden (`spawn_delay_ticks > 0`) and `is_pickupable() == false`.
  - Tick `3`: `spawn_delay_ticks` hits `0`, SFX `69` is emitted, item begins `5`-tick (`150ms`) in-place scale pop-out (`state = -1`), still not pickupable.
  - Tick `8`: item transitions to `state = 0`, `scale == 1.0`, `is_pickupable() == true`, bomber eats item -> `bombs_cur += 1`.

## G-MI2: Bomber Death Drop, Parabolic Flight & Undroppable Filter (`0x89C7B1`, `0x71FC77`, `0x5B5940`, `0x89F3DE`)
- **Setup:** Bomber P1 collects `Item/ItemBomb` (`fields[7] == 0`), `Item/ItemRoller` (`fields[7] == 0`), and `RedDevil` (`fields[7] == 1`), then dies (`pop_kill()`).
- **Expected:**
  - `RedDevil` (`fields[7] == 1`) is **never** dropped on death; only droppable items (`Item/ItemBomb`, `Item/ItemRoller`) are eligible for `collect_death_drop_uids()`.
  - Each dropped item spawns on an open nearby cell with `spawn_delay = 10` ticks (`300ms`) and `arc_duration = 15` ticks (`450ms`), peaking at `-40px` vertical hop at midpoint `t = 7`, and cannot be picked up mid-flight.

## G-MI3: Finite Lifetime Fade, 2-Tick Blink & Expiry (`0x5B61F3`, `0x5B61D3`, `0x5B6282`)
- **Setup:** Spawn a finite-lifetime `CGOItem` on the map and step ticks down to `0`.
- **Expected:**
  - `remaining_ticks > 166` (`> ~5.0s`): `alpha == 255`.
  - `67 <= remaining_ticks <= 166` (`~2.0s..5.0s`): `alpha == 170`.
  - `1 <= remaining_ticks <= 66` (`<= ~2.0s`): alternates `alpha == 170` when `(ticks & 3) < 2`, `alpha == 50` when `(ticks & 3) >= 2`.
  - `remaining_ticks == 0`: item expires, disappears from map, and runtime slot is closed.

## G-MI4: Active vs Passive Routing & Protected `attr_id == 209` (`0x89D093`, `0x89CAC8`, `0x5B617B`)
- **Setup:** Bomber picks up `RemoteBomb` (`type 28, charges 3`) and `Item/ItemTrap` (`type 11, p0=2, charges 2`); another cell holds an active item with `attr_id == 209`.
- **Expected:**
  - Both `RemoteBomb` and `Item/ItemTrap` route into `CGOItemBox` (`charges > 0`), never `ApplyPassiveAbility`; placing `Item/ItemTrap` creates `TRAP_MINE` on `CGOTileGround` and consumes 1 charge.
  - Attempting to spawn a new item on top of active `attr_id == 209` is rejected (`can_replace() == false`).
