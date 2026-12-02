# XOR Crash

A first-person 3D retro driving and precision parking game written from scratch in **16-bit 8086 Real Mode Assembly** (NASM) for MS-DOS, targeting **VGA Mode 13h** (`320x200`, 256 colours).

No C/C++, no external libraries, and no floating-point instructions—everything from 3D perspective road projection and double buffering to custom typography, hardware keyboard polling, and cockpit instrumentation runs directly on real-mode x86 hardware registers, BIOS/DOS interrupts, and I/O ports.

---

## Screenshots

| Start Menu | Highway Rush |
| :---: | :---: |
| ![Start Menu](assets/menu.png) | ![Highway Mode](assets/highway.png) |
| **Collision & Impact Feedback** | **Precision Parking** |
| ![Collision Feedback](assets/crash.png) | ![Parking Mode](assets/parking.png) |

---

## Features

### Game Modes
- **Start Menu:** Animated 3D block title, cycling hazard stripe, live highway demo background, and keyboard level selection (`1` for Highway, `2` for Parking).
- **Level 1 — Highway Rush:** 3-lane highway with perspective-scaled traffic cars, roadside trees, collectible fuel cans with streak-based burn reduction, collision screen-shake/windshield crack feedback, and distance/score victory rules (`1000m` / `2000` points).
- **Level 2 — Precision Parking:** 3D perspective parking lot with parked vehicles, traffic cones, concrete wheel stop, a marked `P` bay, forward/reverse crawling (`[D]` / `[R]`), and a 3-stage proximity sensor (`Green` / `Yellow` / `Red`) with a flashing alert border.

### Technical Highlights
- **64,000-Byte Double Buffering:** Dynamically allocated via DOS `int 0x21` (`AH=4Ah` / `AH=48h`), blitted to `0xA000` during CRT vertical retrace (`Port 0x03DA`) using `rep movsd` for tear-free rendering.
- **Integer 3D Perspective:** Fixed-point math, bit-shift multiplication, and inverse-depth scaling (`t ~ 1/Z`) for road strips, lane dashes, traffic cars, fuel cans, and scenery.
- **Direct Hardware Input (`Port 0x60` + `int 0x16`):** Reads raw make/break scan codes from the 8042 keyboard controller to detect key release events for smooth pedal easing and steering wheel return physics.
- **Custom Cockpit HUD:** Animated steering wheel (16-bit fixed-point 2D rotation), depressed gas/brake pedals, 7-segment speedometer, segmented LED fuel gauge, turn signal/hazard indicators, life hearts (`5` lives), and countdown time bar.

---

## Quick Start (Windows)

This repository includes the portable `tools/` toolchain (`dosbox.exe`, `nasm.exe`, `afd.exe`) and a pre-assembled binary (`build/XORCRASH.COM`), so no external installation is needed.

### Build & Run
```cmd
build.bat run
```
To assemble `build\xorcrash.com` without launching the game:
```cmd
build.bat
```

### Run Pre-Built Binary Manually in DOSBox
```text
mount c .
c:
build\XORCRASH.COM
```

### Debug with AFD
To step through instructions and inspect CPU registers/flags inside DOSBox:
```text
mount c .
c:
tools\afd.exe build\XORCRASH.COM
```

---

## Controls

| Key | Start Menu | Highway (Level 1) | Parking (Level 2) |
| --- | --- | --- | --- |
| `1` | Start Highway | — | — |
| `2` | Start Parking | — | — |
| `Up Arrow` | — | Accelerate (up to `120 km/h`) | Drive forward (up to `30 km/h`) |
| `Space` | — | Brake to `0 km/h` | Brake to `0 km/h` |
| `Down Arrow` | — | — | Brake to `0`, then shift to Reverse (`R`) & crawl back |
| `Left` / `Right` | — | Switch lanes | Steer laterally |
| `Esc` | Exit to DOS | Return to Start Menu | Return to Start Menu |

---

## Project Structure

```text
XOR-crash/
├── assets/              # Gameplay screenshots for documentation
├── build.bat            # DOSBox + NASM build & launch script
├── build/
│   └── XORCRASH.COM     # Pre-assembled 16-bit flat .COM executable
├── src/
│   ├── main.asm         # Entry point, VGA/palette init, mode dispatcher & loop
│   ├── scene.asm        # 3D road projection, traffic, scenery, collisions & parking lot
│   ├── hud.asm          # Cockpit gauges, pedals, steering wheel, sensors & banners
│   ├── input.asm        # Port 0x60 scan code polling, BIOS queue & movement physics
│   ├── menu.asm         # Start menu UI, 3D block title & demo state isolation
│   ├── pickup.asm       # Collectible 3D fuel cans & streak mechanics
│   ├── gfx.asm          # Off-screen backbuffer, VSync present, put_pixel & fill_rect
│   └── font.asm         # Custom 8x8 bitmap font table & string blitter
└── tools/               # Portable DOSBox 0.74-3, NASM, AFD & SDL runtimes
```

---

## Authors

- **Rana Zaid** — 3D world projection, road/traffic simulation, crash effects, parking scene, scenery & game loop ([`main.asm`](src/main.asm), [`scene.asm`](src/scene.asm))
- **Muhammad Ahsan** — Cockpit HUD instrumentation, graphics/font primitives, Port `0x60` input engine, fuel pickups & start menu ([`gfx.asm`](src/gfx.asm), [`font.asm`](src/font.asm), [`input.asm`](src/input.asm), [`pickup.asm`](src/pickup.asm), [`hud.asm`](src/hud.asm), [`menu.asm`](src/menu.asm))
