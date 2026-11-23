# Phase 2 Task Split: Highway Driving and Collisions

This document specifies the architecture, simulation mechanics, and division of work for Phase 2 of the Dr. Driving Lite (XOR Crash) project.

**Status: PHASE 2 - DONE.** Zaid's 4 parts are complete and verified, and all of Ahsan's 3 parts are complete too (see section 5).

---

## 1. Overview and System Architecture

Phase 2 transitions the project from a static display to a fully playable, real-time highway driving game in 16-bit real-mode VGA Mode 13h (320x200, 256 colors) on an 8086 CPU.

### Core Objectives
1. **Interactive Game Loop:** Non-blocking game loop running at ~30–60 FPS synchronized to VGA vertical retrace (`0x03DA`).
2. **Dynamic Road Illusion:** Dashed lane dividers scroll downward proportional to `player_speed`.
3. **Traffic Simulation:** Obstacle cars spawn in 3 lanes and advance toward the player, scaling with perspective depth.
4. **Player Lane Controls:** Player switches between 3 lanes (Left, Center, Right) clamped at road boundaries.
5. **Collision Detection:** Crashing into a traffic car immediately halts the player (`player_speed = 0`), reduces score by 50 points, and triggers a visual/collision state before driving resumes.
6. **Time & Fuel Dynamics:** Time bar continuously drains; fuel drains with driving and triggers low-fuel alert.
7. **Distance & Scoring:** Distance increments toward 1000m target; score increases with distance and decreases on crash.
8. **End of Level:** Victory popup at 1000m; Game Over popup if time or fuel hits 0.

---

## 2. Work Division (Layer-Based Architecture)

Following the strict layer separation established in Phase 1:
- **Zaid** owns the **3D World Simulation & Engine Layer**: the game loop timing, dynamic road scrolling, traffic car animation and perspective scaling, player camera/lane shift, and collision detection.
- **Ahsan** owns the **Controls, HUD Instruments & Game Rules Layer**: keyboard input handling, dynamic speedometer text/needle, distance/score updates, fuel consumption, and game over / victory banners.

| Component | Owner | File(s) | Description | Status |
|---|---|---|---|---|
| **Game Loop & Frame Sync** | Zaid | `src/main.asm` | Vsync timing (`0x03DA`), update & render pipeline, clean DOS exit. | Done |
| **Dynamic Road Animation** | Zaid | `src/scene.asm` | Multi-phase perspective scrolling for white lane dividers. | Done |
| **Traffic Car Simulation** | Zaid | `src/scene.asm` | Moving cars in 3 lanes, perspective Y-depth scaling and respawn pattern. | Done |
| **Player View / Lane Shift** | Zaid | `src/scene.asm` | Camera/bonnet horizontal offset for Left (0), Center (1), Right (2) lanes. | Done |
| **Collision Detection** | Zaid | `src/scene.asm` | Bounding-box intersection in player's lane, triggers speed=0 and penalty. | Done |
| **Keyboard Controls** | Ahsan | `src/input.asm` | Non-blocking `int 0x16` for Up (accel), Space (brake), Left/Right (steer). | Done |
| **HUD Dynamic Numbers** | Ahsan | `src/hud.asm` | Speedometer digits (`player_speed`), Distance/Score rendering. | Done |
| **Fuel & Time Dynamics** | Ahsan | `src/hud.asm` | Fuel bar drain, red warning color on low fuel, time decrement. | Done |
| **Game State & End Banners** | Ahsan | `src/hud.asm` | 1000m Victory screen and Out of Fuel/Time Game Over overlay. | Done |

---

## 3. Shared State Contract (Global Data Interface)

All global game state variables reside in memory accessible by both partners' modules:

```nasm
; --- Shared Game State Variables ---
player_speed        dw 0       ; Current forward speed (0 to 120 km/h)
player_lane         db 1       ; Current lane: 0 = Left, 1 = Center, 2 = Right
player_x_offset     dw 0       ; Visual camera shift (-24, 0, +24) for lane view
road_scroll_phase   dw 0       ; Scrolling phase (0 to 15) for dashed lane lines
road_scroll_accum   dw 0       ; Sub-step accumulator driven by player_speed
distance_m          dw 0       ; Distance traveled in meters (0 to 1000)
player_score        dw 0       ; Current player score
fuel_level          dw 100     ; Remaining fuel (0 to 100)
time_remaining      dw 100     ; Remaining time (0 to 100)
game_state          db 0       ; 0 = In Play, 1 = Victory (1000m), 2 = Game Over
collision_flag      db 0       ; 1 = Collision impact active, 0 = Normal
```

---

## 4. Zaid's Implementation Plan (4 Parts) - [ALL COMPLETED & VERIFIED]

### Part 1: Game Loop Architecture & Dynamic Road Animation - [x] COMPLETE
- [x] Add non-blocking game loop in `src/main.asm` with VGA vertical retrace sync (`in al, 0x03DA`).
- [x] Transform `draw_road_lanes` in `src/scene.asm` to use multi-phase perspective dash tables driven by `road_scroll_phase`.
- [x] Integrate speed-based accumulator so dashes scroll faster as `player_speed` increases.

### Part 2: Dynamic Traffic Car Movement & Depth Scaling - [x] COMPLETE
- [x] Parameterize traffic cars with dynamic world coordinates $(X, Y)$ and lane assignments.
- [x] Scale traffic car widths, heights, and details as they approach the player from horizon ($Y=80$) down to screen bottom ($Y=160$).
- [x] Wrap cars to top when passing camera to form a continuous repeating traffic flow.

### Part 3: Player Lane Switching & View Offset - [x] COMPLETE
- [x] Render road and cockpit with horizontal shift corresponding to `player_lane` (0, 1, 2).
- [x] Update bonnet and road center so driving in the left or right lane correctly alters the first-person perspective.
- [x] Damped spring camera gliding and subtle road yaw during lane transitions.

### Part 4: Collision Detection & Impact Response - [x] COMPLETE
- [x] Implement `check_collision` comparing traffic car bounds with player car bonnet at $Y \approx 140..175$ ($Z \in [13900..16667]$).
- [x] On hit: set `player_speed = 0`, decrement `player_score` by 50 (clamped at 0), trigger `collision_flag = 1`.
- [x] Lateral camera position check (`cam_pos` vs `lane_x_tab`) preventing lane-switch teleportation exploits.
- [x] Crash visual feedback: viewport shudder, bonnet tremor, and animated red border frame flash (`draw_crash_flash`).
- [x] Crash car stay (8 frames) followed by safe respawn behind horizon into non-colliding lane.
- [x] Allow player to recover and resume driving once collision cooldown expires.

---

## 5. Ahsan's Implementation Plan - [ALL COMPLETED & VERIFIED]

### Part 1: Input Handler (`src/input.asm`) - [x] COMPLETE
- [x] Non-blocking polling via BIOS `int 0x16` (function `01h` / `00h`), the whole key buffer is emptied every frame so holding a key never lags.
- [x] Up Arrow: accelerate `player_speed` (+5 km/h per step up to 120 km/h).
- [x] Spacebar: gradual braking (-8 km/h per step down to 0 km/h).
- [x] Left / Right Arrow: decrement/increment `player_lane` (clamped between 0 and 2).
- [x] Down Arrow: reverse only when `player_speed == 0` (and not during a crash).
- [x] After the round ends (victory or game over) only Esc still works.
- [x] Pedal key state for the HUD: real key down / key up codes are read from the keyboard port (`0x60`) so the pedals show as pressed while the key is held.

### Part 2: HUD Numerical & Gauge Updates (`src/hud.asm`) - [x] COMPLETE
- [x] Speedometer box: `player_speed` converted to 3 digits (`000` to `120`) and drawn as 7-segment digits with dim unlit segments, `km/h` label and a 12-cell LED strip that follows the speed.
- [x] Fuel gauge: 10 LED cells that drain with driving, switching from green to red when `fuel_level < 25`.
- [x] Time bar: fill length follows `time_remaining`.
- [x] Pace measured with the BIOS clock (18.2 ticks/s), so fuel, time and distance feel the same at any DOSBox speed.

### Part 3: Distance, Scoring & End Condition Logic - [x] COMPLETE
- [x] Distance accumulates in proportion to speed (speed x BIOS ticks, one meter per `DIST_COST`), so 1000 m takes about 75 s at 78 km/h.
- [x] Score grows with distance (`SCORE_PER_M` = 2 points per meter); the 50 point crash penalty is applied in `scene.asm` (never below 0).
- [x] `game_state = 1` when `distance_m >= 1000` (checked first, so reaching 1000 m on the last drop of fuel still wins).
- [x] `game_state = 2` when `fuel_level == 0` or `time_remaining == 0`.
- [x] VICTORY (green) / GAME OVER (red) banner in the middle of the screen with the final score and `ESC TO EXIT`.
- [x] When the round ends the speed is set to 0, so the road, traffic and fuel cans stand still.

### Extra work finished on top of the plan
- [x] Fuel cans (`src/pickup.asm`): a black 3D jerry can with a yellow F comes down the road, driving into it refills the tank and shows FULL. Picking up cans in a row raises the burn cost, missing one resets it.
- [x] Indicator panel (`src/hud.asm`): left, hazard and right symbols that blink on a lane change and during a crash.
- [x] Pedals (`src/hud.asm`, `src/input.asm`): accelerator and brake press down smoothly while the key is held and come back up when it is released.
- [x] Steering wheel drawn in the bottom right corner of the dashboard.
- [x] Double buffering (`src/gfx.asm`, `src/main.asm`, `src/font.asm`, `src/scene.asm`): the frame is drawn into a hidden buffer and copied to the screen after the vertical retrace, which stops the blinking.

---

## 6. Phase 2 Result

| Part | Owner | Status |
|---|---|---|
| Part 1 - Game loop and road animation | Zaid | Done |
| Part 2 - Traffic cars and depth scaling | Zaid | Done |
| Part 3 - Lane switching and view offset | Zaid | Done |
| Part 4 - Collision detection and impact response | Zaid | Done |
| Part 1 - Input handler | Ahsan | Done |
| Part 2 - HUD numbers and gauges | Ahsan | Done |
| Part 3 - Distance, scoring and end conditions | Ahsan | Done |

**Phase 2 is DONE.** The game is playable from start to finish: drive, switch lanes, avoid traffic, keep an eye on fuel and time, and reach 1000 m for the victory screen.