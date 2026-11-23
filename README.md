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