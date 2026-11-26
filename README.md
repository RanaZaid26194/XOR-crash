# XOR Crash

XOR Crash is a first-person driving game inspired by Dr. Driving Lite, developed for our Computer Organization and Assembly Language (COAL) university course. The game runs in 16-bit real mode on an 8086/8088 CPU target using VGA mode 13h (320x200 resolution with 256 colours). Players view the road from the car cockpit with an orange bonnet, steering wheel, dashboard gauges, pedals and indicator buttons, navigating down a multi-lane highway with oncoming traffic, managing time and fuel, and finally maneuvering into a marked parking bay.

## Tools Setup

The required binaries (`nasm.exe`, `dosbox.exe`, and `afd.exe`) go inside the `tools/` folder. These files are kept locally and are ignored by git so they are not committed to the repository.

## How to Build

To assemble the source code into a flat .COM binary:

```cmd
build.bat
```

This runs NASM to build `src\main.asm` into `build\xorcrash.com`:

```cmd
tools\nasm.exe -f bin src\main.asm -o build\xorcrash.com
```

If assembly encounters any error, the script prints an error message and stops.

## How to Run (NASM + DOSBox)

To build and run directly in DOSBox:

```cmd
build.bat run
```

Alternatively, you can open DOSBox manually and mount the project directory:

```text
mount c .
c:
build\xorcrash.com
```

## How to Debug (AFD)

We use the Advanced Fullscreen Debugger (AFD) to step through instructions and inspect CPU registers, flags and memory.

To debug the binary:

1. Launch DOSBox.
2. Mount the repository folder and switch to drive C:.
3. Launch AFD with our binary:

```text
tools\afd.exe build\xorcrash.com
```

Inside AFD, use F1 or F2 to single-step instructions and inspect registers.

## Controls

| Key | Action |
| --- | --- |
| 1 | Select Highway level in start menu |
| 2 | Select Parking level in start menu |
| Up Arrow | Accelerate forward |
| Space | Brake gradually down to 0 |
| Left Arrow | Steer left (highway lane change / parking crawl steering) |
| Right Arrow | Steer right (highway lane change / parking crawl steering) |
| Down Arrow | Reverse (active only at speed 0, crawl backwards) |
| Esc | Return to Start Menu (from within level), or exit to DOS (from Start Menu) |

## Phases and Deadlines

| Phase | Content | Deadline |
| --- | --- | --- |
| Phase 1: Screen Setup | Static screen layout with all 10 visual elements in VGA mode 13h | Wednesday, 18 November 2026 |
| Phase 2: Highway Driving and Collisions | Controls, oncoming traffic movement, scoring, collision detection, time and fuel drainage | Monday, 23 November 2026 |
| Phase 3: Parking (Final) | Start menu, parking bay scene, parking proximity sensor, end-to-end game flow | Sunday, 29 November 2026 |

## Who Worked on What

The work is split by layer. Zaid owns the world scene (road, traffic, bonnet, time bar, parking 3D scene, scenery) and the program setup. Ahsan owns the instruments and text on top (wheel, pedals, indicator buttons, speed box, fuel bar, distance and score) and the shared drawing helpers.

| Feature / Task | Assigned Partner | Scope / Module | Status |
| --- | --- | --- | --- |
| Road and lane lines | Zaid | World perspective, sky and grass, highway boundary, lane dashes (`scene.asm`) | Done |
| Traffic cars | Zaid | Fixed vehicle boxes on the lanes, perspective sizes, color accents (`scene.asm`) | Done |
| Bonnet and cockpit view | Zaid | Orange bonnet geometry, dashboard contour, cockpit frame (`scene.asm`) | Done |
| Time bar | Zaid | Vertical bar on the left edge, frame outline, progress fill (`scene.asm`) | Done |
| Setup and draw order | Zaid | Mode 13h init, palette, calling the draw routines in order (`main.asm`) | Done |
| Start Menu & Level Dispatch | Ahsan & Zaid | Interactive selection menu with animated demo highway, menu cards, level dispatch (`menu.asm`, `main.asm`) | Done |
| Parking Lot 3D Scene | Zaid | Perspective lot, parked cars with contact shadows, cones, open U-bay with goal tint, 3D concrete wheel stop, perimeter hazard barrier wall (`scene.asm`) | Done |
| Parking Motion & Camera | Zaid | Forward drive, reverse backing crawl, lateral steering, boundary clamping (`scene.asm`) | Done |
| Parking Collision & Proximity Sensor | Zaid & Ahsan | Collision checks, bay parking goal detection, 3-stage distance proximity sensor (`scene.asm`, `hud.asm`) | Done |
| Roadside Scenery | Zaid | Rare highway and menu roadside trees (broad tiered tree, cone pine tree, circular round tree with 3D depth) (`scene.asm`, `menu.asm`) | Done |
| Steering wheel | Ahsan | Steering wheel rim, center hub, left and right spokes, clipped at the screen edges (`hud.asm`) | Done |
| Distance and score | Ahsan | Top HUD readout text, distance/score layout, "Time" label (`hud.asm`) | Done |
| Speed box | Ahsan | Bottom-left of centre rounded speedometer box, big 7 segment digits "078" with a small km/h label (`hud.asm`) | Done |
| Fuel bar | Ahsan | Bottom-right of centre fuel level gauge, E/F labels, level fill (`hud.asm`) | Done |
| Accelerator and brake pedals | Ahsan | Two rubber pads bottom left, the brake is small and the accelerator is the bigger one, rounded outline with grip ribs, floating 6 px above the bottom edge (`hud.asm`) | Done |
| Indicator buttons | Ahsan | Shared panel between speed box and fuel bar with left arrow, hazard triangle and right arrow, lit/unlit state through `ind_state` (`hud.asm`) | Done |
| Drawing helpers and font | Ahsan | `put_pixel`, `fill_rect`, 8x8 font table, `draw_string` (`gfx.asm`, `font.asm`) | Done |

## Evaluation Rubric Compliance Checklist

All features mandated by the FAST-NUCES COAL Project Evaluation Rubric (100 Marks) are implemented and verified:

| Rubric Component | Max Marks | Status in XOR Crash | Key Verification Details |
|---|---|---|---|
| **Phase 1: Screen Layout & Elements** | 10 | Complete | All 8 HUD elements drawn in exact cockpit locations (`hud.asm`) |
| **Phase 1: Road & Traffic** | 6 | Complete | 3 perspective lanes, dashed divider lines, 3-color traffic cars (`scene.asm`) |
| **Phase 1: Colours & Dashboard** | 4 | Complete | Shaded orange bonnet with cowl vents, dark dashboard bezel, static units |
| **Phase 2: Controls & Movement** | 8 | Complete | Up (Gas), Space (Brake), Left/Right (Lane glide & wheel turn) (`input.asm`) |
| **Phase 2: Traffic Simulation** | 5 | Complete | Steady multi-lane traffic flow with dynamic Z-scaling |
| **Phase 2: Collision Handling** | 8 | Complete | Car stops, score drops -50, hood shudders, driving resumes after cooldown |
| **Phase 2: Time & Fuel Drainage** | 7 | Complete | 18.2 Hz real-time time drain, speed-based fuel burn, red warning gauge |
| **Phase 2: Distance, Score & End** | 7 | Complete | Real-time distance to 1000m, victory banner, game-over reasons |
| **Phase 3: Start Menu** | 5 | Complete | Mode 1 (Highway), Mode 2 (Parking), Esc returns cleanly (`menu.asm`) |
| **Phase 3: Parking Scene** | 5 | Complete | Bay P, parked cars, traffic cones, top level banner |
| **Phase 3: Reverse Control** | 5 | Complete | Down Arrow reverses strictly at speed 0, crawl speed capped at 15 km/h |
| **Phase 3: Parking Sensor** | 5 | Complete | 3-stage ultrasonic radar bar: Green (>80px), Yellow (40-80px), Red (<40px) |
| **Phase 3: Success Condition** | 5 | Complete | Car stopped inside bay, touching nothing -> Mission Accomplished banner |
| **Bonus 1 & 2** | +15 | Complete | Realistic roadside trees, 3D block font, 20° steering wheel turn |
