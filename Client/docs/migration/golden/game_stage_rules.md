# Golden Cases — Game Stage Match Lifecycle & Match-End Rules (Task 16)

> Source: `AnalizeVNClient/ca_unpacked.exe.i64` (`0x70A647`, `0x70B57D`, `0x709969`, `0x71E5B5`, `0x7190C6`).

## G-GS1: Classic Team Elimination (`0x70B57D`)
- **Setup:** 2v2 match (Team 0: P0, P1; Team 1: P2, P3).
- **Expected:** Killing P2 does NOT end the match (`alive_teams == 2`). Killing P3 ends the match immediately (`alive_teams == 1`, Team 0 wins).

## G-GS2: Winner Auto-Rescue, Mount Dismount & Input Lock (`0x709969`, `0x7190C6`)
- **Setup:** Last enemy pops while winning P0 is trapped in bubble and winning P1 is riding Airship.
- **Expected:** P0 is auto-rescued (never pops after winning), P1 dismounts Airship, both enter `hurrah`/`cheer`, and all gameplay inputs (`Space`/`Ctrl`/`1..6`/movement) are locked immediately.

## G-GS3: Hurry-Up, 4s Digit Flash & Exact Countdown SFX (`0x71E5B5`)
- **Setup:** 3:00 match (`hurry_up = 1:00`).
- **Expected:**
  - Crossing `< 1:00` plays `Wave/Ntc_HurryUp` once.
  - Seconds `10..4` play `Wave/Ntc_TimerGo` (`165`) once per second.
  - At `<= 4.0s`, timer digits flash red/white.
  - Transition `4s -> 3s` plays `Wave/UI_MissionGameOverCount` (`256`) once (not at `4s`, not repeated at `2s`/`1s`).
  - At `0:00` with `>= 2` teams alive -> `Draw`.
