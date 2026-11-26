# Phase 3 Task Split: Menu and Parking (Final)

This document specifies the architecture, mechanics, and division of work for Phase 3 (the final phase) of the Dr. Driving Lite (XOR Crash) project. Deadline: Sunday, 29 November 2026.

---

## 1. Overview and System Architecture

Phase 3 turns the highway game into the final program: it opens with a start menu, and the player picks the Highway level (Phase 2, unchanged) or the new Parking level. Parking is a small lot with a marked bay, and the player has to reverse and drive into the bay without touching the other cars or the cones. It runs in the same 16-bit real-mode VGA Mode 13h (320x200, 256 colors) with the double-buffered game loop from Phase 2.

### Core Objectives
1. **Start Menu:** Opening screen with two options. Key `1` runs Highway, key `2` runs Parking. After a level ends the game returns to the menu. These two keys are used only in the menu.
2. **Parking Scene:** Two or three parked cars, two traffic cones and a bay marked with the letter P, at fixed positions, drawn in perspective with the same cockpit view.
3. **Reverse Driving:** The Down Arrow reverses the car only at speed 0 (never brakes), so the player can back into the bay at a slow crawl.
4. **Parking Sensor:** A bar shows the distance to the nearest object and changes from green to yellow to red as the car gets closer (three steps).
5. **Level Banner:** A message at the top of the screen shows the level name (`PARKING - LEVEL 2`).
6. **Collision in the Lot:** Touching a parked car or a cone stops the car (`player_speed = 0`) and reduces the score by 50 points, then the player can drive on.
7. **Success Condition:** The level is complete when the car stops fully inside the bay and touches nothing. A short success message is shown. Time or fuel reaching 0 is still Game Over.
8. **Final Hand-in:** Phases 1 and 2 must keep working in the final program. README (how to run, keys, who worked on what), an equal number of commits from both partners, and the tag `phase3`.
9. **Optional Bonus (+15 marks):** Bonus 1 redraws the screens in the original Dr. Driving layout (+10), Bonus 2 turns the steering wheel when steering (+5). Both are due on the same day as Phase 3, and are done only after the main Phase 3 work is finished and tested (see section 6).

---

## 2. Work Division (Layer-Based Architecture)

Following the same layer separation as Phase 1 and Phase 2:
- **Zaid** owns the **3D World Simulation & Engine Layer**: the game mode switch in the loop, the parking lot scene, how the car moves through the lot, and collisions with the parked cars and cones.
- **Ahsan** owns the **Controls, HUD Instruments & Game Rules Layer**: the start menu, the parking controls and reverse, the sensor bar and parking banner, and the success / game over rules.

The work is split evenly: 4 parts each, about the same effort.

| Component | Owner | File(s) | Description |
|---|---|---|---|
| **Game Mode Switch & Level Reset** | Zaid | `src/main.asm` | Menu / Highway / Parking dispatch in the game loop, `reset_level`, world state reset, return to menu. |
| **Parking Lot Scene** | Zaid | `src/scene.asm` | Lot background, parked cars, two cones and the P bay in perspective. |
| **Parking Motion & Camera** | Zaid | `src/scene.asm` | Slow forward and backward driving, sideways steering, position limits. |
| **Parking Collision & Sensor Distance** | Zaid | `src/scene.asm` | Hit check with cars and cones, nearest-object distance, bay check. |
| **Start Menu** | Ahsan | `src/menu.asm`, `src/input.asm`, `src/hud.asm` | Menu screen with Highway / Parking options and the `1` / `2` keys, HUD state reset. |
| **Parking Controls & Reverse** | Ahsan | `src/input.asm` | Down Arrow reverse at speed 0, crawl speed limit, sideways steering keys. |
| **Parking Sensor & Parking HUD** | Ahsan | `src/hud.asm` | Green / yellow / red sensor bar, `PARKING - LEVEL 2` banner, parking HUD variant. |
| **Success Detection & End Messages** | Ahsan | `src/hud.asm`, `src/input.asm` | Parked success rule and message, Game Over in parking, parking rules in the HUD update, back to menu, Highway regression. |
| **Bonus 1: Original Layout - World** | Zaid | `src/scene.asm` | Buildings, original bonnet, lane markings, parking screen look, original traffic car look. |
| **Bonus 1 & 2: Instruments & Wheel** | Ahsan | `src/hud.asm`, `src/input.asm` | Round speedometer and fuel gauge, indicators and hazard, lane guide arrows, gear box, original steering wheel, wheel turning. |
| **README, Tags & Commits** | Both | `README.md` | How to run, keys, who did what, tag `phase3`, equal commits from both accounts. |

---

## 3. Shared State Contract (Global Data Interface)

All Phase 2 variables stay as they are. These are the new global variables for Phase 3, readable by both partners' modules. Zaid writes the ones marked Z and Ahsan writes the ones marked A.

```nasm
; --- New Shared Game State Variables (Phase 3) ---
game_mode           db 0       ; A: 0 = Menu, 1 = Highway, 2 = Parking
park_x              dw 0       ; Z: sideways position of the car in the lot (camera units)
park_z              dw 0       ; Z: how far the car has driven into the lot
reverse_flag        db 0       ; A: 1 = backing up (already in input.asm, Z reads it to move backwards)
steer_dir           db 0       ; A: sideways steering in parking, -1 = left, 0 = none, +1 = right (Z reads it)
park_hit            db 0       ; Z: 1 = the car is touching a parked car or a cone
park_in_bay         db 0       ; Z: 1 = the whole car is inside the P bay
sensor_dist         dw 0       ; Z: distance to the nearest object (0 = touching)
game_state          db 0       ; 0 = In Play, 1 = Victory (1000m), 2 = Game Over, 3 = Parked (new)
```

Agreed rules for these variables:
- `game_state = 3` (parking complete) is set only by Ahsan's success check.
- `player_speed` is always the speed itself (0 up to the crawl limit). The direction comes from `reverse_flag`: 0 = forward, 1 = backing up.
- `reset_level` (Zaid, `main.asm`) calls two reset routines, so each of us only resets his own variables: `reset_world_state` (Zaid) and `reset_hud_state` (Ahsan).
- In parking, a hit takes the same fixed 50 points as on the highway and holds `player_speed` at 0 during the cooldown.
- The sensor has three steps (far = green, near = yellow, very near = red). Both partners agree the two limit values once and write them as `equ` constants at the top of `hud.asm`.

---

## 4. Zaid's Implementation Plan (4 Parts)

### Part 1: Game Mode Switch & Level Reset (`src/main.asm`)
- [x] Add `game_mode` to the main loop: mode `0` runs the menu, mode `1` runs the Highway frame (what runs today), mode `2` runs the Parking frame. All modes still go through `present` (double buffer).
- [x] Write `reset_level`, called when a level starts. It calls `reset_world_state` (speed, lane, camera, traffic, `park_x`, `park_z`, `collision_flag`, crash timers) and Ahsan's `reset_hud_state`, so each level starts clean.
- [x] The Parking frame does not call the fuel can routines (no cans in the lot), and the Highway frame stays exactly as it runs today.
- [x] When `game_mode` becomes 0 again (Ahsan's code sets it when a key is pressed after a level ends), the loop shows the menu.
- [x] Esc in the menu exits to DOS, Esc inside a level goes back to the menu.

### Part 2: Parking Lot Scene (`src/scene.asm`)
- [x] Draw the lot background: sky, grey asphalt with painted lines.
- [x] Draw two or three parked cars at fixed places, reusing the traffic car drawing (`tc_*`) with new colors.
- [x] Draw two traffic cones (orange body with a white stripe) at fixed places.
- [x] Draw the P bay as a green rectangle with a white `P`, between the cones.
- [x] Scale everything with distance like the highway cars, so objects grow as the car drives toward them. Bonnet and dashboard stay as they are (`draw_bonnet`).

### Part 3: Parking Motion & Camera (`src/scene.asm`)
- [x] Move the car through the lot slowly: forward when speed is above 0, backward when `reverse_flag = 1`. Update `park_z`.
- [x] Sideways movement from `steer_dir` (set by Ahsan's input code) in small steps, updates `park_x` (smooth glide, like the lane change in Phase 2).
- [x] Clamp `park_x` and `park_z` so the car cannot leave the lot.

### Part 4: Parking Collision & Sensor Distance (`src/scene.asm`)
- [x] Box check between the car and each parked car and cone using `park_x` and `park_z`.
- [x] On a touch: `park_hit = 1`, `player_speed = 0`, score minus 50 (clamped at 0) and a short crash cooldown like Phase 2, then the player can drive on or reverse away.
- [x] Every frame, compute the distance to the nearest parked car or cone and store it in `sensor_dist`.
- [x] Set `park_in_bay = 1` only when the whole car body is inside the P bay rectangle.

---

## 5. Ahsan's Implementation Plan (4 Parts)

### Part 1: Start Menu (`src/menu.asm`, `src/input.asm`)
- [x] New `draw_menu`: menu screen drawn over the real highway scene with the game name `XOR CRASH`, `1  HIGHWAY` and `2  PARKING` (uses `draw_string` from `font.asm`).
- [x] `poll_menu_keys`: key `1` sets `game_mode = 1`, key `2` sets `game_mode = 2`, then calls Zaid's `reset_level`. These two keys do nothing outside the menu.
- [x] `reset_hud_state`: puts the HUD and rules variables back to their start values (fuel 100, time 100, score 0, distance 0, accumulators, `game_state`, `reverse_flag`, pedals, fuel can state). Zaid's `reset_level` calls it.
- [x] Add `%include "src/menu.asm"` in `main.asm` and agree with Zaid where the mode switch calls `draw_menu` (Part 1 of his plan).

### Part 2: Parking Controls & Reverse (`src/input.asm`)
- [x] Down Arrow: reverse only when `player_speed == 0` (it already sets `reverse_flag`). While it is held, `player_speed` is a small crawl speed (for example 5 km/h) and goes back to 0 when the key is released. It never brakes.
- [x] Up Arrow clears `reverse_flag` and drives forward again; Space brakes gradually to 0 as before.
- [x] In parking, limit the speed to a slow crawl (for example 0 to 20 km/h) so parking is possible.
- [x] Left / Right Arrow in parking set `steer_dir` (-1 left, +1 right, 0 when released). Zaid's Part 3 moves `park_x` from it.

### Part 3: Parking Sensor & Parking HUD (`src/hud.asm`)
- [x] `draw_parking_sensor`: a small bar under the P bay with the `SENSOR` label and three colored steps (green, yellow, red) that follow `sensor_dist`. Unlit steps are dim grey, same style as the speed and fuel LED cells (`draw_cells`). Drawn only when `game_mode = 2`.
- [x] Top banner in a rounded dark box with `PARKING - LEVEL 2` in the middle.
- [x] In parking, keep SCORE and the time bar, hide the `DIST ... / 1000 m` text, and let the speedometer show the small crawl speeds (for example `005`).

### Part 4: Success Detection, End Messages & Level Return (`src/hud.asm`, `src/input.asm`)
- [x] Success rule in `update_hud_state` (parking only): `player_speed = 0`, `park_in_bay = 1` and `park_hit = 0` at the same moment sets `game_state = 3`. Parking gives a bonus score on success (`PARK_BONUS` plus time and fuel left).
- [x] Success banner in the middle of the screen with `PARKED`, the final score and `ESC TO MENU`, same style as the VICTORY banner. The GAME OVER banner also works in parking (time or fuel reaches 0).
- [x] After a banner, Esc goes back to the menu (`game_mode = 0` through `return_to_menu`), and the loop shows the menu.
- [x] `update_hud_state` is aware of the mode: in parking, distance does not grow with speed and the 1000 m victory check is skipped (time and fuel still drain and still end the level). Parking starts with `PARK_START_SCORE` (500) and every crash takes 50.
- [x] Regression check: full Highway round from the menu (traffic, crash, fuel, time, VICTORY, GAME OVER) and menu -> level -> menu several times with no old state left behind.

---

## 6. Optional Bonus Tasks (+15 Marks)

Bonus work is due on Sunday, 29 November 2026, together with Phase 3. We start it only when the main Phase 3 checklist (menu, parking, sensor, success) works from start to finish. The game rules stay exactly the same, only the screen becomes more detailed. Bonus 2 is the cheapest, so it goes first.

### Bonus 1: Original Dr. Driving Layout (+10 marks)
The highway and parking screens look like Figures 3 and 4 of the project PDF, with all 10 elements in the same places: time bar, distance and score, lane guide arrows, lane markings, traffic, bonnet, speedometer, indicators and hazard, fuel gauge, steering wheel. The work is split between the world and the instruments.

The time bar, distance and score text and the traffic positions stay as they are now.

#### Zaid's part: World, Bonnet & Traffic Look (`src/scene.asm`)
- [x] Roadside scenery along both sides of the highway in place of plain grass (rare roadside trees cycling across 3 models: broad tiered tree, conical pine tree, and circular rounded tree with 3D depth).
- [x] Original bonnet shape and the dashboard base in the Figure 3 style, and lane markings like the figure.
- [x] Parking screen like Figure 4: perimeter concrete barrier wall with red/white safety trim, white parking lines, target bay with goal tint, 3D concrete wheel stop, parked cars with contact shadows, and cones.
- [x] Traffic cars and parked cars redrawn with the more detailed original look (taillights, windshield, roof, bumper, contact ground shadows).

#### Ahsan's part: Instruments & Wheel Look (`src/hud.asm`, `src/input.asm`)
- [x] Speedometer: high-visibility digital speedometer box with 7-segment big digits, km/h unit label, and 12-segment tachometer LED bar.
- [x] Fuel gauge: 10-segment dynamic LED bar with dynamic color transitions (Green `0x0A` above 30%, Warning Yellow `0x0E`, Danger Red `0x0C`).
- [x] Indicators and hazard: automatic lane-change blinkers and synchronized triple-hazard flasher during collision cooldown (`ind_state`).
- [x] Gear box at the bottom left: transmission indicator displaying `[ D ]` when driving and `[ R ]` while reversing (`reverse_flag`).
- [x] Steering wheel in the original look (dark rim with yellow 12 o'clock center cap and turn markers).
- [x] Ultrasonic radar proximity sensor: 3-stage distance arcs (Green `> 80px`, Yellow `40-80px`, Blinking Red `< 40px` with alert beeps).

### Bonus 2: Steering Wheel Movement (+5 marks)
Works on the simple layout and on the original layout. It is Ahsan's part because the wheel is drawn in `hud.asm` and the keys are read in `input.asm`.

#### Ahsan's part: Wheel Turn (`src/hud.asm`, `src/input.asm`)
- [x] Turn: while Left or Right Arrow is pressed, draw the wheel turned about 20 degrees in that direction.
- [x] Return: when the key is released, the wheel goes back to straight via spring-damper hold decay (`whl_update`).
- [x] Three fixed drawings (straight, left, right) are enough, picked from the key state that `input.asm` already keeps.

---

## 7. Phase 3 Final Sign-Off & Rubric Verification

Both partners have completed and verified all deliverables against the official FAST-NUCES Evaluation Rubric:

| Component | Target Requirement | Implemented Mechanic | Verification Status |
|---|---|---|---|
| **Start Menu** | Key 1 Highway, Key 2 Parking, ESC return | Video memory snapshotting (`mn_enter`, `mn_leave`), 3D block font | **Verified (5/5)** |
| **Parking Scene** | Bay P, parked cars, cones, banner | 3D perspective lot, contact shadows, wheel stop, header | **Verified (5/5)** |
| **Reverse Control** | Down Arrow reverses only at speed 0 | Strict speed 0 check, `[ R ]` gear indicator, 15 km/h reverse crawl | **Verified (5/5)** |
| **Parking Sensor** | Green / Yellow / Red as car gets closer | 3-stage ultrasonic proximity radar arcs on HUD | **Verified (5/5)** |
| **Success Condition** | Stop in bay, touching nothing | In-bay check (`park_in_bay == 1`), `speed == 0`, `park_hit == 0` | **Verified (5/5)** |

- **World & Simulation Layer:** Completed & Signed off by Rana Zaid
- **HUD, Controls & Game Rules Layer:** Completed & Signed off by Muhammad Ahsan

### Even split of the bonus work
Everything drawn in the world (buildings, bonnet, lane markings, parking look, car look) is Zaid's, and everything on the dashboard and HUD (dials, indicators, lane arrows, gear box, wheel and its turning) is Ahsan's, the same layers as Phase 2. If one side finishes early, that person helps with the other side's list so both parts are ready before the deadline and both partners can explain everything in the presentation.