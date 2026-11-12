# XOR Crash

XOR Crash is a first-person driving game inspired by Dr. Driving Lite, developed for our Computer Organization and Assembly Language (COAL) university course. The game runs in 16-bit real mode on an 8086/8088 CPU target using VGA mode 13h (320x200 resolution with 256 colours). Players view the road from the car cockpit with an orange bonnet, steering wheel and dashboard gauges, navigating down a multi-lane highway with oncoming traffic, managing time and fuel, and finally maneuvering into a marked parking bay.

## Tools Setup

The required binaries (
asm.exe, dosbox.exe, and fd.exe) go inside the 	ools/ folder. These files are kept locally and are ignored by git so they are not committed to the repository.

## How to Build

To assemble the source code into a flat .COM binary:

`cmd
build.bat
`

This runs NASM to build src\main.asm into uild\xorcrash.com:

`cmd
tools\nasm.exe -f bin src\main.asm -o build\xorcrash.com
`

If assembly encounters any error, the script prints an error message and stops.

## How to Run (NASM + DOSBox)

To build and run directly in DOSBox:

`cmd
build.bat run
`

Alternatively, you can open DOSBox manually and mount the project directory:

`	ext
mount c .
c:
build\xorcrash.com
`

## How to Debug (AFD)

We use the Advanced Fullscreen Debugger (AFD) to step through instructions and inspect CPU registers, flags and memory.

To debug the binary:

1. Launch DOSBox.
2. Mount the repository folder and switch to drive C:.
3. Launch AFD with our binary:

`	ext
tools\afd.exe build\xorcrash.com
`

Inside AFD, use F1 or F2 to single-step instructions and inspect registers.

## Controls

| Key | Action |
| --- | --- |
| Up Arrow | Accelerate forward |
| Space | Brake gradually down to 0 |
| Left Arrow | Steer one lane left (does nothing at the left edge lane) |
| Right Arrow | Steer one lane right (does nothing at the right edge lane) |
| Down Arrow | Reverse (only active at speed 0, never used for braking) |
| 1 | Select Highway level in start menu |
| 2 | Select Parking level in start menu |

## Phases and Deadlines

| Phase | Content | Deadline |
| --- | --- | --- |
| Phase 1: Screen Setup | Static screen layout with all 8 visual elements in VGA mode 13h | Wednesday, 18 November 2026 |
| Phase 2: Highway Driving and Collisions | Controls, oncoming traffic movement, scoring, collision detection, time and fuel drainage | Monday, 23 November 2026 |
| Phase 3: Parking (Final) | Start menu, parking bay scene, parking proximity sensor, end-to-end game flow | Sunday, 29 November 2026 |

## Who Worked on What

| Feature / Task | Assigned Partner | Scope / Module | Status |
| --- | --- | --- | --- |
| Road and lane lines | Zaid | World perspective, highway boundary, lane dashes | In Progress |
| Traffic cars | Zaid | Oncoming vehicle boxes, perspective scaling, color accents | In Progress |
| Bonnet and cockpit view | Zaid | Orange bonnet geometry, dashboard contour, cockpit frame | In Progress |
| Steering wheel | Zaid | Steering wheel rim, center hub, three-point spokes | In Progress |
| Time bar | Ahsan | Top-left HUD status bar, frame outline, progress fill | In Progress |
| Distance and score | Ahsan | Top HUD readout text, distance/score counter layout | In Progress |
| Speed box | Ahsan | Bottom-center speedometer box, digital font "078 km/h" | In Progress |
| Fuel bar | Ahsan | Bottom-center fuel level gauge, E/F labels, level fill | In Progress |