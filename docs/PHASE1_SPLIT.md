# Phase 1 Task Split: Screen Setup

This document specifies the architecture, screen layout, and division of work for Phase 1 of the Dr. Driving Lite (XOR Crash) project.

---

## 1. Overview and Screen Architecture

Phase 1 requires drawing the complete static cockpit scene in VGA Mode 13h (320x200, 256 colors) without animation. All 8 visual elements from Figure 1 of the course project specification must be visible at their designated positions.

### Video Memory and Coordinate Layout
- Mode: VGA 13h (320 columns x 200 rows, linear byte per pixel).
- Segment Base: 0xA000:0000 (loaded into ES).
- Pixel Offset Calculation:
  ```text
  offset = (Y * 320) + X = (Y << 8) + (Y << 6) + X
  ```
- Screen Regions:
  - Y: 0 .. 79: Sky backdrop (light blue/cyan) and upper HUD.
  - Y: 80: Horizon line dividing background sky from terrain.
  - Y: 80 .. 149: Road in perspective, road shoulders (green terrain), and traffic vehicles.
  - Y: 150 .. 199: Cockpit view (orange car bonnet, dashboard contour, steering wheel, speed box, fuel bar).

---

## 2. Work Division

The 8 required elements are split equally, 4 each. The split is by layer, not by element, so neither partner has to ask the other for coordinates while coding. Zaid owns everything that lives in the 3D world: the road, the cars sitting on it, the bonnet, and the time bar on the left edge. Ahsan owns the instruments and text drawn on top of the scene, plus the shared drawing helpers.

| # | Zaid: World Scene & Cockpit Frame | Ahsan: Instruments, Text & Helpers |
|---|-----------------------------------|------------------------------------|
| 1 | Road and Lane Lines (Element 3) | Distance & Score (Element 2) |
| 2 | Traffic Obstacle Cars (Element 4) | Speedometer Box (Element 6) |
| 3 | Bonnet & Dashboard (Element 5) | Fuel Gauge Bar (Element 7) |
| 4 | Time Bar (Element 1) | Steering Wheel (Element 8) |
| 5 | main.asm, mode 13h setup, palette | gfx.asm and font.asm (shared helpers) |

Difficulty is balanced on both sides. Each person gets one hard item (the road for Zaid, the wheel for Ahsan), two medium items and one easy item, plus a setup job of about the same size.

| Difficulty | Zaid | Ahsan |
|------------|------|-------|
| Hard | Road and lane lines | Steering wheel |
| Medium | Traffic cars, bonnet | Speed box, distance and score |
| Easy | Time bar | Fuel bar |
| Setup | main.asm, mode 13h, palette | gfx.asm, font.asm |

---

## 3. Shared Contract

Agree on this once and then each person works alone in their own files. Nothing below needs a second conversation.

### 3.1 Files and Owners

| File | Owner | Contents |
|------|-------|----------|
| src/main.asm | Zaid | Entry point, mode 13h init, palette, draw order, wait for key, back to text mode |
| src/scene.asm | Zaid | draw_road_lanes, draw_traffic, draw_bonnet, draw_time_bar |
| src/hud.asm | Ahsan | draw_dist_score, draw_speed_box, draw_fuel_bar, draw_steering_wheel |
| src/gfx.asm | Ahsan | put_pixel, fill_rect |
| src/font.asm | Ahsan | 8x8 font table, draw_string |

main.asm includes the other files. Nobody edits a file they do not own.

### 3.2 Draw Order

main.asm calls the routines in this order, so overlapping parts layer correctly:

1. draw_road_lanes (sky, grass, road, lane lines)
2. draw_traffic
3. draw_bonnet (bonnet and dashboard cowl)
4. draw_time_bar
5. draw_dist_score
6. draw_speed_box
7. draw_fuel_bar
8. draw_steering_wheel

Steps 1 to 4 are Zaid's, steps 5 to 8 are Ahsan's. The speed box, fuel bar and wheel sit on top of the dashboard, which is why they come after the bonnet.

### 3.3 Screen Zones

Each person only draws inside their own zones. These are approximate and come from Figure 1 scaled to 320x200.

| Element | Owner | Approx. position |
|---------|-------|------------------|
| Time bar (vertical) | Zaid | X 8 to 13, Y 20 to 138 |
| "Time" label | Ahsan | X 2, Y 10 (just above the time bar) |
| Distance and score text | Ahsan | X 105, Y 8 to 22 |
| Horizon | Zaid | Y 80 |
| Bonnet and dashboard | Zaid | Y 142 to 199 |
| Speed box | Ahsan | X 125 to 175, Y 168 to 196 |
| Fuel bar | Ahsan | X 182 to 232, Y 172 to 194 |
| Steering wheel | Ahsan | centre about X 275, Y 175 |

### 3.4 Helper Conventions (gfx.asm and font.asm)

Every helper preserves all registers it touches, sets ES to 0xA000 itself, and restores the old ES before returning.

| Routine | Inputs |
|---------|--------|
| put_pixel | AX = x, BX = y, SI = colour (low byte) |
| fill_rect | AX = x, BX = y, CX = width, DX = height, SI = colour (low byte) |
| draw_string | DS:SI = zero terminated string, AX = x, BX = y, DL = colour |

Zaid does not need draw_string in Phase 1.

### 3.5 If gfx.asm Is Not Pushed Yet

Ahsan pushes gfx.asm first, ideally on day one. Until then, Zaid keeps a small temporary fill_rect on his own machine for the time bar and codes against the convention above. He does not commit the temporary copy. Once gfx.asm is on the repo, he pulls and deletes his copy. Zaid writes his own line routine and polygon fill inside scene.asm, because only the road and bonnet use them. Ahsan writes his own ring and spoke routine inside hud.asm for the wheel.

---

## 4. Detailed Component Specifications

### Module 1: World Scene & Cockpit Frame (Assigned to: Zaid)

#### 1. Road and Lane Lines (draw_road_lanes)
- **Location:** Spans from horizon (Y = 80) down to bottom cockpit border (Y = 200).
- **Background & Shoulders:**
  - Sky fill: rows 0 to 79 in light blue (color 0x33 or 0x37).
  - Grass verges: left and right triangles flanking the road in green (color 0x02 or 0x2F).
- **Road Geometry:**
  - Symmetrical perspective trapezoid narrowing toward the horizon.
  - Top road width at horizon (Y = 80): X = 120 to 200 (width: 80 px).
  - Bottom road width (Y = 200): X = 20 to 300 (width: 280 px).
  - Surface color: asphalt gray (color 0x18 or 0x19).
- **Lane Dividers:**
  - Two perspective dividing lines splitting the road into 3 distinct lanes (Left, Center, Right).
  - Dashed white markings (color 0x0F): shorter dashes with tight spacing near horizon; longer dashes with wider spacing towards the bottom.

#### 2. Traffic Obstacle Cars (draw_traffic)
- **Location:** Positioned statically on the road lanes at fixed perspective depths. Since Zaid draws the road too, the lane positions are his own and there is nothing to agree with Ahsan.
  - Car 1 (Distant, Center Lane): approx X = 152, Y = 92, size ~16x10 px.
  - Car 2 (Mid range, Left Lane): approx X = 100, Y = 118, size ~26x16 px.
  - Car 3 (Optional / foreground, Right Lane): approx X = 210, Y = 135, size ~34x20 px.
- **Visual Styling:**
  - Multi layer rectangular boxes to create a 2.5D vehicle silhouette.
  - Colored main body (e.g., blue 0x01 / red 0x04).
  - Dark rear windshield / roof panel (color 0x08 or cyan 0x03).
  - Red rear tail lights (color 0x28) on both edges.
  - Dark shadow baseline underneath representing tires on the asphalt.

#### 3. Car Bonnet and Dashboard (draw_bonnet)
- **Location:** Centered at the bottom of the screen (Y = 150 to 200).
- **Bonnet Geometry:**
  - Distinctive Dr. Driving orange hood (color 0x2A / 0x2B in standard VGA palette).
  - Slanted side edges converging slightly upward to emphasize the first person view from inside the cabin.
  - Subtle central crease line running down the hood center (X = 160).
- **Dashboard Cowl:**
  - Dark gray / black trim (Y = 150 to 165) defining the windshield lower frame and cockpit contour.

#### 4. Time Bar (draw_time_bar)
- **Location:** Vertical bar on the left edge of the screen, matching Figure 1 (X = 8 to 13, Y = 20 to 138).
- **Components:**
  - Frame: 1 pixel border rectangle in dark color (color 0x00).
  - Bar Fill: solid red fill (color 0x0C) from the bottom up, filled to about 60% for the static scene.
- **Note:** The "Time" text label is drawn by Ahsan as part of draw_dist_score, so this routine does not need the font.

#### 5. Entry Point and Setup (main.asm)
- Switch to mode 13h with INT 10h (AX = 0013h), set ES = 0xA000, set up the palette.
- If any palette entry is reprogrammed (for example a custom orange), note the new index in the README so Ahsan's colors still match.
- Call the draw routines in the order from section 3.2, wait for a key, then return to text mode (AX = 0003h) and exit.

---

### Module 2: Instruments, Text & Helpers (Assigned to: Ahsan)

#### 1. Distance and Score Display (draw_dist_score)
- **Location:** Top center and right section (Y = 8 to 22).
- **Components:**
  - Distance readout: "DIST 420 / 1000 m" located around X = 105, Y = 8 in cyan (color 0x03).
  - Score readout: "SCORE 4793" located around X = 105, Y = 16 in yellow (color 0x0E).
  - "Time" label: small white text at X = 2, Y = 10, sitting just above Zaid's time bar.
  - Text rendering: character bitmap plotting using the font table in font.asm (standard 8x8 character cells).

#### 2. Speedometer Box (draw_speed_box)
- **Location:** Centered on the lower dashboard (X = 125 to 175, Y = 168 to 196).
- **Components:**
  - Housing: dark bordered rectangular panel (color 0x00 background with 0x18 gray border).
  - Speed Value: large digital readout "078" in bright white/yellow digits (color 0x0F / 0x0E).
  - Speed Unit: sub text "km/h" in smaller white/cyan lettering below the digits.

#### 3. Fuel Gauge Bar (draw_fuel_bar)
- **Location:** Placed next to the speed box on the dashboard (X = 182 to 232, Y = 172 to 194).
- **Components:**
  - Header: small "FUEL" text centered above the gauge.
  - Markers: "E" (Empty) on the left side, "F" (Full) on the right side.
  - Gauge Bar: framed horizontal bar filled to ~50% in green/amber (color 0x02 / 0x2C) representing half tank for the static scene.

#### 4. Steering Wheel (draw_steering_wheel)
- **Location:** Placed in the right side cockpit area (center approx X = 275, Y = 175).
- **Geometry:**
  - Outer wheel rim: circular or octagonal border ring (outer radius ~28 px, inner radius ~22 px) in dark gray/black (color 0x14 / 0x00).
  - Central horn hub: solid disk or rounded box (radius ~8 px).
  - Three spokes: left horizontal spoke, right horizontal spoke, and bottom vertical spoke linking the rim to the center hub.

#### 5. Shared Helpers (gfx.asm and font.asm)
- gfx.asm: put_pixel and fill_rect, using the register convention in section 3.4. These are pushed first so Zaid can use them.
- font.asm: an 8x8 bitmap table for the characters the game needs (digits, capital letters, space, slash, a few lowercase for "km/h") and draw_string.

---

## 5. Coding Conventions & Best Practices

All procedures must follow the standard calling and memory access conventions covered in the course lecture notes:

1. **Register Preservation:**
   - Every subroutine must preserve any general purpose and index registers it modifies using push at entry and pop in reverse order before returning:
     ```asm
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

2. **Video Memory Access:**
   - Always initialize ES = 0xA000 for video writes.
   - For horizontal line fills, use string instructions (cld and rep stosb / rep stosw) where appropriate for performance and concise code size.

3. **Subroutine Arguments:**
   - Where helper procedures take arguments (e.g. fill_rect, draw_string), pass them in the registers listed in section 3.4. Any other helper that uses the stack ([bp+4], [bp+6], etc.) must clean up with ret n.

---

## 6. Commit Plan & Collaboration Rules

To satisfy course rubric requirements for equal contribution and meaningful commit history:

1. **One Element per Commit:**
   - Each partner must implement, verify, and commit their assigned elements individually.
   - Do not bundle multiple completed elements into one commit.

2. **Suggested Commit Sequence (6 commits each):**
   - **Zaid:**
     - add mode 13h setup and palette in main.asm
     - draw road and horizon
     - add lane lines and markings
     - add traffic cars
     - draw bonnet and dashboard
     - add time bar frame and fill
   - **Ahsan:**
     - add put_pixel and fill_rect helpers
     - add 8x8 font table and draw_string
     - draw distance and score text with time label
     - add speedometer box and kmh label
     - add fuel gauge bar and markers
     - draw steering wheel

3. **Testing Before Committing:**
   - Always test the build in DOSBox using build.bat run before pushing each commit to ensure screen elements render correctly and do not overwrite each other's visual coordinates.