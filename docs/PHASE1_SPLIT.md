# Phase 1 Task Split: Screen Setup

This document specifies the architecture, screen layout, and division of work for Phase 1 of the Dr. Driving Lite (XOR Crash) project.

---

## 1. Overview and Screen Architecture

Phase 1 requires drawing the complete static cockpit scene in VGA Mode 13h (320x200, 256 colors) without animation. All 10 visual elements from Figure 1 of the course project specification must be visible at their designated positions.

### Video Memory and Coordinate Layout

- Mode: VGA 13h (320 columns x 200 rows, linear byte per pixel).
- Segment Base: `0xA000:0000` (loaded into ES).
- Pixel Offset Calculation:

```text
offset = (Y * 320) + X = (Y << 8) + (Y << 6) + X
```

Screen Regions:

- Y: 0 .. 86: Sky backdrop (light blue/cyan) and upper HUD.
- Y: 87: Horizon line dividing background sky from terrain.
- Y: 87 .. 142: Road in perspective, road shoulders (green terrain), and traffic vehicles.
- Y: 143 .. 199: Cockpit view (orange car bonnet from Y 143, dark gray dashboard (colour `0x12`) from Y 167, steering wheel, pedals, speed box, indicator box, fuel bar).

---

## 2. Work Division

The 10 elements are split 4 for Zaid and 6 for Ahsan, because the pedals and the indicator buttons are dashboard instruments and sit on Ahsan's layer. The split is by layer, not by element, so neither partner has to ask the other for coordinates while coding. Zaid owns everything that lives in the 3D world: the road, the cars sitting on it, the bonnet, and the time bar on the left edge. Ahsan owns the instruments and text drawn on top of the scene, plus the shared drawing helpers.

| # | Zaid: World Scene & Cockpit Frame | Ahsan: Instruments, Text & Helpers |
|---|---|---|
| 1 | Road and Lane Lines (Element 3) | Distance & Score (Element 2) |
| 2 | Traffic Obstacle Cars (Element 4) | Speedometer Box (Element 6) |
| 3 | Bonnet & Dashboard (Element 5) | Fuel Gauge Bar (Element 7) |
| 4 | Time Bar (Element 1) | Steering Wheel (Element 8) |
| 5 | none | Accelerator and Brake Pedals (Element 9) |
| 6 | none | Indicator Buttons (Element 10) |
| 7 | main.asm, mode 13h setup, palette | gfx.asm and font.asm (shared helpers) |

Difficulty is balanced on both sides. Each person gets one hard item (the road for Zaid, the wheel for Ahsan), two medium items and one easy item, plus a setup job of about the same size. Ahsan also took the pedals (medium) and the indicator buttons (easy) on top of that.

- Hard: Zaid has the road and lane lines, Ahsan has the steering wheel.
- Medium: Zaid has the traffic cars and bonnet, Ahsan has the speed box, distance and score, and pedals.
- Easy: Zaid has the time bar, Ahsan has the fuel bar and indicator buttons.
- Setup: Zaid has main.asm, mode 13h and palette, Ahsan has gfx.asm and font.asm.

---

## 3. Shared Contract

Agree on this once and then each person works alone in their own files. Nothing below needs a second conversation.

### 3.1 Files and Owners

- `src/main.asm` (Zaid, In Progress): entry point, mode 13h init, palette, draw order, wait for key, back to text mode.
- `src/scene.asm` (Zaid, In Progress): draw_road_lanes, draw_traffic, draw_bonnet, draw_time_bar.
- `src/hud.asm` (Ahsan, Done): draw_dist_score, draw_speed_box, draw_fuel_bar, draw_steering_wheel, draw_pedals, draw_indicators.
- `src/gfx.asm` (Ahsan, Done): put_pixel, fill_rect.
- `src/font.asm` (Ahsan, Done): 8x8 font table, draw_string.

main.asm includes the other files. Nobody edits a file they do not own.

### 3.2 Draw Order

main.asm calls the routines in this order, so overlapping parts layer correctly:

| Step | Routine | Owner |
|---|---|---|
| 1 | draw_road_lanes (sky, grass, road, lane lines) | Zaid |
| 2 | draw_traffic | Zaid |
| 3 | draw_bonnet (bonnet and dashboard cowl) | Zaid |
| 4 | draw_time_bar | Zaid |
| 5 | draw_dist_score | Ahsan |
| 6 | draw_speed_box | Ahsan |
| 7 | draw_fuel_bar | Ahsan |
| 8 | draw_steering_wheel | Ahsan |
| 9 | draw_pedals | Ahsan |
| 10 | draw_indicators | Ahsan |

Steps 1 to 4 are Zaid's, steps 5 to 10 are Ahsan's. The speed box, fuel bar, wheel, pedals and indicator box sit on top of the dashboard, which is why they come after the bonnet.

### 3.3 Screen Zones

Each person only draws inside their own zones. These were re-measured from Figure 1 of the course PDF scaled to 320x200 (about plus or minus 3 px). They replace the older approximate values, so read the horizon in Module 1 as Y 87 and the dashboard as starting at Y 167.

| Element | Owner | Approx. position |
|---|---|---|
| Time bar (vertical) | Zaid | X 8 to 13, Y 20 to 138 |
| "Time" label | Ahsan | X 3, Y 13 (own row under SCORE, just above the time bar) |
| Distance and score text | Ahsan | SCORE top left at X 2, Y 2 (yellow). DIST top right from X 198 to 318, Y 2 (white) |
| Horizon | Zaid | Y 87 |
| Bonnet and dashboard | Zaid | Orange bonnet arch from Y 143, dark gray dashboard (colour 0x12) Y 167 to 199 |
| Accelerator and brake pedals | Ahsan | Brake X 9 to 26, Y 164 to 193. Accelerator X 30 to 51, Y 146 to 193. Both float 6 px above the bottom edge |
| Speed box | Ahsan | X 58 to 117, Y 178 to 199 |
| Indicator box (left, hazard, right) | Ahsan | X 124 to 181, Y 178 to 199. Symbols sit in 16 x 16 cells at X 129, 146 and 163 |
| Fuel bar | Ahsan | X 187 to 250, Y 178 to 199. "FUEL" label Y 182, cells Y 190 to 195, "E" and "F" on both sides of the cells at Y 191 |
| Steering wheel | Ahsan | centre about X 299, Y 179, outer radius about 42, cut off by the right and bottom screen edges |

Bottom strip of the dashboard, left to right: pedals (X 9 to 51), speed box (58 to 117), indicator box (124 to 181), fuel bar (187 to 250), steering wheel. None of them overlap.

### 3.4 Helper Conventions (gfx.asm and font.asm)

Every helper preserves all registers it touches, sets ES to `0xA000` itself, and restores the old ES before returning.

- `put_pixel`: AX = x, BX = y, SI = colour (low byte).
- `fill_rect`: AX = x, BX = y, CX = width, DX = height, SI = colour (low byte).
- `draw_string`: DS:SI = zero terminated string, AX = x, BX = y, DL = colour.

Zaid does not need draw_string in Phase 1.

### 3.5 If gfx.asm Is Not Pushed Yet

Ahsan pushes gfx.asm first, ideally on day one. Until then, Zaid keeps a small temporary fill_rect on his own machine for the time bar and codes against the convention above. He does not commit the temporary copy. Once gfx.asm is on the repo, he pulls and deletes his copy. Zaid writes his own line routine and polygon fill inside scene.asm, because only the road and bonnet use them. Ahsan writes his own ring and spoke routine inside hud.asm for the wheel.

---

## 4. Detailed Component Specifications

### Module 1: World Scene & Cockpit Frame (Assigned to: Zaid)

#### 1. Road and Lane Lines (`draw_road_lanes`)

Location: Spans from horizon (Y = 80) down to bottom cockpit border (Y = 200).

Background & Shoulders:

- Sky fill: rows 0 to 79 in light blue (color 0x33 or 0x37).
- Grass verges: left and right triangles flanking the road in green (color 0x02 or 0x2F).

Road Geometry:

- Symmetrical perspective trapezoid narrowing toward the horizon.
- Top road width at horizon (Y = 80): X = 120 to 200 (width: 80 px).
- Bottom road width (Y = 200): X = 20 to 300 (width: 280 px).
- Surface color: asphalt gray (color 0x18 or 0x19).

Lane Dividers:

- Two perspective dividing lines splitting the road into 3 distinct lanes (Left, Center, Right).
- Dashed white markings (color 0x0F): shorter dashes with tight spacing near horizon; longer dashes with wider spacing towards the bottom.

#### 2. Traffic Obstacle Cars (`draw_traffic`)

Location: Positioned statically on the road lanes at fixed perspective depths. Since Zaid draws the road too, the lane positions are his own and there is nothing to agree with Ahsan.

- Car 1 (Distant, Center Lane): approx X = 152, Y = 92, size ~16x10 px.
- Car 2 (Mid range, Left Lane): approx X = 100, Y = 118, size ~26x16 px.
- Car 3 (Optional / foreground, Right Lane): approx X = 210, Y = 135, size ~34x20 px.

Visual Styling:

- Multi layer rectangular boxes to create a 2.5D vehicle silhouette.
- Colored main body (e.g., blue 0x01 / red 0x04).
- Dark rear windshield / roof panel (color 0x08 or cyan 0x03).
- Red rear tail lights (color 0x28) on both edges.
- Dark shadow baseline underneath representing tires on the asphalt.

#### 3. Car Bonnet and Dashboard (`draw_bonnet`)

Location: Centered at the bottom of the screen (Y = 150 to 200).

Bonnet Geometry:

- Distinctive Dr. Driving orange hood (color 0x2A / 0x2B in standard VGA palette).
- Slanted side edges converging slightly upward to emphasize the first person view from inside the cabin.
- Subtle central crease line running down the hood center (X = 160).

Dashboard Cowl:

- Dark gray / black trim (Y = 150 to 165) defining the windshield lower frame and cockpit contour.

#### 4. Time Bar (`draw_time_bar`)

Location: Vertical bar on the left edge of the screen, matching Figure 1 (X = 8 to 13, Y = 20 to 138).

Components:

- Frame: 1 pixel border rectangle in dark color (color 0x00).
- Bar Fill: solid red fill (color 0x0C) from the bottom up, filled to about 60% for the static scene.

Note: The "Time" text label is drawn by Ahsan as part of draw_dist_score, so this routine does not need the font.

#### 5. Entry Point and Setup (`main.asm`)

- Switch to mode 13h with INT 10h (AX = 0013h), set ES = 0xA000, set up the palette.
- If any palette entry is reprogrammed (for example a custom orange), note the new index in the README so Ahsan's colors still match.
- Call the draw routines in the order from section 3.2, wait for a key, then return to text mode (AX = 0003h) and exit.

### Module 2: Instruments, Text & Helpers (Assigned to: Ahsan)

#### 1. Distance and Score Display (`draw_dist_score`)

Location: SCORE top left, DIST top right (Y = 2 to 18).

Components:

- Distance readout: "DIST 420 / 1000 m" at X = 198, Y = 2 in white (color 0x0F), ends at X 318.
- Score readout: "SCORE 4793" at X = 2, Y = 2 in yellow (color 0x0E).
- "Time" label: small white text at X = 3, Y = 13, sitting just above Zaid's time bar.
- Text rendering: character bitmap plotting using the font table in font.asm (standard 8x8 character cells).

#### 2. Speedometer Box (`draw_speed_box`)

Location: Left of centre on the lower dashboard (X = 58 to 117, Y = 178 to 199).

Components:

- Housing: rounded panel (color 0x00 background with a 1 px light gray 0x07 border, corners cut by 2 px).
- Speed Value: large digital readout "078" drawn as 7 segment digits with 1 px strokes, 7x11 px each, in yellow (color 0x0E).
- Speed Unit: tiny 5 px tall "km/h" in white (color 0x0F) below the digits, drawn from its own small bitmaps.

#### 3. Fuel Gauge Bar (`draw_fuel_bar`)

Location: Right of centre on the dashboard (X = 187 to 250, Y = 178 to 199).

Components:

- Header: small "FUEL" text above the left end of the gauge.
- Markers: "E" (Empty) and "F" (Full) in gray (color 0x07) on the left and right sides of the cells at Y 191.
- Gauge Bar: framed horizontal bar filled to ~50% in green/amber (color 0x02 / 0x2C) representing half tank for the static scene.

#### 4. Steering Wheel (`draw_steering_wheel`)

Location: Right side of the cockpit (center approx X = 299, Y = 179). The wheel is cut off by the right and bottom screen edges, so drawing must be clipped.

Geometry:

- Outer wheel rim: circular border ring (outer radius ~42 px, inner radius ~36 px) in near black (color 0x00), like Figure 1.
- Central horn hub: solid dark gray disk (radius ~11 px, color 0x08).
- Spokes: a left and a right horizontal spoke (5 px thick, near black) joining the rim to the hub. The right one runs off the screen edge.

#### 5. Accelerator and Brake Pedals (`draw_pedals`)

Location: Bottom left of the dashboard, X = 9 to 51. Both pedals float 6 px above the bottom edge (they end at Y = 193), so the bottom corners are rounded and outlined like the top ones.

Components:

- Brake: the smaller pedal on the far left, X = 9 to 26, Y = 164 to 193 (18 x 30 px).
- Accelerator: the bigger pedal next to it, X = 30 to 51, Y = 146 to 193 (22 x 48 px).
- Look: plain grippy rubber pads with no text. Black rounded outline, dark rubber body (color 0x17), a light glint along the top, light shading on the left side and darker shading on the right side, and horizontal grip ribs (a dark groove with a lit lip under it).
- Both pedals are drawn by one routine (draw_pedal) that reads its size and position from variables, so the two calls only differ in the numbers.
- Static for Phase 1, nothing reacts to touch yet.

#### 6. Indicator Buttons (`draw_indicators`)

Location: Between the speed box and the fuel bar, one shared rounded panel at X = 124 to 181, Y = 178 to 199 (same look as the speed and fuel boxes).

Components:

- Left arrow (green), hazard triangle (red) and right arrow (green), each centred in a 16 x 16 cell at X = 129, 146 and 163.
- The symbols are the buttons and the lights in one, so there is no second set of lamps. Unlit is a mid colour, lit is a lighter colour.
- ind_state says what is on: bit 0 left, bit 1 right, bit 2 hazard. Hazard lights both arrows as well, like a real car. It stays 0 for the static scene (set it to 7 to check the lit look).
- Symbols are small 1 colour bitmaps drawn by draw_bitmap.

#### 7. Shared Helpers (`gfx.asm` and `font.asm`)

Status: Done.

- gfx.asm: put_pixel and fill_rect implemented using the register convention in section 3.4.
- font.asm: an 8x8 bitmap table and draw_string implemented for the characters the game needs (digits, capital letters, space, slash, and a few lowercase letters for "km/h").
- Uppercase I, T and Y use single-pixel stems for more consistent font weight.
- Both gfx.asm and font.asm were tested in DOSBox before committing.

---

## 5. Coding Conventions & Best Practices

All procedures must follow the standard calling and memory access conventions covered in the course lecture notes:

Register Preservation:

- Every subroutine must preserve any general purpose and index registers it modifies using push at entry and pop in reverse order before returning:

```text
draw_element:
    push ax
    push bx
    push cx
    push dx
    push di
    push es

    ; drawing logic here

    pop es
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret
```

Video Memory Access:

- Always initialize ES = 0xA000 for video writes.
- For horizontal line fills, use string instructions (cld and rep stosb / rep stosw) where appropriate for performance and concise code size.

Subroutine Arguments:

- Where helper procedures take arguments (e.g. fill_rect, draw_string), pass them in the registers listed in section 3.4. Any other helper that uses the stack ([bp+4], [bp+6], etc.) must clean up with ret n.

---

## 6. Commit Plan & Collaboration Rules

To satisfy course rubric requirements for equal contribution and meaningful commit history:

One Element per Commit:

- Each partner must implement, verify, and commit their assigned elements individually.
- Do not bundle multiple completed elements into one commit.

Suggested Commit Sequence (6 commits for Zaid, 8 for Ahsan):

Zaid:

1. add mode 13h setup and palette in main.asm
2. draw road and horizon
3. add lane lines and markings
4. add traffic cars
5. draw bonnet and dashboard
6. add time bar frame and fill

Ahsan:

1. add put_pixel and fill_rect helpers
2. add 8x8 font table and draw_string
3. draw distance and score text with time label
4. add speedometer box and kmh label
5. add fuel gauge bar and markers
6. draw steering wheel
7. add accelerator and brake pedals
8. add indicator buttons

Testing Before Committing:

- Always test the build in DOSBox using `build.bat run` before pushing each commit to ensure screen elements render correctly and do not overwrite each other's visual coordinates.