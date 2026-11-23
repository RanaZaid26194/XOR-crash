; scene.asm - world scene and cockpit frame routines (Zaid)

; ---
; dash settings
; the hood covers rows 152 to 175 and the dash starts at row 178, so only 176 and 177 are open
; ---
DASH_FIRST_ROW  equ 81          ; the dash x start values in draw_road_lanes are for this row
%ifndef DASH_LAST_ROW
DASH_LAST_ROW   equ 177
%endif
DASH_LEN        equ 2560        ; paint length out of one 4096 long period (62.5 percent)
SCROLL_GAIN     equ 12          ; period units per speed unit per frame, 120 km/h = 1440

; one depth sample: paint if (z + road slide) inside one period is under DASH_LEN
%macro dash_sample 1
    mov ax, [cs:si + %1]
    add ax, [cs:road_scroll_accum]
    and ax, 0x0FFF
    cmp ax, DASH_LEN
    adc cl, 0                   ; carry set means under DASH_LEN, so this slice is paint
%endmacro

; ---
; 0. custom palette colors, call this ONCE after setting mode 13h
; (changing the video mode resets the palette so it has to come after that)
; fills indices 0xE0 to 0xF5 (22 colors) with the curb blends and the haze gradient
; ---
init_palette:
    push ax
    push cx
    push dx
    push si

    mov dx, 0x03C8              ; dac write index port
    mov al, 0xE0                ; first index we are overwriting
    out dx, al
    inc dx                      ; 0x03C9 is the data port
    mov si, pal_data
    mov cx, 66                  ; 22 colors * 3 bytes (r, g, b)
pal_loop:
    mov al, [cs:si]
    out dx, al
    inc si
    loop pal_loop

    pop si
    pop dx
    pop cx
    pop ax
    ret

; ---
; 1. road surface, horizon haze, and white lane dividers
; ---
draw_road_lanes:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    ; es points to the back buffer
    mov es, [cs:back_seg]       ; the back buffer, present copies it to the screen
    cld

    call build_lane_shift       ; per row camera shift for this frame

    ; 1. sky: rows 0 to 67 in plain sky blue (color 0x4D)
    xor di, di
    mov ax, 0x4D4D
    mov cx, 10880               ; 68 * 320 / 2 words
    rep stosw

    ; 2. haze: rows 68 to 79, one palette color per row (0xEA to 0xF5)
    ; di carries on from where the sky fill stopped so no need to reset it
    mov al, 0xEA
haze_row_loop:
    mov ah, al
    mov cx, 160                 ; one row = 320 / 2 words
    rep stosw
    inc al
    cmp al, 0xF6
    jb haze_row_loop

    ; 3. grass: rows 80 to 199 in green (color 0x02)
    mov ax, 0x0202
    mov cx, 19200               ; 120 * 320 / 2 words
    rep stosw

    ; 4. road trapezoid with smooth curbs, seen from the lane the player is in
    ; unshifted: the left edge of the road is x = 120 - 5 * dy / 6, in sixths of a pixel that is
    ; (720 - 5 * dy) / 6, q0 = whole pixels, d0 = leftover sixths (0 to 5), the curb is a 1px
    ; white line covering [edge, edge + 1]
    ; a lane change moves the camera sideways, and that moves a row by an amount that grows with
    ; its distance under the vanishing row (t = y - 32), not by one flat number: far rows stay
    ; where they are, near rows move a lot. build_lane_shift tabulates that per row as
    ; sq whole pixels and sr eighteenths (third_tab turns sr into sd sixths), so every row is
    ;   left curb  = q0 + sq (+ sd / 6 + d0 / 6)
    ;   right curb = 319 - q0 + sq (+ (sd - d0) / 6)       (the mirror image, moved the same way)
    ; the road can now run off both sides of the screen, so the asphalt span and each curb pixel
    ; are clipped, otherwise a rep stosb would wrap into the neighbouring rows
    mov bx, 25600               ; bx = y * 320, starts at row 80
    mov si, 120                 ; si = q0 at the horizon
    xor dx, dx                  ; dx = d0
    mov di, lane_tab            ; di walks the shift table, 4 bytes per row

road_row_loop:
    ; left curb: qL and dL
    mov bp, [cs:di + 2]         ; sr, 0 to 17
    mov al, [cs:bp + third_tab]
    xor ah, ah
    mov cx, ax                  ; cx = sd, 0 to 5
    mov ax, si
    add ax, [cs:di]             ; qL = q0 + sq
    mov bp, dx
    add bp, cx                  ; dL = d0 + sd
    cmp bp, 6
    jb road_l_ok
    sub bp, 6
    inc ax
road_l_ok:
    mov [cs:rd_ql], ax
    mov [cs:rd_dl], bp

    ; right curb: P is the pixel that holds the white over asphalt, f the sixths in it
    mov ax, 319
    sub ax, si
    add ax, [cs:di]             ; 319 - q0 + sq
    sub cx, dx                  ; f = sd - d0, -5 to 5
    jge road_r_ok
    add cx, 6
    dec ax
road_r_ok:
    mov [cs:rd_pr], ax
    mov [cs:rd_fr], cx

    ; asphalt from qL + 1 to P, clipped to the screen
    mov ax, [cs:rd_ql]
    inc ax
    jge road_xs_ok
    xor ax, ax
road_xs_ok:
    mov cx, [cs:rd_pr]
    cmp cx, 319
    jle road_xe_ok
    mov cx, 319
road_xe_ok:
    sub cx, ax
    jl road_no_fill             ; nothing of the road on this row is on screen
    inc cx
    push di
    mov di, bx
    add di, ax
    mov al, 0x19
    rep stosb
    pop di
road_no_fill:

    ; outer left: white fading into grass
    mov bp, 6
    sub bp, [cs:rd_dl]
    mov cl, [cs:bp + wg_tab]
    mov ax, [cs:rd_ql]
    call road_put
    ; inner left: white fading into asphalt
    mov bp, [cs:rd_dl]
    mov cl, [cs:bp + wk_tab]
    mov ax, [cs:rd_ql]
    inc ax
    call road_put
    ; inner right
    mov bp, 6
    sub bp, [cs:rd_fr]
    mov cl, [cs:bp + wk_tab]
    mov ax, [cs:rd_pr]
    call road_put
    ; outer right
    mov bp, [cs:rd_fr]
    mov cl, [cs:bp + wg_tab]
    mov ax, [cs:rd_pr]
    inc ax
    call road_put

    add bx, 320
    add di, 4
    sub dx, 5                   ; edge moves 5/6 pixel outward every row
    jge road_no_step
    add dx, 6
    dec si                      ; crossed a pixel edge
road_no_step:
    cmp bx, 64000
    jae road_rows_done
    jmp road_row_loop
road_rows_done:

    ; 5. dashed white lane dividers, anti aliased in x and in y
    ; x side: a 2px wide line, the core pixel is pure white
    ; road center is x = 160 (in pixel edges), the left line center is 160 - e with
    ; e = (240 + 5 * dy) / 18, so the line covers [u, u + 2] with u = 159 - e
    ;   u = (2622 - 5 * dy) / 18, p0 = floor(u), r0 = remainder (0 to 17)
    ; a line starting at pixel x with remainder r paints x: (18 - r) / 18, x + 1: white, x + 2: r / 18
    ; the camera shift of the row is sq whole pixels and sr eighteenths (same table as the curbs)
    ;   left line  starts at p0 + sq, remainder r0 + sr
    ;   right line starts at 318 - p0 + sq, remainder sr - r0 (mirrored first, then moved)
    ; when the remainder runs out of 0 to 17 the start pixel steps by one, see below
    ; the dividers stay between x = 25 and 296 on the rows we draw, so they need no clipping
    ;
    ; y side: every row asks "am i inside a dash"
    ; the lane lines meet at row 32 (e hits 0 there) so that is the real vanishing row and
    ; depth of a row is z = K / (y - 32). init_road_depth fills road_z_tab with 4 depths per
    ; row (quarter row slices), road_scroll_accum slides all of them along the road and
    ; anything under DASH_LEN inside one 4096 period is paint
    ; the number of slices that are paint (0 to 4) scales the x coverage, so a dash end fades
    ; in and out a quarter row at a time instead of popping a whole row
    ; only rows DASH_FIRST_ROW to DASH_LAST_ROW get dashes, under that the hood covers them
    mov si, road_z_tab
    mov word [cs:dv_base], DASH_FIRST_ROW * 320
    mov word [cs:dv_p0], 145                ; p0 at row 81
    mov word [cs:dv_tab], lane_tab + (DASH_FIRST_ROW - 80) * 4
    mov dx, 7                   ; r0 at row 81 (2617 - 145 * 18)

lane_row_loop:
    ; count how many of the 4 slices of this row land on paint
    xor cx, cx
    dash_sample 0
    dash_sample 2
    dash_sample 4
    dash_sample 6
    or cl, cl
    jz lane_next_row            ; pure gap row, nothing to draw

    ; left line
    mov bx, [cs:dv_tab]
    mov ax, [cs:dv_p0]
    add ax, [cs:bx]
    mov bp, [cs:bx + 2]
    add bp, dx                  ; r0 + sr, 0 to 34
    cmp bp, 18
    jb dash_l_ok
    sub bp, 18
    inc ax
dash_l_ok:
    mov di, [cs:dv_base]
    add di, ax
    call dash_line

    ; right line
    mov bx, [cs:dv_tab]
    mov ax, 318
    sub ax, [cs:dv_p0]
    add ax, [cs:bx]
    mov bp, [cs:bx + 2]
    sub bp, dx                  ; sr - r0, -17 to 17
    jge dash_r_ok
    add bp, 18
    dec ax
dash_r_ok:
    mov di, [cs:dv_base]
    add di, ax
    call dash_line

lane_next_row:
    add word [cs:dv_base], 320
    add word [cs:dv_tab], 4
    sub dx, 5                   ; line drifts 5/18 pixel outward every row
    jge lane_no_step
    add dx, 18
    dec word [cs:dv_p0]         ; crossed a pixel edge, the line moves one left
lane_no_step:
    add si, 8                   ; next row of 4 depth words
    cmp si, road_z_end
    jae lane_rows_done
    jmp lane_row_loop
lane_rows_done:

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; fill road_z_tab, call this ONCE at startup (needs a real div so it is not in the frame loop)
; slice k of row y sits at y + (2k + 1) / 8, so z = K / (y + (2k + 1) / 8 - 32)
; = 8 * K / (8 * (y - 32) + 2k + 1). 8 * K = 16000000 = 0x00F42400 and the biggest result
; is 16000000 / 393 = 40712 so the quotient always fits in 16 bits
; the divisor goes up by exactly 2 for every slice, also across row borders
; ---
init_road_depth:
    push ax
    push bx
    push cx
    push dx
    push di

    mov di, road_z_tab
    mov bx, (DASH_FIRST_ROW - 32) * 8 + 1
    mov cx, (DASH_LAST_ROW - DASH_FIRST_ROW + 1) * 4
ird_loop:
    mov dx, 0x00F4
    mov ax, 0x2400
    div bx
    mov [cs:di], ax
    add di, 2
    add bx, 2
    loop ird_loop

    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; slide the road by player_speed, once per frame
; road_scroll_accum is the position inside one 4096 long dash period
; road_scroll_phase (0 to 15) is kept as accum / 256 so the shared state stays valid
; ---
update_road_scroll:
    push ax
    push bx
    push dx

    mov ax, [cs:player_speed]
    mov bx, SCROLL_GAIN
    mul bx                      ; speed is at most 120 so dx stays 0
    add ax, [cs:road_scroll_accum]
    and ax, 0x0FFF              ; wrap at one dash period
    mov [cs:road_scroll_accum], ax

    mov al, ah                  ; accum / 256 without a multi bit shift
    xor ah, ah
    mov [cs:road_scroll_phase], ax

    pop dx
    pop bx
    pop ax
    ret

; paint coverage of the middle pixel for n of 4 slices (n = 0 to 4), indexes into cover_tab
; at 18 * n / 4 = 0, 4, 9, 13, 18
mid_tab:
    db 0x19, 0x1B, 0x1D, 0x1E, 0x0F

; 4 depth words per row for rows DASH_FIRST_ROW to DASH_LAST_ROW, filled by init_road_depth
road_z_tab:
    times (DASH_LAST_ROW - DASH_FIRST_ROW + 1) * 4 dw 0
road_z_end:

; palette index for a divider pixel that is k / 18 covered by white (k = 0 to 18)
; road gray is 0x19, white is 0x0F, the ones between come from the default gray ramp
; k = 0 holds plain asphalt so drawing it is harmless
cover_tab:
    db 0x19, 0x19, 0x1A, 0x1A, 0x1B, 0x1B, 0x1B, 0x1C, 0x1C, 0x1D
    db 0x1D, 0x1D, 0x1D, 0x1E, 0x1E, 0x1E, 0x1F, 0x1F, 0x0F

; curb colors, index j = j / 6 white
; wg_tab is white over grass, wk_tab is white over asphalt
; 0xE0 to 0xE4 are the green blends, 0xE5 to 0xE9 the gray blends (see pal_data)
wg_tab:
    db 0x02, 0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0x0F
wk_tab:
    db 0x19, 0xE5, 0xE6, 0xE7, 0xE8, 0xE9, 0x0F

; vga dac values are 6 bit (0 to 63), grass is (0, 42, 0), asphalt is (32, 32, 32)
; sky is (31, 55, 63) and the haze fades from that into a pale (52, 60, 63) at the horizon
pal_data:
    db 11, 46, 11               ; 0xE0 grass + 1/6 white
    db 21, 49, 21               ; 0xE1 2/6
    db 32, 53, 32               ; 0xE2 3/6
    db 42, 56, 42               ; 0xE3 4/6
    db 53, 60, 53               ; 0xE4 5/6
    db 37, 37, 37               ; 0xE5 asphalt + 1/6 white
    db 42, 42, 42               ; 0xE6 2/6
    db 48, 48, 48               ; 0xE7 3/6
    db 53, 53, 53               ; 0xE8 4/6
    db 58, 58, 58               ; 0xE9 5/6
    db 32, 55, 63               ; 0xEA row 68
    db 32, 55, 63               ; 0xEB row 69
    db 34, 56, 63               ; 0xEC row 70
    db 35, 56, 63               ; 0xED row 71
    db 37, 56, 63               ; 0xEE row 72
    db 38, 57, 63               ; 0xEF row 73
    db 40, 57, 63               ; 0xF0 row 74
    db 42, 58, 63               ; 0xF1 row 75
    db 45, 58, 63               ; 0xF2 row 76
    db 47, 59, 63               ; 0xF3 row 77
    db 49, 59, 63               ; 0xF4 row 78
    db 52, 60, 63               ; 0xF5 row 79

; ---
; 2. dynamic traffic obstacle cars
; ---
; car depth z lives in the same units as the road scroll (one dash period is 4096 of them),
; so a car sits on the road exactly like a dash does and the two never slide against each other
;   t = 2000000 / z is the distance of the car's bottom edge under the vanishing row 32
;   bottom row   = 32 + t
;   lane offset  = 5 * t / 9      (same slope as the lane centers of the road)
;   car width    = 11 * t / 36    (55 percent of a lane), height = 5 / 8 of the width
; the road scrolls by speed * 12 per frame, traffic only by speed * 9, so the cars drive on
; at a quarter of our speed and we reel them in. at speed 0 they stand still
TRAFFIC_GAIN    equ 9
TRAFFIC_Z_FAR   equ 40000       ; t = 50, a new car shows up at row 82 right where the road starts
TRAFFIC_Z_NEAR  equ 13900       ; t = 143, bottom at row 175, the hood has eaten the car by then
TRAFFIC_Z_SPAN  equ TRAFFIC_Z_FAR - TRAFFIC_Z_NEAR

; ax = ax * n
%macro mulc 1
    mov bx, %1
    mul bx
%endmacro

; ax = ax / n (the remainder is thrown away)
%macro divc 1
    xor dx, dx
    mov bx, %1
    div bx
%endmacro

; each obstacle car has:
;   z:       distance in road units, TRAFFIC_Z_FAR (far) down to TRAFFIC_Z_NEAR (under the hood)
;   lane:    0 = left, 1 = center, 2 = right
;   color:   body color and its matching highlight, shade and taillight colors
;   pat_idx: position in the repeating lane sequence
; a z above TRAFFIC_Z_FAR means the car is still waiting behind the horizon
traffic_car_z       dw 36000, 26500, 18000
traffic_car_lane    db 1, 0, 2
traffic_car_color   db 0x20, 0x28, 0x2C         ; blue, red, yellow
traffic_car_hi      db 0x09, 0x40, 0x44         ; roof and trunk edge catching the sky
traffic_car_sh      db 0x01, 0x04, 0x2B         ; bumper and the side that faces away from the light
traffic_car_tl      db 0x28, 0x0C, 0x28         ; taillight lens (the red car needs a lighter one)
traffic_car_tc      db 0x0C, 0x0F, 0x0C         ; hot core of the taillight
traffic_car_pat     db 0, 3, 6
traffic_draw_order  db 0, 1, 2

; ---------- roadside scenery (highway only) ----------
scenery_z           dw 52000          ; how far away the one active object is
scenery_side        db 0              ; 0 = left grass, 1 = right grass
scenery_type        db 0              ; 0 = tree, 1 = bush

; repeating lane sequence for traffic cars upon respawn
traffic_pattern:
    db 1, 0, 2, 0, 2, 1, 2, 1, 0
TRAFFIC_PAT_LEN     equ 9

; extra distance a car waits behind the horizon after a respawn, so the gaps keep changing
traffic_gap:
    dw 0, 2600, 900, 4200, 0, 1800, 3400, 600, 2200

; working values for the car that is being drawn
tc_car      db 0
tc_t        dw 0
tc_y        dw 0                ; bottom edge (first row under the car)
tc_w        dw 0
tc_h        dw 0
tc_xm       dw 0                ; middle of the car
tc_xl       dw 0                ; left edge
tc_yt       dw 0                ; top edge
tc_hc       dw 0                ; cabin height
tc_y0       dw 0                ; first row of the lower body
tc_bh       dw 0                ; lower body height (without the part the tires hang under)
tc_th       dw 0                ; tire height
tc_tw       dw 0                ; tire width
tc_bump     dw 0                ; bumper height
tc_cw       dw 0                ; cabin width
tc_cx       dw 0                ; cabin left edge
tc_tlw      dw 0                ; taillight size
tc_tlh      dw 0
tc_pw       dw 0                ; plate size
tc_ph       dw 0
tc_gx       dw 0                ; rear window
tc_gy       dw 0
tc_gw       dw 0
tc_gh       dw 0
tc_col      dw 0
tc_hi       dw 0
tc_sh       dw 0
tc_tl       dw 0
tc_tc       dw 0

; ---
; one pixel of the road, clipped: ax = x (can be negative), cl = color, bx = row start
; the unsigned compare also catches x < 0
; ---
road_put:
    cmp ax, 320
    jae road_put_done
    push bx
    add bx, ax
    mov [es:bx], cl
    pop bx
road_put_done:
    ret

; ---
; three pixels of a divider line: di = lowest pixel, bp = remainder r (0 to 17), cl = slices
; that are paint (1 to 4). pixels get (18 - r) / 18, full and r / 18 of the white, scaled by cl / 4
; keeps si, dx and cx, clobbers ax, bx, bp
; ---
dash_line:
    mov ax, 18
    sub ax, bp
    mul cl
    shr ax, 1
    shr ax, 1
    mov bx, ax
    mov al, [cs:bx + cover_tab]
    mov [es:di], al

    xor bh, bh
    mov bl, cl
    mov al, [cs:bx + mid_tab]   ; full white only when all 4 slices are paint
    mov [es:di + 1], al

    mov ax, bp
    mul cl
    shr ax, 1
    shr ax, 1
    mov bx, ax
    mov al, [cs:bx + cover_tab]
    mov [es:di + 2], al
    ret

; ---
; player lane and camera
; the view is a spring pulled towards the lane the player is in, so a lane change eases out
; and doesn't stop dead. damped enough to never overshoot, settles in about 15 frames
;   lane 0 (left):   target = +640   (view shifts right, units are 1/16 px at row 104, t = 72)
;   lane 1 (center): target = 0
;   lane 2 (right):  target = -640
; 40 px at row 104 is exactly one lane width there, so a car in the player's own lane stays
; on x = 160 on every row (a row shifts by off * t / 72, same slope as the lane centers)
; on top of that the view yaws a bit while it moves, like the nose of the car swinging into the
; lane change. that is a flat shift of the whole road, 3 / 4 of the glide speed, 4 px at most
; ---
LANE_TARGET     equ 640

cam_pos         dw 0            ; 1/16 px at the reference row
cam_vel         dw 0            ; change per frame
cam_off4        dw 0            ; cam_pos in 1/4 px, what the drawing uses
cam_yaw18       dw 0            ; flat yaw in 1/18 px

update_player_lane:
    push ax
    push bx
    push cx
    push dx

    mov al, [cs:player_lane]
    mov bx, LANE_TARGET
    cmp al, 0
    je upl_have_target
    xor bx, bx
    cmp al, 2
    jne upl_have_target
    mov bx, -LANE_TARGET
upl_have_target:
    mov cx, bx                  ; cx = target

    ; pull towards the target: v = (v + e * 3 / 16) / 2 where e = target - pos
    mov ax, cx
    sub ax, [cs:cam_pos]
    mov dx, ax
    sar dx, 1
    sar dx, 1
    sar dx, 1                   ; e / 8
    sar ax, 1
    sar ax, 1
    sar ax, 1
    sar ax, 1                   ; e / 16
    add ax, dx
    add ax, [cs:cam_vel]
    mov dx, ax
    sar dx, 1
    sub ax, dx                  ; damping
    mov [cs:cam_vel], ax
    add ax, [cs:cam_pos]
    mov [cs:cam_pos], ax

    ; close enough and slow enough, just land on the target so it can't crawl forever
    sub ax, cx
    cmp ax, -8
    jl upl_moving
    cmp ax, 8
    jg upl_moving
    mov ax, [cs:cam_vel]
    cmp ax, -8
    jl upl_moving
    cmp ax, 8
    jg upl_moving
    mov [cs:cam_pos], cx
    mov word [cs:cam_vel], 0
upl_moving:

    ; numbers for everybody else
    mov ax, [cs:cam_pos]
    mov bx, ax
    sar ax, 1
    sar ax, 1
    sar ax, 1
    sar ax, 1
    mov [cs:player_x_offset], ax    ; plain pixels at the reference row, for the other modules
    mov ax, bx
    sar ax, 1
    sar ax, 1
    mov [cs:cam_off4], ax

    mov ax, [cs:cam_vel]
    mov bx, ax
    add ax, ax
    add ax, bx
    sar ax, 1
    sar ax, 1
    mov [cs:cam_yaw18], ax          ; 3 / 4 of the speed, in 1/18 px

    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; per row shift of the view for rows 80 to 199, only rebuilt when the camera actually moved
; the shift of the row with t = y - 32 is off4 * t / 288 px, so in eighteenths
;   S = off4 * t / 16 + yaw18, split into sq = floor(S / 18) whole pixels and sr = S - 18 * sq
; one entry per row: sq, sr (two words). row 80 has t = 48
; ---
lane_key_off    dw 0x7FFF       ; what the table was built for, an impossible value so the
lane_key_yaw    dw 0x7FFF       ; first frame always builds
lane_tab:
    times 240 dw 0

; sixths of a pixel in an eighteenth count: floor(sr / 3)
third_tab:
    db 0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 5, 5, 5

; scratch values for the road drawing
rd_ql   dw 0
rd_dl   dw 0
rd_pr   dw 0
rd_fr   dw 0
dv_base dw 0
dv_p0   dw 0
dv_tab  dw 0

build_lane_shift:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov ax, [cs:cam_off4]
    cmp ax, [cs:lane_key_off]
    jne bls_build
    mov ax, [cs:cam_yaw18]
    cmp ax, [cs:lane_key_yaw]
    je bls_done
bls_build:
    mov ax, [cs:cam_off4]
    mov [cs:lane_key_off], ax
    mov bx, [cs:cam_yaw18]
    mov [cs:lane_key_yaw], bx

    mov bx, 48
    imul bx                     ; off4 * 48, at most 160 * 48 so it fits in ax
    mov di, ax                  ; di = off4 * t, adds off4 every row
    mov si, lane_tab
    mov cx, 120
bls_loop:
    mov ax, di
    sar ax, 1
    sar ax, 1
    sar ax, 1
    sar ax, 1                   ; / 16
    add ax, [cs:cam_yaw18]
    cwd
    mov bx, 18
    idiv bx                     ; ax = quotient, dx = remainder, both can be negative
    or dx, dx
    jns bls_pos
    add dx, 18                  ; floor division
    dec ax
bls_pos:
    mov [cs:si], ax
    mov [cs:si + 2], dx
    add si, 4
    add di, [cs:cam_off4]
    loop bls_loop

bls_done:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; move every car towards us, speed * TRAFFIC_GAIN road units per frame
; a car that went under the hood comes back behind the horizon with the next lane of the
; pattern. the overshoot is kept, so the spacing between the cars does not jitter
; ---
update_traffic:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov ax, [cs:player_speed]
    mov bx, TRAFFIC_GAIN
    mul bx                      ; speed is at most 120 so dx stays 0
    mov di, ax                  ; di = step of this frame

    xor bx, bx                  ; car index
update_traffic_loop:
    mov si, bx
    add si, si                  ; word offset into traffic_car_z
    mov ax, [cs:traffic_car_z + si]
    sub ax, di
    cmp ax, TRAFFIC_Z_NEAR
    jae traffic_z_fine

    ; respawn: next entry of the lane pattern
    mov cl, [cs:traffic_car_pat + bx]
    inc cl
    cmp cl, TRAFFIC_PAT_LEN
    jb traffic_pat_fine
    xor cl, cl
traffic_pat_fine:
    mov [cs:traffic_car_pat + bx], cl
    xor ch, ch
    push bx
    mov bx, cx
    mov dl, [cs:traffic_pattern + bx]
    add bx, bx
    mov cx, [cs:traffic_gap + bx]
    pop bx
    mov [cs:traffic_car_lane + bx], dl
    add ax, TRAFFIC_Z_SPAN
    add ax, cx

traffic_z_fine:
    mov [cs:traffic_car_z + si], ax
    inc bx
    cmp bx, 3
    jb update_traffic_loop

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; collision settings & state (Part 4)
; ---
COLLISION_Z_MAX     equ 16667       ; car enters bonnet impact zone (row 152)
COLLISION_Z_MIN     equ 13900       ; car leaves under bonnet (row 175)
COLLISION_PENALTY   equ 50          ; score deducted per crash
COLLISION_COOLDOWN  equ 30          ; frames of crash recovery (~0.5 sec)
COLLISION_REACH     equ 352         ; side by side distance that counts as a hit, in camera units
                                    ; (640 = one lane, 352 = 55 percent, both cars are 55 percent wide)
CRASH_RESPAWN_Z     equ TRAFFIC_Z_FAR + 3000    ; hit car waits this far behind the horizon

CRASH_CAR_STAY      equ 8           ; frames the hit car stays in our face before it is cleared away

collision_timer     db 0            ; cooldown frame counter
crash_car           db 0            ; index of the car we hit, it is cleared CRASH_CAR_STAY frames later
bonnet_dx           dw 0            ; hood shudder, set in check_collision and used by draw_bonnet
bonnet_dy           dw 0

; where each lane sits sideways in camera units, so it can be compared with cam_pos
; (cam_pos is +640 when the player is in the left lane, so car x - player x = lane_x + cam_pos)
lane_x_tab:
    dw -640, 0, 640

; ---
; check_collision, once per frame after update_player_lane
; a car hits when it reaches the hood (z between MIN and MAX) and is side by side with us
; sideways uses the real camera position, not player_lane, so a lane change that is still
; gliding can dodge a car, and a car can clip us while we are half way over
; on a hit:
;   player_speed = 0, score - 50 (never under 0), collision_flag and the cooldown start
;   the hit car stays in front of the hood for CRASH_CAR_STAY frames so the hit is actually seen,
;   then it goes back behind the horizon in a lane that is not ours
; while the cooldown runs the speed is held at 0 (so holding Up can't drive off mid crash),
; the world shakes (yaw added to cam_yaw18, which update_player_lane has just set this frame),
; the hood shudders and draw_crash_flash draws the red frame
; ---
check_collision:
    push ax
    push bx
    push cx
    push dx
    push si

    mov word [cs:bonnet_dx], 0          ; no shudder unless the crash code below asks for it
    mov word [cs:bonnet_dy], 0

    cmp byte [cs:game_state], 0         ; victory or game over, nothing left to crash into
    je cc_state_ok
    jmp cc_done
cc_state_ok:

    ; 1. crash recovery running?
    mov al, [cs:collision_timer]
    or al, al
    jz cc_check_cars
    dec al
    mov [cs:collision_timer], al
    mov word [cs:player_speed], 0       ; held until the cooldown is over
    jz cc_cleared                       ; that was the last frame (flags still from the dec)
    cmp al, COLLISION_COOLDOWN - CRASH_CAR_STAY
    jne cc_skip_tow
    mov bl, [cs:crash_car]              ; time to tow the car away, the red frame is still thick
    xor bh, bh
    call crash_respawn
cc_skip_tow:
    jmp cc_shake
cc_cleared:
    mov byte [cs:collision_flag], 0     ; driving is allowed again
    jmp cc_done

cc_check_cars:
    ; 2. look at the 3 traffic cars
    xor bx, bx                          ; car index (0, 1, 2)
cc_car_loop:
    mov si, bx
    add si, si                          ; word offset for z
    mov ax, [cs:traffic_car_z + si]
    cmp ax, COLLISION_Z_MAX
    ja cc_next_car                      ; still ahead of the hood
    cmp ax, COLLISION_Z_MIN
    jb cc_next_car                      ; already under it

    ; side by side? lane x of the car plus cam_pos is how far the car is from us sideways
    mov al, [cs:traffic_car_lane + bx]
    xor ah, ah
    add ax, ax
    mov si, ax
    mov ax, [cs:lane_x_tab + si]
    add ax, [cs:cam_pos]
    or ax, ax
    jns cc_dist_ok
    neg ax
cc_dist_ok:
    cmp ax, COLLISION_REACH
    jb cc_hit
cc_next_car:
    inc bx
    cmp bx, 3
    jb cc_car_loop
    jmp cc_done

cc_hit:
    mov byte [cs:collision_flag], 1
    mov byte [cs:collision_timer], COLLISION_COOLDOWN
    mov word [cs:player_speed], 0

    ; score penalty, clamped at 0
    mov ax, [cs:player_score]
    cmp ax, COLLISION_PENALTY
    jbe cc_score_zero
    sub ax, COLLISION_PENALTY
    jmp cc_set_score
cc_score_zero:
    xor ax, ax
cc_set_score:
    mov [cs:player_score], ax

    mov [cs:crash_car], bl              ; it stays visible for a few frames, cleared later by the cooldown code

cc_shake:
    mov byte [cs:collision_flag], 1
    mov al, [cs:collision_timer]
    call crash_shake

cc_done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; the hit car leaves, bx = car index
; it goes behind the horizon (not drawn, and it only walks into view once we drive again) and
; into a lane that is not the player's, so we never get a new car in our face right after a crash
; new lane = player lane + 1 or 2, mod 3, which one depends on the car so they don't all pile up
; keeps bx, clobbers ax, cx, si
; ---
crash_respawn:
    mov al, [cs:player_lane]
    inc al
    mov cl, bl
    and cl, 1
    add al, cl                          ; player lane + 1 or + 2
    cmp al, 3
    jb cr_lane_ok
    sub al, 3
cr_lane_ok:
    mov [cs:traffic_car_lane + bx], al

    mov si, bx
    add si, si
    mov ax, bx
    mov cx, 1500
    mul cx                              ; stagger the cars by 1500 per index
    add ax, CRASH_RESPAWN_Z
    mov [cs:traffic_car_z + si], ax
    ret

; ---
; al = collision_timer (1 to 30), shakes the world and the hood, strongest right after the hit
; world: flat yaw of timer * 3 eighteenths of a pixel (5 px at the start), sign flips every frame
; hood: timer / 8 pixels sideways (3 at the start) and half of that up and down
; ---
crash_shake:
    xor ah, ah
    mov bx, ax                          ; bx = timer

    mov ax, bx
    add ax, bx
    add ax, bx                          ; timer * 3
    test bl, 1
    jz cs_yaw_pos
    neg ax
cs_yaw_pos:
    add [cs:cam_yaw18], ax

    mov ax, bx
    mov cl, 3
    shr ax, cl                          ; timer / 8
    mov dx, ax
    test bl, 1
    jz cs_dx_pos
    neg ax
cs_dx_pos:
    mov [cs:bonnet_dx], ax

    mov ax, dx
    shr ax, 1                           ; half of it for up and down
    test bl, 2
    jz cs_dy_pos
    neg ax
cs_dy_pos:
    mov [cs:bonnet_dy], ax
    ret

; ---
; crash visual effect, called at the top of draw_bonnet (es = back_seg, cld set)
; fully stateless, driven by collision_timer t (30 on hit down to 1), e = 30 - t
;   t 30     white checkerboard dither over rows 0 to 151, impact star at hood nose, spark flash
;   t 29     red checkerboard dither (opposite phase)
;   t 28..1  stippled red vignette along top, left, and right borders (no bottom bar!),
;            fading smoothly from 16px to 2px with 3 Bayer density levels (75%, 50%, 25%)
;   t 30..14 windshield star & cracks growing upward from hood nose (160, 146) into the glass
;   t 13..3  cracks turn into dashes and fade out
;   t 30..5  12 sparks fly out of the bumper (ballistic), white -> yellow -> orange 0xF9
; everything stays in rows 0 to 177 (world + bonnet), the HUD instruments paint over the rest
; keeps all registers, es and the direction flag (cld) as draw_bonnet needs them
; ---
DCF_VIEW_H      equ 178         ; viewport rows, covers world (0..151) and hood (152..177)
DCF_IX          equ 155         ; bonnet impact point (shifted +2px right to 155, row 168)
DCF_IY          equ 168
DCF_BX          equ 160         ; bumper spark origin
DCF_BY          equ 158
DCF_NCRACKS     equ 16
DCF_NSPARKS     equ 12
DCF_SPARK_END_E equ 26          ; sparks are burnt out from this elapsed frame on

DCF_LVL3_TIMER  equ 20          ; vignette: timer at or above this starts with three rings
DCF_LVL2_TIMER  equ 10          ; two rings

dcf_tw          dw 0            ; vignette thickness in words
dcf_w           dw 0            ; thickness of one ring in words
dcf_b           dw 0            ; outer edge in words (bp is inner edge)
dcf_A           dw 0            ; inner edge in pixels
dcf_B           dw 0            ; outer edge in pixels
dcf_row         dw 0            ; row start offset
dcf_cnt         dw 0            ; words per run
dcf_lvl         db 0            ; density level of ring (3 = densest)
dcf_mask        dw 0, 0         ; world pixel retention mask [even row, odd row]
dcf_red         dw 0, 0         ; red pixels to insert [even row, odd row]

draw_crash_flash:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    cmp byte [cs:game_state], 0
    jne dcf_done                 ; round ended (victory/game over), don't freeze flash
    mov al, [cs:collision_timer]
    or al, al
    jz dcf_done                 ; no crash running
    cmp al, COLLISION_COOLDOWN
    ja dcf_done                 ; never above the cooldown, just in case
    mov es, [cs:back_seg]
    cld

    cmp al, COLLISION_COOLDOWN
    jne dcf_not_white
    mov al, 0x0F                ; frame 30, white dither
    xor dl, dl
    call dcf_dither
    jmp short dcf_layers
dcf_not_white:
    cmp al, COLLISION_COOLDOWN - 1
    jne dcf_layers
    mov al, 0x28                ; frame 29, red dither on the other pixels
    mov dl, 1
    call dcf_dither

dcf_layers:
    call dcf_vignette
    call dcf_cracks
    call dcf_sparks

dcf_done:
    cld
    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; checkerboard over rows 0 to 151, every second pixel
; al = colour, dl = 0 or 1 (which pixels of row 0), es = back_seg, cld
; clobbers bx, cx, dx, di
; ---
dcf_dither:
    mov bl, dl
    xor bh, bh
    mov di, bx                  ; di = start pixel of row 0
    mov dx, DCF_VIEW_H
dcf_dither_row:
    push di
    mov cx, 160
dcf_dither_px:
    stosb                       ; paint, then skip one
    inc di
    loop dcf_dither_px
    pop di
    add di, 320                 ; next row down, flip phase
    xor di, 1
    dec dx
    jnz dcf_dither_row
    ret

; ---
; stippled red vignette (Claude's 3-ring 2x2 Bayer dithered vignette)
; paints ONLY top, left, and right borders down to row 151 (NO bottom bar across road!)
; thickness shrinks from 16px down to 2px; density steps down at timer 20 and 10
; ---
dcf_vignette:
    mov al, [cs:collision_timer]
    cmp al, COLLISION_COOLDOWN - 2
    ja dcf_vg_ret               ; the two initial dither flash frames have no vignette yet
    xor ah, ah
    mov bx, ax                  ; bx = timer

    mov byte [cs:dcf_lvl], 3
    cmp bl, DCF_LVL3_TIMER
    jae dcf_lvl_ok
    dec byte [cs:dcf_lvl]
    cmp bl, DCF_LVL2_TIMER
    jae dcf_lvl_ok
    dec byte [cs:dcf_lvl]
dcf_lvl_ok:
    ; thickness in words = (timer + 3) / 4, one ring is a third of it (rounded up)
    mov ax, bx
    add ax, 3
    mov cl, 4
    div cl
    xor ah, ah
    mov [cs:dcf_tw], ax
    add ax, 2
    mov cl, 3
    div cl
    xor ah, ah
    mov [cs:dcf_w], ax

    xor bp, bp                  ; bp = inner edge of the ring in words

dcf_ring_loop:
    cmp byte [cs:dcf_lvl], 0
    je dcf_vg_ret
    cmp bp, [cs:dcf_tw]
    jae dcf_vg_ret
    mov ax, bp
    add ax, [cs:dcf_w]
    cmp ax, [cs:dcf_tw]
    jbe dcf_b_ok
    mov ax, [cs:dcf_tw]         ; last ring takes whatever is left
dcf_b_ok:
    mov [cs:dcf_b], ax
    call dcf_set_masks
    call dcf_draw_ring
    mov bp, [cs:dcf_b]          ; next ring starts where this one ended
    cmp byte [cs:dcf_lvl], 1
    je dcf_ring_loop            ; never thinner than faintest level
    dec byte [cs:dcf_lvl]
    jmp dcf_ring_loop

dcf_vg_ret:
    ret

; ---
; fills dcf_mask / dcf_red for density level in dcf_lvl (2x2 Bayer dither)
; ---
dcf_set_masks:
    push ax
    push dx
    mov al, 0x28
    cmp byte [cs:dcf_lvl], 2
    jae dsm_col
    mov al, 0x04                ; thin inner ring is dark red
dsm_col:
    mov ah, al
    mov dx, ax                  ; dx = red in both pixels

    and ax, 0x00FF              ; red in left pixel only
    mov [cs:dcf_red], ax
    mov word [cs:dcf_mask], 0xFF00
    mov ax, dx
    and ax, 0xFF00              ; red in right pixel only
    mov [cs:dcf_red + 2], ax
    mov word [cs:dcf_mask + 2], 0x00FF

    cmp byte [cs:dcf_lvl], 3
    jne dsm_not3
    mov word [cs:dcf_mask], 0   ; level 3 even row: whole word red
    mov [cs:dcf_red], dx
dsm_not3:
    cmp byte [cs:dcf_lvl], 1
    jne dsm_done
    mov word [cs:dcf_mask + 2], 0xFFFF  ; level 1 odd row: world untouched
    mov word [cs:dcf_red + 2], 0
dsm_done:
    pop dx
    pop ax
    ret

; ---
; one run of stipple on current row
; in: di = start offset (even x), si = 0 (even row) or 2 (odd row), dcf_cnt = words
; keeps every register
; ---
dcf_run:
    push ax
    push bx
    push cx
    push dx
    push di
    mov dx, [cs:dcf_red + si]
    or dx, dx
    jz dcf_dr_done
    mov bx, [cs:dcf_mask + si]
    mov cx, [cs:dcf_cnt]
dcf_dr_loop:
    mov ax, [es:di]
    and ax, bx
    or ax, dx
    stosw
    loop dcf_dr_loop
dcf_dr_done:
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; draws one ring: bp = inner edge and dcf_b = outer edge (both in words, 2 px each)
; top strip over full width, then left and right side strips down to row 151
; NO bottom strip so road and hood are never covered!
; ---
dcf_draw_ring:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov ax, bp
    shl ax, 1
    mov [cs:dcf_A], ax
    mov ax, [cs:dcf_b]
    shl ax, 1
    mov [cs:dcf_B], ax

    ; top strip: rows A to B - 1, from x = A to x = 320 - A
    mov ax, [cs:dcf_A]
    mov cx, 320
    mul cx
    add ax, [cs:dcf_A]
    mov di, ax
    mov ax, 160
    sub ax, bp
    sub ax, bp
    mov [cs:dcf_cnt], ax
    mov bx, [cs:dcf_A]          ; bx = current row
    mov cx, [cs:dcf_B]
    sub cx, bx                  ; rows in strip
ddr_top_loop:
    mov si, bx
    and si, 1
    shl si, 1
    call dcf_run
    add di, 320
    inc bx
    loop ddr_top_loop

    ; side strips: rows B to 151 (left and right only)
    mov ax, [cs:dcf_B]
    mov cx, 320
    mul cx
    mov [cs:dcf_row], ax
    mov ax, [cs:dcf_b]
    sub ax, bp
    mov [cs:dcf_cnt], ax        ; words per side strip
    mov bx, [cs:dcf_B]
ddr_side_loop:
    mov si, bx
    and si, 1
    shl si, 1
    mov di, [cs:dcf_row]
    add di, [cs:dcf_A]          ; left strip at x = A
    call dcf_run
    mov di, [cs:dcf_row]
    add di, 320
    sub di, [cs:dcf_B]          ; right strip at x = 320 - B
    call dcf_run
    add word [cs:dcf_row], 320
    inc bx
    cmp bx, DCF_VIEW_H
    jb ddr_side_loop

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; windshield star and cracks
; originates at base of windshield (160, 146) right above the hood nose
; grows upward into the glass, dithering into dashes as it recovers
; ---
dcf_cracks:
    mov al, [cs:collision_timer]
    xor ah, ah
    mov dx, ax
    cmp dx, 2
    ja dcf_ck_active
    ret

dcf_ck_active:
    cmp dx, 14
    jb dcf_ck_nostar
    mov si, 0x1F                ; impact star at base of glass (soft silver 0x1F)
    mov ax, DCF_IX - 1
    mov bx, DCF_IY - 1
    mov cx, 3
    mov dx, 3
    call fill_rect
    mov ax, DCF_IX - 4
    mov bx, DCF_IY
    mov cx, 9
    mov dx, 1
    call fill_rect
    mov ax, DCF_IX
    mov bx, DCF_IY - 4
    mov cx, 1
    mov dx, 9
    call fill_rect
    mov al, [cs:collision_timer]
    xor ah, ah
    mov dx, ax
dcf_ck_nostar:
    xor bx, bx
    cmp dx, 13
    ja dcf_ck_mask
    mov bl, 1
    cmp dx, 7
    ja dcf_ck_mask
    mov bl, 3
dcf_ck_mask:
    mov ax, 34
    sub ax, dx
    cmp ax, DCF_NCRACKS
    jbe dcf_ck_count
    mov ax, DCF_NCRACKS
dcf_ck_count:
    mov cl, 3
    shl ax, cl
    add ax, dcf_crack_tab
    mov bp, ax
    mov si, dcf_crack_tab
dcf_ck_seg:
    cmp si, bp
    jae dcf_ck_ret
    mov di, [cs:si]             ; offset in buffer
    mov dx, [cs:si + 2]         ; step per pixel
    mov cx, [cs:si + 4]         ; length
    mov ax, [cs:si + 6]         ; al = crack colour, ah = shadow colour
dcf_ck_px:
    test cl, bl
    jnz dcf_ck_skip
    mov [es:di + 321], ah       ; shadow down & right
    mov [es:di], al
dcf_ck_skip:
    add di, dx
    dec cl
    jnz dcf_ck_px
    add si, 8
    jmp short dcf_ck_seg
dcf_ck_ret:
    ret

; ---
; sparks, 12 of them from the bumper nose (160, 150)
; ---
dcf_sparks:
    mov al, [cs:collision_timer]
    xor ah, ah
    mov dx, COLLISION_COOLDOWN
    sub dx, ax
    mov bp, dx                  ; bp = e
    cmp bp, DCF_SPARK_END_E
    jb dcf_sp_active
    ret

dcf_sp_active:
    cmp bp, 1
    ja dcf_sp_start
    mov si, 0x0F                ; flash blob on the bumper in first two frames
    mov ax, DCF_BX - 7
    mov bx, DCF_BY - 5
    mov cx, 15
    mov dx, 6
    call fill_rect

dcf_sp_start:
    mov si, dcf_spark_tab
dcf_sp_loop:
    cmp si, dcf_spark_end
    jae dcf_sp_ret
    mov bx, bp
    mov al, [cs:si]             ; vx
    imul bl
    sar ax, 1
    add ax, DCF_BX
    cmp ax, 318
    ja dcf_sp_next
    mov di, ax                  ; di = x
    mov al, [cs:si + 1]         ; vy
    imul bl
    sar ax, 1
    mov dx, ax
    mov al, bl
    mul bl
    shr ax, 1
    shr ax, 1                   ; gravity
    add ax, dx
    add ax, DCF_BY
    cmp ax, DCF_BY
    ja dcf_sp_next
    mov dx, ax
    mov cl, 6
    shl ax, cl
    mov dh, dl
    xor dl, dl
    add ax, dx
    add di, ax

    mov al, 0x0F
    cmp bp, 6
    jb dcf_sp_paint
    mov al, 0x0E
    cmp bp, 14
    jb dcf_sp_paint
    mov al, 0xF9
dcf_sp_paint:
    mov [es:di], al
    cmp bp, 8
    jae dcf_sp_next
    mov [es:di + 1], al
    mov [es:di + 320], al
    mov [es:di + 321], al
dcf_sp_next:
    add si, 2
    jmp short dcf_sp_loop
dcf_sp_ret:
    ret

; crack piece macro: start x, start y, step x, step y, length
%macro dcf_seg 5
    dw (%2) * 320 + (%1), (%4) * 320 + (%3), %5, 0x171F
%endmacro

; cracks rooted at (155, 168) on the bonnet, spreading across the hood surface
dcf_crack_tab:
    dcf_seg 155, 168, -1, -1, 6     ; left-up -> 149, 162
    dcf_seg 155, 168,  0, -1, 7     ; up -> 155, 161
    dcf_seg 155, 168,  1, -1, 6     ; right-up -> 161, 162
    dcf_seg 155, 168,  1,  0, 9     ; right -> 164, 168
    dcf_seg 155, 168, -1,  1, 4     ; left-down -> 151, 172
    dcf_seg 149, 162, -1,  0, 8     ; -> 141, 162
    dcf_seg 155, 161, -1, -1, 6     ; -> 149, 155
    dcf_seg 161, 162,  1,  0, 7     ; -> 168, 162
    dcf_seg 164, 168,  1,  1, 4     ; -> 168, 172
    dcf_seg 151, 172, -1,  0, 6     ; -> 145, 172
    dcf_seg 141, 162, -1, -1, 6     ; -> 135, 156
    dcf_seg 149, 155,  0, -1, 4     ; -> 149, 151
    dcf_seg 168, 162,  1, -1, 6     ; -> 174, 156
    dcf_seg 168, 172,  1,  0, 6     ; -> 174, 172
    dcf_seg 141, 162,  0, -1, 5     ; -> 141, 157
    dcf_seg 155, 161,  1, -1, 6     ; -> 161, 155

dcf_spark_tab:
    db -14,  -9
    db -10, -15
    db  -7, -11
    db  -4, -18
    db  -2,  -8
    db   0, -13
    db   2, -16
    db   4,  -7
    db   6, -14
    db   9, -10
    db  12, -17
    db  15,  -6
dcf_spark_end:

; ---
; draw all 3 traffic obstacle cars sorted back to front
; ---
draw_traffic:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    ; largest z first, so the near cars paint over the far ones
    call sort_traffic_cars

    xor bx, bx
draw_traffic_order_loop:
    mov al, [cs:traffic_draw_order + bx]
    push bx
    call draw_one_traffic_car
    pop bx
    inc bx
    cmp bx, 3
    jb draw_traffic_order_loop

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; sort 3 car indices in traffic_draw_order by z descending
sort_traffic_cars:
    mov byte [cs:traffic_draw_order + 0], 0
    mov byte [cs:traffic_draw_order + 1], 1
    mov byte [cs:traffic_draw_order + 2], 2

    mov al, [cs:traffic_draw_order + 0]
    mov bl, [cs:traffic_draw_order + 1]
    call compare_and_swap_cars
    mov [cs:traffic_draw_order + 0], al
    mov [cs:traffic_draw_order + 1], bl

    mov al, [cs:traffic_draw_order + 1]
    mov bl, [cs:traffic_draw_order + 2]
    call compare_and_swap_cars
    mov [cs:traffic_draw_order + 1], al
    mov [cs:traffic_draw_order + 2], bl

    mov al, [cs:traffic_draw_order + 0]
    mov bl, [cs:traffic_draw_order + 1]
    call compare_and_swap_cars
    mov [cs:traffic_draw_order + 0], al
    mov [cs:traffic_draw_order + 1], bl
    ret

; al and bl are car indices, swaps them if the car in al is the nearer one
compare_and_swap_cars:
    push si
    push di
    push cx
    push dx

    xor ah, ah
    mov si, ax
    add si, si
    mov cx, [cs:traffic_car_z + si]

    xor bh, bh
    mov di, bx
    add di, di
    mov dx, [cs:traffic_car_z + di]

    cmp cx, dx
    jae car_swap_done           ; first one is already the farther one

    mov cl, al
    mov al, bl
    mov bl, cl

car_swap_done:
    pop dx
    pop cx
    pop di
    pop si
    ret

; ---
; draw one traffic car, al = car index
; clobbers everything, draw_traffic saves what the caller needs
; ---
draw_one_traffic_car:
    mov [cs:tc_car], al
    xor ah, ah
    mov si, ax
    add si, si
    mov bx, [cs:traffic_car_z + si]
    cmp bx, TRAFFIC_Z_FAR
    ja tc_ret                   ; still behind the horizon
    cmp bx, TRAFFIC_Z_NEAR
    jb tc_ret                   ; already under the hood

    ; t = 2000000 / z, 2000000 = 0x001E8480 (z is at least 13900, so the quotient fits)
    mov dx, 0x001E
    mov ax, 0x8480
    div bx
    mov [cs:tc_t], ax

    call tc_geometry
    call tc_colors
    call tc_paint_body
    call tc_paint_cabin
    call tc_paint_lights
    call tc_paint_tires
tc_ret:
    ret

; ---
; update_road_scenery: scrolls roadside trees/bushes on highway grass
; ---
update_road_scenery:
    push ax
    push bx
    push dx
    mov ax, [cs:player_speed]
    mov bx, TRAFFIC_GAIN
    mul bx                     ; ax = how much closer we got this frame
    mov bx, [cs:scenery_z]
    sub bx, ax
    jc .respawn                ; wrapped around, definitely passed us
    cmp bx, TRAFFIC_Z_NEAR
    jae .store
.respawn:
    mov bx, 52000              ; far away again, so it pops in rarely
    xor byte [cs:scenery_side], 1
    test byte [cs:scenery_side], 1
    jnz .store                 ; cycle tree type every second respawn
    inc byte [cs:scenery_type]
    cmp byte [cs:scenery_type], 3
    jb .store
    mov byte [cs:scenery_type], 0
.store:
    mov [cs:scenery_z], bx
    pop dx
    pop bx
    pop ax
    ret

; ---
; scen_part: draws one slice of a tree, stacked upwards from the row in bx
; in:  al = colour, cl = width divisor, ch = height divisor
;      bx = row to sit on, bp = centre x, di = t
; out: bx = top row of this slice, so the next one can sit on it
; ---
scen_part:
    push ax                    ; keep the colour for later
    push cx                    ; keep both divisors
    xor ch, ch                 ; cx = width divisor
    mov ax, di
    xor dx, dx
    div cx                     ; ax = width = t / divisor
    pop cx
    push ax                    ; width waits on the stack
    mov cl, ch
    xor ch, ch                 ; cx = height divisor
    mov ax, di
    xor dx, dx
    div cx
    mov dx, ax                 ; dx = height
    pop cx                     ; cx = width
    mov ax, cx
    shr ax, 1
    neg ax
    add ax, bp                 ; x = centre - width/2
    sub bx, dx                 ; bx = top row of the slice
    pop si
    and si, 0x00FF             ; si = colour

    ; 1. render foliage or trunk block
    call tc_fill
    ret

; ---
; scen_canopy_shadow: 1-row dark underside shadow edge along base tier of canopy
; ---
scen_canopy_shadow:
    push bx
    push dx
    add bx, dx
    dec bx                     ; bottom-most row of this tier
    mov dx, 1
    mov si, 0x00               ; crisp black shadow line
    call tc_fill
    pop dx
    pop bx
    ret

; ---
; draw_road_scenery: renders rare roadside tree or bush on highway grass
; ---
draw_road_scenery:
    cmp word [cs:scenery_z], TRAFFIC_Z_FAR
    ja .ret
    cmp word [cs:scenery_z], TRAFFIC_Z_NEAR
    jae .in_range
.ret:
    ret
.in_range:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    mov bx, [cs:scenery_z]
    mov dx, 0x001E
    mov ax, 0x8480
    div bx                     ; ax = t = 2000000 / z
    mov di, ax                 ; di = t for the whole routine
    mov [cs:tc_t], di          ; sway code reads it from here
    mov bx, 5
    mul bx
    mov bx, 6
    xor dx, dx
    div bx                     ; ax = 5t/6 (curb distance from centre)
    mov bp, ax
    mov ax, [cs:cam_off4]      ; same camera sway as the road edges
    imul word [cs:tc_t]
    sar ax, 1
    sar ax, 1
    sar ax, 1
    sar ax, 1
    add ax, [cs:cam_yaw18]
    add ax, 9
    cwd
    mov bx, 18
    idiv bx
    add ax, 160                ; ax = road centre on screen
    mov bx, di
    shr bx, 1
    shr bx, 1
    add bx, 6                  ; margin, t/4 + 6, objects are slimmer now
    add bx, bp                 ; curb offset + margin
    cmp byte [cs:scenery_side], 0
    jne .right
    neg bx
.right:
    add ax, bx
    mov bp, ax                 ; bp = object centre x
    cmp bp, 320
    jb .on_screen
    jmp .out
.on_screen:
    mov bx, 32
    add bx, di                 ; bx = ground row

    ; ground contact shadow under trunk (anchors tree to grass)
    mov ax, bp
    sub ax, 3
    mov cx, 6
    mov dx, 1
    mov si, 0x00
    call tc_fill

    cmp byte [cs:scenery_type], 0
    jne .not_tree0

    ; --- Tree 1: Broad tiered tree ---
    mov al, 0x06
    mov cx, 0x060C             ; trunk w = t/12, h = t/6
    call scen_part
    mov al, 0x02
    mov cx, 0x0803             ; bottom tier w = t/3, h = t/8
    call scen_part
    call scen_canopy_shadow
    mov al, 0x02
    mov cx, 0x0A04             ; middle tier w = t/4, h = t/10
    call scen_part
    mov al, 0x0A
    mov cx, 0x0A06             ; top cap w = t/6, h = t/10
    call scen_part
    jmp .out

.not_tree0:
    cmp byte [cs:scenery_type], 1
    jne .tree_round

    ; --- Tree 2: Compact triangular cone / pine tree ---
    mov al, 0x06
    mov cx, 0x080E             ; trunk w = t/14, h = t/8
    call scen_part
    mov al, 0x02
    mov cx, 0x0A04             ; tier 1 (base) w = t/4, h = t/10
    call scen_part
    call scen_canopy_shadow
    mov al, 0x02
    mov cx, 0x0A06             ; tier 2 (mid)  w = t/6, h = t/10
    call scen_part
    mov al, 0x02
    mov cx, 0x0A09             ; tier 3 (upper) w = t/9, h = t/10
    call scen_part
    mov al, 0x0A
    mov cx, 0x0810             ; tip (cone peak) w = t/16, h = t/8
    call scen_part
    jmp .out

.tree_round:
    ; --- Tree 3: Circular Round Tree (Modeled from Sample Image) ---
    mov al, 0x06
    mov cx, 0x060E             ; trunk w = t/14, h = t/6
    call scen_part

    mov al, 0x02
    mov cx, 0x1006             ; tier 1 (bottom curve) w = t/6, h = t/16
    call scen_part
    call scen_canopy_shadow

    mov al, 0x02
    mov cx, 0x0E05             ; tier 2 (lower belly)  w = t/5, h = t/14
    call scen_part
    mov al, 0x02
    mov cx, 0x0C04             ; tier 3 (equator)      w = t/4, h = t/12
    call scen_part
    mov al, 0x0A
    mov cx, 0x0E05             ; tier 4 (upper curve)  w = t/5, h = t/14
    call scen_part
    mov al, 0x0A
    mov cx, 0x1008             ; tier 5 (rounded dome) w = t/8, h = t/16
    call scen_part

.out:
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ax = max(ax, bx)
tc_atleast:
    cmp ax, bx
    jge tc_atleast_done
    mov ax, bx
tc_atleast_done:
    ret

; one rectangle through fill_rect: ax = x, bx = y, cx = w, dx = h, si = color
; empty or negative sizes are skipped (fill_rect would run away with a zero height)
; keeps all registers, so the paint routines never depend on what fill_rect preserves
tc_fill:
    cmp cx, 1
    jl tc_fill_done
    cmp dx, 1
    jl tc_fill_done
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es
    ; cars can poke out of the screen sideways now, so clip x here
    or ax, ax
    jge tc_fill_left_ok
    add cx, ax                  ; w shrinks by what hangs out on the left
    xor ax, ax
tc_fill_left_ok:
    mov di, 320
    sub di, ax                  ; room to the right edge
    cmp cx, di
    jle tc_fill_right_ok
    mov cx, di
tc_fill_right_ok:
    cmp cx, 1
    jl tc_fill_skip
    call fill_rect
tc_fill_skip:
    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
tc_fill_done:
    ret

; ---
; all the sizes of the car from t, see the top of this section
; ---
tc_geometry:
    mov ax, [cs:tc_t]
    add ax, 32
    mov [cs:tc_y], ax

    mov ax, [cs:tc_t]           ; width = 11 t / 36
    mulc 11
    divc 36
    mov [cs:tc_w], ax

    mulc 5                      ; height = 5 w / 8
    divc 8
    mov [cs:tc_h], ax

    ; lane offset = 5 t / 9, center lane has none
    mov ax, [cs:tc_t]
    mulc 5
    divc 9
    mov dx, ax                  ; dx = offset
    mov bl, [cs:tc_car]
    xor bh, bh
    mov al, [cs:traffic_car_lane + bx]
    mov bx, 160
    cmp al, 1
    je tc_xm_done
    jb tc_lane_left
    add bx, dx                  ; right lane
    jmp tc_xm_done
tc_lane_left:
    sub bx, dx
tc_xm_done:
    ; same camera shift the road has on this row: off4 * t / 16 + yaw18 eighteenths of a pixel
    ; rounded to the nearest pixel, floor style so left and right shifts behave the same
    push bx
    mov ax, [cs:cam_off4]
    imul word [cs:tc_t]
    sar ax, 1
    sar ax, 1
    sar ax, 1
    sar ax, 1
    add ax, [cs:cam_yaw18]
    add ax, 9
    cwd
    mov bx, 18
    idiv bx
    or dx, dx
    jns tc_shift_pos
    dec ax                      ; idiv rounds towards zero, we want floor
tc_shift_pos:
    pop bx
    add bx, ax
    mov [cs:tc_xm], bx

    mov ax, [cs:tc_w]
    shr ax, 1
    sub bx, ax
    mov [cs:tc_xl], bx          ; left edge = middle - w / 2

    mov ax, [cs:tc_y]
    sub ax, [cs:tc_h]
    mov [cs:tc_yt], ax

    mov ax, [cs:tc_h]           ; cabin is 2 / 5 of the height
    add ax, ax
    divc 5
    mov [cs:tc_hc], ax
    add ax, [cs:tc_yt]
    mov [cs:tc_y0], ax

    mov ax, [cs:tc_h]           ; tires, at least 2 x 2
    divc 5
    mov bx, 2
    call tc_atleast
    mov [cs:tc_th], ax
    mov ax, [cs:tc_w]
    divc 9
    mov bx, 2
    call tc_atleast
    mov [cs:tc_tw], ax

    ; lower body = everything under the cabin except half a tire height (the dark strip under it)
    mov ax, [cs:tc_h]
    sub ax, [cs:tc_hc]          ; ax = h - hc
    mov cx, ax
    mov ax, [cs:tc_th]
    shr ax, 1
    sub cx, ax
    mov [cs:tc_bh], cx

    mov ax, [cs:tc_h]           ; bumper is a quarter of the lower body, at least 1
    sub ax, [cs:tc_hc]
    divc 4
    mov bx, 1
    call tc_atleast
    mov [cs:tc_bump], ax

    ; cabin is 3/4 of width, parity matched to tc_w so (w - cw) is even
    mov ax, [cs:tc_w]
    mulc 3
    shr ax, 1
    shr ax, 1
    mov bx, ax
    mov ax, [cs:tc_w]
    and ax, 1
    and bx, 0xFFFE
    or bx, ax
    mov [cs:tc_cw], bx
    shr bx, 1
    mov ax, [cs:tc_xm]
    sub ax, bx
    mov [cs:tc_cx], ax

    mov ax, [cs:tc_w]           ; taillights
    divc 6
    mov bx, 2
    call tc_atleast
    mov [cs:tc_tlw], ax
    mov ax, [cs:tc_h]
    sub ax, [cs:tc_hc]
    divc 3
    mov bx, 1
    call tc_atleast
    mov [cs:tc_tlh], ax

    ; license plate width parity matched to tc_w so (w - pw) is even
    mov ax, [cs:tc_w]
    divc 5
    mov bx, 3
    call tc_atleast
    mov bx, ax
    mov ax, [cs:tc_w]
    and ax, 1
    and bx, 0xFFFE
    or bx, ax
    mov [cs:tc_pw], bx
    mov ax, [cs:tc_h]
    divc 9
    mov bx, 1
    call tc_atleast
    mov [cs:tc_ph], ax

    ; rear window, inset by cabin_w / 8 (at least 1) on both sides
    mov ax, [cs:tc_cw]
    divc 8
    mov bx, 1
    call tc_atleast
    mov cx, ax                  ; cx = inset
    add ax, [cs:tc_cx]
    mov [cs:tc_gx], ax
    mov ax, [cs:tc_cw]
    sub ax, cx
    sub ax, cx
    mov [cs:tc_gw], ax

    mov ax, [cs:tc_yt]
    mov cx, [cs:tc_hc]
    cmp cx, 5
    jl tc_small_glass
    add ax, 2                   ; room for a roof frame above the glass
    sub cx, 3
    jmp tc_glass_set
tc_small_glass:
    inc ax
    sub cx, 2
    jg tc_glass_set             ; more than 0 rows left, keep them
    ; ensure at least 1px glass height if gw >= 4
    cmp word [cs:tc_gw], 4
    jl tc_glass_zero
    mov cx, 1
    jmp tc_glass_set
tc_glass_zero:
    xor cx, cx
tc_glass_set:
    mov [cs:tc_gy], ax
    mov [cs:tc_gh], cx
    ret

; ---
; fetch the colors of this car
; ---
tc_colors:
    mov bl, [cs:tc_car]
    xor bh, bh
    xor ah, ah
    mov al, [cs:traffic_car_color + bx]
    mov [cs:tc_col], ax
    mov al, [cs:traffic_car_hi + bx]
    mov [cs:tc_hi], ax
    mov al, [cs:traffic_car_sh + bx]
    mov [cs:tc_sh], ax
    mov al, [cs:traffic_car_tl + bx]
    mov [cs:tc_tl], ax
    mov al, [cs:traffic_car_tc + bx]
    mov [cs:tc_tc], ax
    ret

; ---
; shadow, undercarriage, lower body with its lit edge, bumper, chrome trim, side shade, trunk seam, plate
; ---
tc_paint_body:
    ; 1. ground shadow, the row right under the tires (0x15), the black under the body is the core
    ; row y - 1 is covered by tires and underbody so the shadow has to start on row y to be seen
    mov ax, [cs:tc_xl]
    dec ax
    mov bx, [cs:tc_y]
    mov cx, [cs:tc_w]
    add cx, 2
    mov dx, 1
    mov si, 0x15
    call tc_fill

    ; 1b. faint falloff one row lower on bigger cars (0x17, still darker than the asphalt)
    cmp word [cs:tc_w], 24
    jl tc_no_shadow_falloff
    mov ax, [cs:tc_xl]
    inc ax
    mov bx, [cs:tc_y]
    inc bx
    mov cx, [cs:tc_w]
    sub cx, 2
    mov dx, 1
    mov si, 0x17
    call tc_fill
tc_no_shadow_falloff:

    ; 2. dark strip under the body, between the tires
    mov dx, [cs:tc_th]
    shr dx, 1
    mov bx, [cs:tc_y]
    sub bx, dx
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_tw]
    mov cx, [cs:tc_w]
    sub cx, [cs:tc_tw]
    sub cx, [cs:tc_tw]
    mov si, 0x00
    call tc_fill

    ; 2b. chrome exhaust tips on wider cars (th >= 4, w ~ 32+)
    cmp word [cs:tc_th], 4
    jl tc_no_exhaust
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_tw]
    inc ax
    mov bx, [cs:tc_y]
    sub bx, dx
    mov cx, 2
    mov dx, 1
    mov si, 0x1B
    call tc_fill
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    sub ax, [cs:tc_tw]
    sub ax, 3
    mov cx, 2
    mov dx, 1
    mov si, 0x1B
    call tc_fill
tc_no_exhaust:

    ; 3. lower body: starts at y0 + 1 (leaving row y0 for rounded trunk shoulders)
    mov ax, [cs:tc_xl]
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, [cs:tc_w]
    mov dx, [cs:tc_bh]
    dec dx
    mov si, [cs:tc_col]
    call tc_fill

    ; 4. trunk edge catching the light (xl+1, w-2, leaves corners empty for rounding)
    mov ax, [cs:tc_xl]
    inc ax
    mov bx, [cs:tc_y0]
    mov cx, [cs:tc_w]
    sub cx, 2
    mov dx, 1
    mov si, [cs:tc_hi]
    call tc_fill

    ; 5. bumper (dark lower shade)
    mov ax, [cs:tc_xl]
    mov bx, [cs:tc_y0]
    add bx, [cs:tc_bh]
    sub bx, [cs:tc_bump]
    mov cx, [cs:tc_w]
    mov dx, [cs:tc_bump]
    mov si, [cs:tc_sh]
    call tc_fill

    ; 5b. gleaming chrome bumper strip (0x1B) on w >= 24 when bump >= 2
    cmp word [cs:tc_w], 24
    jl tc_no_bumper_chrome
    cmp word [cs:tc_bump], 2
    jl tc_no_bumper_chrome
    mov ax, [cs:tc_xl]
    inc ax
    mov bx, [cs:tc_y0]
    add bx, [cs:tc_bh]
    sub bx, [cs:tc_bump]
    mov cx, [cs:tc_w]
    sub cx, 2
    mov dx, 1
    mov si, 0x1B                ; chrome bumper highlight
    call tc_fill
tc_no_bumper_chrome:

    ; 6. right side shade (away from light, width max(1, w/16))
    mov ax, [cs:tc_w]
    shr ax, 1
    shr ax, 1
    shr ax, 1
    shr ax, 1                   ; ax = w / 16
    mov bx, 1
    call tc_atleast             ; at least 1px wide
    mov cx, ax
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    sub ax, cx
    mov bx, [cs:tc_y0]
    inc bx
    mov dx, [cs:tc_bh]
    sub dx, [cs:tc_bump]
    dec dx
    mov si, [cs:tc_sh]
    call tc_fill

    ; 7. trunk seam, only on cars big enough to show one
    cmp word [cs:tc_w], 28
    jl tc_no_seam
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_tlw]
    add ax, 2
    mov bx, [cs:tc_y0]
    add bx, [cs:tc_tlh]
    inc bx
    mov cx, [cs:tc_w]
    mov dx, [cs:tc_tlw]
    add dx, 2
    sub cx, dx
    sub cx, dx
    mov dx, 1
    mov si, [cs:tc_sh]
    call tc_fill
tc_no_seam:

    ; 8. license plate with distance LOD
    ; centered plate X position
    mov ax, [cs:tc_pw]
    shr ax, 1
    mov cx, [cs:tc_xm]
    sub cx, ax                  ; cx = plate X

    cmp word [cs:tc_w], 24
    jge tc_plate_detailed

    ; --- LOD 0 (w < 24): subtle chrome tag, 1 row, no bright pop ---
    mov ax, cx
    mov bx, [cs:tc_y0]
    add bx, [cs:tc_bh]
    sub bx, [cs:tc_bump]
    sub bx, 1
    mov cx, [cs:tc_pw]
    mov dx, 1
    mov si, 0x1B                ; subtle chrome tag
    call tc_fill
    ret

tc_plate_detailed:
    ; --- LOD 1 (w >= 24): dark recess cavity + white plate ---
    mov ax, cx
    dec ax
    mov bx, [cs:tc_y0]
    add bx, [cs:tc_bh]
    sub bx, [cs:tc_bump]
    sub bx, [cs:tc_ph]
    dec bx
    mov cx, [cs:tc_pw]
    add cx, 2
    mov dx, [cs:tc_ph]
    inc dx
    mov si, 0x14                ; dark recess
    call tc_fill

    ; centered white license plate (0x0F)
    inc ax
    inc bx
    mov cx, [cs:tc_pw]
    mov dx, [cs:tc_ph]
    mov si, 0x0F                ; white plate
    call tc_fill

    ; plate characters on near cars (w >= 36)
    cmp word [cs:tc_w], 36
    jl tc_plate_done
    cmp word [cs:tc_pw], 8
    jl tc_plate_done
    push ax
    push bx
    inc bx
    add ax, 2
    mov cx, 1
    mov dx, 1
    mov si, 0x14
    call tc_fill
    add ax, [cs:tc_pw]          ; second dot mirrors the first one, also when pw is odd
    sub ax, 5
    call tc_fill
    pop bx
    pop ax
tc_plate_done:
    ret

; ---
; cabin: roof cap one pixel narrower on each side, the main block, a flare where it meets the
; trunk, side mirrors, shaded right side, rear window with clean diagonal reflection & HMSL
; ---
tc_paint_cabin:
    ; roof cap, lit
    mov ax, [cs:tc_cx]
    inc ax
    mov bx, [cs:tc_yt]
    mov cx, [cs:tc_cw]
    sub cx, 2
    mov dx, 1
    mov si, [cs:tc_hi]
    call tc_fill

    ; tall cabins (hc >= 8) get a second roof row in body color, same slim width, so the roof
    ; slopes into the pillars and a frame is left above the glass
    ; bp keeps the number of roof rows until the shaded side is done
    mov bp, 1
    cmp word [cs:tc_hc], 8
    jl tc_cap_rows_ok
    inc bp
    mov ax, [cs:tc_cx]
    inc ax
    mov bx, [cs:tc_yt]
    inc bx
    mov cx, [cs:tc_cw]
    sub cx, 2
    mov dx, 1
    mov si, [cs:tc_col]
    call tc_fill
tc_cap_rows_ok:

    ; cabin block, starts right under the roof rows
    mov ax, [cs:tc_cx]
    mov bx, [cs:tc_yt]
    add bx, bp
    mov cx, [cs:tc_cw]
    mov dx, [cs:tc_hc]
    sub dx, bp
    mov si, [cs:tc_col]
    call tc_fill

    ; flare at the foot of the cabin, one pixel wider on both sides
    cmp word [cs:tc_hc], 4
    jl tc_no_flare
    mov ax, [cs:tc_cx]
    dec ax
    mov bx, [cs:tc_yt]
    add bx, [cs:tc_hc]
    dec bx
    mov cx, [cs:tc_cw]
    add cx, 2
    mov dx, 1
    mov si, [cs:tc_col]
    call tc_fill
tc_no_flare:

    ; side mirrors on wide/close cars (tc_w >= 28)
    cmp word [cs:tc_w], 28
    jl tc_no_mirrors
    ; left mirror
    mov ax, [cs:tc_cx]
    sub ax, 2
    mov bx, [cs:tc_y0]
    sub bx, 2
    mov cx, 2
    mov dx, 2
    mov si, [cs:tc_sh]
    call tc_fill
    mov dx, 1
    mov si, 0x1B                ; mirror top highlight
    call tc_fill
    ; right mirror
    mov ax, [cs:tc_cx]
    add ax, [cs:tc_cw]
    mov bx, [cs:tc_y0]
    sub bx, 2
    mov cx, 2
    mov dx, 2
    mov si, [cs:tc_sh]
    call tc_fill
    mov dx, 1
    mov si, 0x1B
    call tc_fill
tc_no_mirrors:

    ; shaded right side of the cabin, starts under the cap so the sloped roof corner stays clean
    mov ax, [cs:tc_cx]
    add ax, [cs:tc_cw]
    dec ax
    mov bx, [cs:tc_yt]
    add bx, bp
    mov cx, 1
    mov dx, [cs:tc_hc]
    sub dx, bp
    dec dx
    mov si, [cs:tc_sh]
    call tc_fill

    ; rear window (tinted dark glass 0x14)
    cmp word [cs:tc_gh], 1
    jge tc_has_glass
    ret
tc_has_glass:
    mov ax, [cs:tc_gx]
    mov bx, [cs:tc_gy]
    mov cx, [cs:tc_gw]
    mov dx, [cs:tc_gh]
    mov si, 0x14
    call tc_fill

    ; sky glint, a streak leaning like a slash, needs 4 glass rows so some dark glass is left
    cmp word [cs:tc_gh], 4
    jl tc_no_streak
    mov bp, [cs:tc_gh]
    sub bp, 2                   ; last two rows stay clean for the brake light
    mov ax, [cs:tc_gw]
    mov bx, ax
    shr ax, 1
    shr bx, 1
    shr bx, 1
    shr bx, 1
    add ax, bx                  ; a bit past the middle of the glass
    add ax, [cs:tc_gx]
    mov bx, [cs:tc_gy]
tc_streak_a:
    mov cx, 2
    mov dx, 1
    mov si, 0x1B                ; silver/whitish-gray glass reflection
    call tc_fill
    dec ax                      ; one pixel left per row, that is the lean
    inc bx
    dec bp
    jnz tc_streak_a

    ; thin second glint on taller glass, shorter and further left
    cmp word [cs:tc_gh], 5
    jl tc_no_streak
    mov bp, [cs:tc_gh]
    sub bp, 3
    mov ax, [cs:tc_gw]
    shr ax, 1
    shr ax, 1
    inc ax
    add ax, [cs:tc_gx]
    mov bx, [cs:tc_gy]
tc_streak_b:
    mov cx, 1
    mov dx, 1
    mov si, 0x1B                ; silver/whitish-gray reflection
    call tc_fill
    dec ax
    inc bx
    dec bp
    jnz tc_streak_b
tc_no_streak:

    ; rear wiper blade on very wide glass (gh >= 6 and w >= 36)
    cmp word [cs:tc_gh], 6
    jl tc_no_wiper
    cmp word [cs:tc_w], 36
    jl tc_no_wiper
    mov ax, [cs:tc_xm]
    add ax, 3
    mov bx, [cs:tc_gy]
    add bx, [cs:tc_gh]
    sub bx, 2
    mov cx, 5
    mov dx, 1
    mov si, 0x00                ; wiper blade
    call tc_fill
    mov ax, [cs:tc_xm]
    add ax, 3
    inc bx
    mov cx, 1
    mov dx, 1
    call tc_fill                ; wiper pivot, inner end of the blade
tc_no_wiper:

    ; high mounted brake light (HMSL) on wide cars (gw >= 12, gh >= 3)
    cmp word [cs:tc_gw], 12
    jl tc_glass_done
    cmp word [cs:tc_gh], 3
    jl tc_glass_done
    ; width matches parity (odd w gets an odd bar), and the bar is longer on big glass
    mov cx, 2
    cmp word [cs:tc_gw], 20
    jl tc_hmsl_base
    mov cx, 4
tc_hmsl_base:
    test byte [cs:tc_w], 1
    jz tc_hmsl_w_ok
    inc cx
tc_hmsl_w_ok:
    mov ax, cx
    shr ax, 1
    neg ax
    add ax, [cs:tc_xm]
    mov bx, [cs:tc_gy]
    add bx, [cs:tc_gh]
    dec bx
    mov dx, 1
    mov si, [cs:tc_tl]
    call tc_fill
    ; hot spot in the middle of the bar if gw >= 20, 2px on even w and 1px on odd w
    cmp word [cs:tc_gw], 20
    jl tc_glass_done
    mov cx, 2
    test byte [cs:tc_w], 1
    jz tc_hmsl_hot_ok
    dec cx
tc_hmsl_hot_ok:
    mov ax, cx
    shr ax, 1
    neg ax
    add ax, [cs:tc_xm]
    mov si, [cs:tc_tc]
    call tc_fill
tc_glass_done:
    ret

; ---
; taillights: LOD tiered (far: solid red; mid: red + center hot spot; near: amber split + red + hot spot)
; ---
tc_paint_lights:
    ; check if taillight is wide enough to split (tlw >= 5, w >= 28)
    cmp word [cs:tc_tlw], 5
    jl tc_solid_lights
    jmp tc_split_lights

tc_solid_lights:
    ; === SOLID RED LENSES (w < 28) ===
    ; left red lens
    mov ax, [cs:tc_xl]
    inc ax
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, [cs:tc_tlw]
    mov dx, [cs:tc_tlh]
    mov si, [cs:tc_tl]
    call tc_fill

    ; right red lens
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    dec ax
    sub ax, [cs:tc_tlw]
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, [cs:tc_tlw]
    mov dx, [cs:tc_tlh]
    mov si, [cs:tc_tl]
    call tc_fill

    ; mid cars (tlw == 4): centered 1px hot spot
    cmp word [cs:tc_tlw], 4
    jl tc_solid_done
    cmp word [cs:tc_tlh], 2
    jl tc_solid_done
    ; left hot spot
    mov ax, [cs:tc_xl]
    add ax, 2
    mov bx, [cs:tc_y0]
    add bx, 1
    mov cx, 1
    mov dx, 1
    mov si, [cs:tc_tc]
    call tc_fill
    ; right hot spot
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    sub ax, 3
    mov bx, [cs:tc_y0]
    add bx, 1
    mov cx, 1
    mov dx, 1
    mov si, [cs:tc_tc]
    call tc_fill
tc_solid_done:
    ret

tc_split_lights:
    ; === SPLIT DUAL-ELEMENT TAILLIGHTS (tlw >= 5) ===
    ; amber width: 2 px if tlw >= 7, else 1 px
    mov bp, 1
    cmp word [cs:tc_tlw], 7
    jl tc_split_aw_ok
    mov bp, 2
tc_split_aw_ok:

    ; LEFT TAILLIGHT:
    ; 1. outer amber turn signal (at tc_xl + 1)
    mov ax, [cs:tc_xl]
    inc ax
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, bp                  ; amber width
    mov dx, [cs:tc_tlh]
    mov si, 0x2A                ; amber turn signal
    call tc_fill

    ; 2. inner red brake light (at tc_xl + 1 + bp)
    mov ax, [cs:tc_xl]
    inc ax
    add ax, bp
    mov cx, [cs:tc_tlw]
    sub cx, bp                  ; red width
    mov si, [cs:tc_tl]          ; brake red
    call tc_fill

    ; RIGHT TAILLIGHT:
    ; 1. outer amber turn signal (at right edge)
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    dec ax
    sub ax, bp
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, bp
    mov dx, [cs:tc_tlh]
    mov si, 0x2A                ; amber turn signal
    call tc_fill

    ; 2. inner red brake light (to the left of amber)
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    dec ax
    sub ax, [cs:tc_tlw]
    mov cx, [cs:tc_tlw]
    sub cx, bp                  ; red width
    mov si, [cs:tc_tl]          ; brake red
    call tc_fill

    ; 3. centered bright hot spots inside the red sections
    cmp word [cs:tc_tlh], 2
    jl tc_lights_done

    ; red width = tlw - bp. Center of red section:
    ; left: xl + 1 + bp + ((tlw - bp) / 2)
    mov ax, [cs:tc_tlw]
    sub ax, bp
    shr ax, 1                   ; (tlw - bp) / 2
    add ax, [cs:tc_xl]
    inc ax
    add ax, bp
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, 1
    mov dx, 1
    mov si, [cs:tc_tc]          ; bright hot spot
    call tc_fill

    ; right: xl + w - 1 - tlw + ((tlw - bp - 1) / 2), the -1 mirrors the left one on even red widths
    mov ax, [cs:tc_tlw]
    sub ax, bp
    dec ax
    shr ax, 1
    add ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    dec ax
    sub ax, [cs:tc_tlw]
    mov bx, [cs:tc_y0]
    inc bx
    mov cx, 1
    mov dx, 1
    mov si, [cs:tc_tc]
    call tc_fill

tc_lights_done:
    ret

; ---
; tires go last so they sit in front of the body corners
; includes top-left ambient light and tire rounding
; ---
tc_paint_tires:
    ; left tire (black body)
    mov ax, [cs:tc_xl]
    mov bx, [cs:tc_y]
    sub bx, [cs:tc_th]
    mov cx, [cs:tc_tw]
    mov dx, [cs:tc_th]
    mov si, 0x00
    call tc_fill

    ; right tire (black body)
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    sub ax, [cs:tc_tw]
    mov bx, [cs:tc_y]
    sub bx, [cs:tc_th]
    mov cx, [cs:tc_tw]
    mov dx, [cs:tc_th]
    mov si, 0x00
    call tc_fill

    ; top tread highlight on larger tires (th >= 3, tw >= 3)
    cmp word [cs:tc_th], 3
    jl tc_tires_done
    cmp word [cs:tc_tw], 3
    jl tc_tires_done

    ; left tire top tread catching top-left light (0x16 gray)
    mov ax, [cs:tc_xl]
    mov bx, [cs:tc_y]
    sub bx, [cs:tc_th]
    mov cx, [cs:tc_tw]
    mov dx, 1
    mov si, 0x16                ; top tread highlight
    call tc_fill

    ; right tire top tread catching top-left light (0x16 gray)
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    sub ax, [cs:tc_tw]
    mov bx, [cs:tc_y]
    sub bx, [cs:tc_th]
    mov cx, [cs:tc_tw]
    mov dx, 1
    mov si, 0x16
    call tc_fill

    ; round off the outer top corner of each tire on big cars (th >= 4), bumper shade shows through
    cmp word [cs:tc_th], 4
    jl tc_tires_done
    mov ax, [cs:tc_xl]
    mov bx, [cs:tc_y]
    sub bx, [cs:tc_th]
    mov cx, 1
    mov dx, 1
    mov si, [cs:tc_sh]
    call tc_fill
    mov ax, [cs:tc_xl]
    add ax, [cs:tc_w]
    dec ax
    call tc_fill

tc_tires_done:
    ret

; ---
; 3. car bonnet and dashboard cowl
; ---
; this one owns 10 dac slots of its own (0xF6 to 0xFF) and loads them at the top of
; draw_bonnet, so nobody else has to call a palette routine for the hood
;   0xF6 to 0xFD is an orange ramp from dark to light (call them l0 to l7)
;   0xFE and 0xFF are pale bluish glass tints for the sky reflections on the dash
; the dashboard grays come from the default vga ramp (0x11 to 0x1F), nothing new needed
HOOD_HW0        equ 22          ; half width of the hood at row 152 (nose is 44px wide)

draw_bonnet:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    mov es, [cs:back_seg]       ; the back buffer, present copies it to the screen
    cld

    ; 0. load the hood palette
    mov dx, 0x03C8
    mov al, 0xF6                ; first slot we own
    out dx, al
    inc dx
    mov si, bonnet_pal
    mov cx, 30                  ; 10 colors * 3 bytes
bonnet_pal_loop:
    mov al, [cs:si]
    out dx, al
    inc si
    loop bonnet_pal_loop

    ; 1. hood: rows 152 to 175, centered on x = 160
    ; half width hw = HOOD_HW0 + 2 * dy, so the nose is 44px wide (about 2/3 of a lane
    ; at that row) and the base is 136px wide, edges still flare at the road rate
    ; every row is painted as a stack of bands, outer edge first on the left side and then
    ; mirrored on the right. going from the outer edge towards the middle:
    ;   1px contour, 2px dark roll off, 3px roll off, the flat body, a 1px groove,
    ;   a 1px lit rim, then the raised center dome and the crease at x = 159 / 160
    ; the dome half width c1 = 6 + dy / 2 so it flares slower than the hood body
    ; body length = hw minus c1 minus 7, that makes every row add up to exactly hw per side
    ; hood_shade_tab nudges the whole ramp up or down per row (bright at the nose, dark at the base)
    xor bp, bp                  ; bp = dy, 0 to 23

bonnet_row_loop:
    mov ax, bp
    add ax, 152
    add ax, [cs:bonnet_dy]      ; shudder after a crash, 0 normally
    mov cx, 320
    mul cx                      ; dx:ax = y * 320
    mov di, ax

    mov bx, bp
    shl bx, 1
    add bx, HOOD_HW0            ; bx = hw
    add di, 160
    add di, [cs:bonnet_dx]
    sub di, bx                  ; di = left end of the hood on this row

    mov ax, bp
    shr ax, 1
    add ax, 6
    mov si, ax                  ; si = c1

    mov dx, bx
    sub dx, si
    sub dx, 7                   ; dx = length of the flat body

    mov bx, bp
    add bx, hood_shade_tab
    mov bl, [cs:bx]
    add bl, 0xF6                ; bl = ramp origin for this row (l0 plus the shade nudge)

    ; left half, outer edge towards the middle
    mov al, 0xF6                ; contour never changes shade
    stosb
    mov cx, 2
    mov al, bl
    add al, 1
    rep stosb
    mov cx, 3
    mov al, bl
    add al, 2
    rep stosb
    mov cx, dx
    mov al, bl
    add al, 3                   ; flat body, the main orange
    rep stosb
    mov al, bl
    add al, 1                   ; groove around the dome
    stosb
    mov al, bl
    add al, 5                   ; lit rim of the dome
    stosb
    mov cx, si
    sub cx, 2
    mov al, bl
    add al, 4                   ; dome top
    rep stosb
    mov al, 0xFC                ; crease highlight, x = 159
    stosb

    ; right half, middle towards the outer edge
    mov al, bl
    add al, 1                   ; crease shadow, x = 160
    stosb
    mov cx, si
    sub cx, 2
    mov al, bl
    add al, 4
    rep stosb
    mov al, bl
    add al, 5
    stosb
    mov al, bl
    add al, 1
    stosb
    mov cx, dx
    mov al, bl
    add al, 3
    rep stosb
    mov cx, 3
    mov al, bl
    add al, 2
    rep stosb
    mov cx, 2
    mov al, bl
    add al, 1
    rep stosb
    mov al, 0xF6
    stosb

    inc bp
    cmp bp, 24
    jae bonnet_hood_done        ; loop body is too long for a short jump back
    jmp bonnet_row_loop
bonnet_hood_done:

    ; 2. dashboard body: rows 178 to 199, one gray per row from cowl_shade_tab
    ; (this used to clobber ax before di was copied, which is where the stray black ticks came from)
    mov bp, 178
cowl_row_loop:
    mov ax, 320
    mul bp
    mov di, ax
    add di, 8
    mov bx, bp
    sub bx, 178
    add bx, cowl_shade_tab
    mov al, [cs:bx]
    mov cx, 304
    rep stosb
    inc bp
    cmp bp, 200
    jb cowl_row_loop

    ; 3. all the small stuff from the rect table (same idea as the traffic cars)
    mov bp, bonnet_rect_table
bonnet_rect_loop:
    mov ax, [cs:bp]
    cmp ax, 0xFFFF
    je bonnet_rect_done
    mov bx, [cs:bp+2]
    mov cx, [cs:bp+4]
    mov dx, [cs:bp+6]
    mov si, [cs:bp+8]
    call fill_rect
    add bp, 10
    jmp bonnet_rect_loop
bonnet_rect_done:

    ; 4. defroster slats, thin light lines every 4px on top of the black recesses
    ; fill_rect might leave es somewhere else so set it again to be safe
    mov es, [cs:back_seg]       ; the back buffer, present copies it to the screen
    cld
    mov al, 0x17
    mov di, 184 * 320 + 26      ; left grille, first slat
    mov cx, 28
    call bonnet_slats
    mov di, 184 * 320 + 185     ; right grille is the mirror image
    mov cx, 28
    call bonnet_slats

    call draw_crash_flash       ; crash effect overlays world and hood, under HUD instruments

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; draws cx vertical slats, 4 rows tall and 4px apart, starting at di (color in al)
bonnet_slats:
    mov [es:di], al
    mov [es:di+320], al
    mov [es:di+640], al
    mov [es:di+960], al
    add di, 4
    loop bonnet_slats
    ret

; added to 0xF6 for every hood row (dy 0 to 23), signed, so the nose catches more sky
; and the base near the windshield sits in shadow
hood_shade_tab:
    db 1, 2, 2, 1, 1, 1, 1, 0
    db 0, 0, 0, 0, 0, 0, 0, 0
    db -1, -1, -1, -1, -1, -1, -1, -1

; gray per dashboard row 178 to 199, lighter at the top where the glass lights it
cowl_shade_tab:
    db 0x18, 0x17, 0x17, 0x16, 0x16                 ; 178 to 182
    db 0x15, 0x15, 0x15, 0x15, 0x15, 0x15, 0x15     ; 183 to 189
    db 0x14, 0x14, 0x14, 0x14, 0x14                 ; 190 to 194
    db 0x13, 0x13, 0x13, 0x12, 0x12                 ; 195 to 199

; dac values (6 bit), slots 0xF6 to 0xFF
; the base orange l3 is a hair brighter than the old 0x2A so the hood still reads the same
bonnet_pal:
    db 36, 11, 0                ; 0xF6 l0 contour
    db 47, 17, 0                ; 0xF7 l1
    db 57, 25, 0                ; 0xF8 l2
    db 63, 33, 0                ; 0xF9 l3 main orange
    db 63, 41, 3                ; 0xFA l4
    db 63, 50, 12               ; 0xFB l5
    db 63, 57, 26               ; 0xFC l6
    db 63, 62, 44               ; 0xFD l7 hot spot
    db 26, 34, 42               ; 0xFE glass tint
    db 34, 43, 52               ; 0xFF glass tint, lighter

; hood and dash details (x, y, w, h, color), 5 words per rect, ended by 0xFFFF
; painted in order so later lines sit on top of earlier ones
bonnet_rect_table:
    ; --- hood nose ---
    dw 138, 152, 44, 1, 0xF6        ; front lip, same width as the nose row
    dw 141, 153, 38, 1, 0xFC        ; leading edge catching the sky

    ; --- hood vents on the dome, left then right ---
    dw 153, 159, 5, 4, 0x00         ; recess
    dw 154, 160, 3, 1, 0xF8         ; slat
    dw 154, 162, 3, 1, 0xF8         ; slat
    dw 153, 163, 5, 1, 0xFB         ; lower lip lit from above
    dw 162, 159, 5, 4, 0x00
    dw 163, 160, 3, 1, 0xF8
    dw 163, 162, 3, 1, 0xF8
    dw 162, 163, 5, 1, 0xFB

    ; --- sky reflection on the hood, runs parallel to the hood edge (2px per row) ---
    dw 141, 155, 4, 1, 0xFC         ; wide streak
    dw 139, 156, 4, 1, 0xFC
    dw 137, 157, 4, 1, 0xFC
    dw 135, 158, 4, 1, 0xFC
    dw 133, 159, 4, 1, 0xFC
    dw 131, 160, 4, 1, 0xFC
    dw 146, 155, 2, 1, 0xFD         ; thin hot streak next to it
    dw 144, 156, 2, 1, 0xFD
    dw 142, 157, 2, 1, 0xFD
    dw 140, 158, 2, 1, 0xFD
    dw 176, 156, 2, 1, 0xFC         ; small one on the right
    dw 178, 157, 2, 1, 0xFC
    dw 180, 158, 2, 1, 0xFC
    dw 182, 159, 2, 1, 0xFC

    ; --- windshield base: wipers parked on the hood and the rubber seal ---
    dw 109, 172, 32, 1, 0x00        ; left wiper blade, parked flat
    dw 106, 171, 3, 3, 0x18         ; left pivot
    dw 179, 172, 32, 1, 0x00        ; right wiper blade, mirror image
    dw 211, 171, 3, 3, 0x18         ; right pivot
    dw 94, 174, 132, 1, 0x14        ; rubber seal, same width as hood row 174
    dw 92, 175, 136, 1, 0x00        ; seal shadow, last hood row

    ; --- cowl top trim and the dark groove under it ---
    dw 8, 176, 304, 1, 0x19         ; chrome strip
    dw 24, 176, 272, 1, 0x1B        ; brighter in the middle where the light hits it
    dw 90, 176, 140, 1, 0x1D
    dw 130, 176, 60, 1, 0x1E        ; small glint, not full white so it doesn't look like a bar
    dw 8, 177, 304, 1, 0x00         ; groove

    ; --- side pillars, black with a soft inner edge (rows 176 to 199) ---
    dw 0, 176, 6, 24, 0x00
    dw 6, 176, 1, 24, 0x11
    dw 7, 176, 1, 24, 0x13
    dw 312, 176, 1, 24, 0x13
    dw 313, 176, 1, 24, 0x11
    dw 314, 176, 6, 24, 0x00

    ; --- windshield reflections on the dash top, slanting left as they go down ---
    dw 72, 178, 5, 1, 0xFE
    dw 70, 179, 5, 1, 0xFE
    dw 68, 180, 5, 1, 0xFE
    dw 66, 181, 5, 1, 0xFE
    dw 64, 182, 5, 1, 0xFE
    dw 84, 178, 2, 1, 0xFF
    dw 82, 179, 2, 1, 0xFF
    dw 80, 180, 2, 1, 0xFF
    dw 78, 181, 2, 1, 0xFF
    dw 76, 182, 2, 1, 0xFF
    dw 232, 178, 5, 1, 0xFE
    dw 230, 179, 5, 1, 0xFE
    dw 228, 180, 5, 1, 0xFE
    dw 226, 181, 5, 1, 0xFE
    dw 224, 182, 5, 1, 0xFE
    dw 244, 178, 2, 1, 0xFF
    dw 242, 179, 2, 1, 0xFF
    dw 240, 180, 2, 1, 0xFF
    dw 238, 181, 2, 1, 0xFF
    dw 236, 182, 2, 1, 0xFF

    ; --- defroster grilles, left then right (slats get added after, see draw_bonnet) ---
    dw 24, 183, 112, 6, 0x00        ; recess
    dw 24, 189, 112, 1, 0x18        ; lower lip
    dw 184, 183, 112, 6, 0x00
    dw 184, 189, 112, 1, 0x18

    ; --- seam between the upper pad and the lower fascia ---
    dw 8, 193, 304, 1, 0x11         ; dark line
    dw 8, 194, 304, 1, 0x16         ; light edge right below it

    dw 0xFFFF                       ; end marker

; ---
; 4. vertical time bar on the left edge (sleek capsule design)
; outer frame (x=3..6, y=26..144, 4x119) with rounded caps at top and bottom
; inner cavity (x=4..5, y=27..143, 2x117)
; ---
draw_time_bar:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    ; 1. top rounded cap (row 26, 2px wide at x=4..5, corners 3 and 6 left empty)
    mov ax, 4
    mov bx, 26
    mov cx, 2
    mov dx, 1
    mov si, 0x00
    call fill_rect

    ; 2. bottom rounded cap (row 144, 2px wide at x=4..5, corners 3 and 6 left empty)
    mov ax, 4
    mov bx, 144
    mov cx, 2
    mov dx, 1
    mov si, 0x00
    call fill_rect

    ; 3. left outer wall (x=3, y=27..143, 1x117)
    mov ax, 3
    mov bx, 27
    mov cx, 1
    mov dx, 117
    mov si, 0x00
    call fill_rect

    ; 4. right outer wall (x=6, y=27..143, 1x117)
    mov ax, 6
    mov bx, 27
    mov cx, 1
    mov dx, 117
    mov si, 0x00
    call fill_rect

    ; 5. inner empty cavity background (x=4..5, y=27..143, 2x117)
    mov ax, 4
    mov bx, 27
    mov cx, 2
    mov dx, 117
    mov si, 0x14
    call fill_rect

    ; 6. solid red demo fill (70 rows high from y=74 to 143)
    mov ax, 4
    mov bx, 74
    mov cx, 2
    mov dx, 70
    mov si, 0x28
    call fill_rect

    ; 7. left column highlight (glossy shine)
    mov ax, 4
    mov bx, 74
    mov cx, 1
    mov dx, 70
    mov si, 0x40
    call fill_rect

    ; 8. top meniscus / cap highlight (pure white glint)
    mov ax, 4
    mov bx, 74
    mov cx, 2
    mov dx, 1
    mov si, 0x0F
    call fill_rect

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; =================================================================
; Phase 3: World Reset & Parking Simulation (Zaid)
; =================================================================

; ---
; reset_world_state: puts physics, camera, traffic and parking state back to the start values
; called by reset_level whenever a level (Highway or Parking) starts, game_mode is already set
; keeps every register (flags are the caller's problem, see reset_level)
; ---
traffic_start_z     dw 36000, 26500, 18000      ; keep these three in step with the car tables above
traffic_start_lane  db 1, 0, 2
traffic_start_pat   db 0, 3, 6

reset_world_state:
    push cx
    push si
    push di
    push ds
    push es
    push cs                     ; the string copies below need ds and es on our own segment
    pop ds
    push cs
    pop es
    cld

    xor cx, cx                  ; cx stays 0 for all the clears, shorter than a word store of 0
    mov [player_x_offset], cx
    mov [road_scroll_phase], cx
    mov [road_scroll_accum], cx
    mov [bonnet_dx], cx
    mov [bonnet_dy], cx
    mov [collision_flag], cl
    mov [collision_timer], cl
    mov [crash_car], cl

    ; camera spring and sway, and make the lane table rebuild on the next frame
    mov [cam_pos], cx
    mov [cam_vel], cx
    mov [cam_off4], cx
    mov [cam_yaw18], cx
    mov word [lane_key_off], 0x7FFF
    mov word [lane_key_yaw], 0x7FFF
    mov byte [player_lane], 1

    ; parking state, the sensor starts "far" so it doesn't flash red before the first check runs
    mov [park_x], cx
    mov [park_z], cx
    mov [park_vx], cx
    mov [park_hit], cl
    mov [park_in_bay], cl
    mov [steer_dir], cl
    mov word [sensor_dist], 0x7FFF

    ; traffic back to its starting spots (the draw order gets sorted again every frame)
    mov si, traffic_start_z
    mov di, traffic_car_z
    mov cx, 3
    rep movsw
    mov si, traffic_start_lane
    mov di, traffic_car_lane
    mov cx, 3
    rep movsb
    mov si, traffic_start_pat
    mov di, traffic_car_pat
    mov cx, 3
    rep movsb

    ; scenery back to starting spot
    mov word [scenery_z], 52000
    mov byte [scenery_side], 0
    mov byte [scenery_type], 0

    ; highway starts rolling, parking starts standing still
    mov word [player_speed], 78
    cmp byte [game_mode], 2
    jne rws_done
    mov word [player_speed], 0
rws_done:
    pop es
    pop ds
    pop di
    pop si
    pop cx
    ret

; =================================================================
; Phase 3, Part 2: Parking Lot Scene (Zaid)
; =================================================================

; Parked car color palettes (col, hi, sh, tl, tc)
park_car1_pal:  dw 0x1B, 0x1F, 0x14, 0x28, 0x0C     ; Silver / Gray
park_car2_pal:  dw 0x20, 0x09, 0x01, 0x28, 0x0C     ; Dark Blue
park_car3_pal:  dw 0x28, 0x40, 0x04, 0x0C, 0x0F     ; Red

; ---
; park_project: projects 3D world (X, Z) to 2D screen (x, y) and depth scale t
; input:  AX = X_world (-32768..32767), BX = Z_world
; output: CF set if clipped (behind camera or beyond horizon)
;         AX = screen_x (160 + x_rel * t / 1152)
;         BX = t (scale factor, 48..143)
;         DX = screen_y (row on screen = 32 + t)
; ---
park_project:
    push cx
    push si
    push di

    sub bx, [cs:park_z]         ; relative z to player
    cmp bx, TRAFFIC_Z_NEAR
    jb pp_clip                  ; under bonnet / behind camera
    cmp bx, TRAFFIC_Z_FAR
    ja pp_clip                  ; beyond horizon

    mov si, ax                  ; save X_world in si

    ; t = 2000000 / z_rel
    mov dx, 0x001E
    mov ax, 0x8480
    div bx                      ; ax = t
    mov di, ax                  ; di = t

    ; x_rel = X_world - park_x
    mov ax, si
    sub ax, [cs:park_x]         ; ax = x_rel

    ; screen_x = 160 + (x_rel * t) / 1152
    imul di                     ; dx:ax = x_rel * t
    mov bx, 1152
    idiv bx                     ; ax = pixel offset from center
    add ax, 160                 ; ax = screen_x

    ; screen_y = 32 + t
    mov dx, di
    add dx, 32
    mov bx, di                  ; bx = t

    clc
    pop di
    pop si
    pop cx
    ret

pp_clip:
    stc
    pop di
    pop si
    pop cx
    ret

; ---
; park_draw_car: draws a parked car at world (AX, BX) using color palette in SI
; ---
park_draw_car:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    call park_project
    jnc pdc_vis
    jmp pdc_ret
pdc_vis:
    mov [cs:tc_t], bx
    mov [cs:tc_xm], ax
    mov [cs:tc_y], dx

    ; copy colors
    mov ax, [cs:si]
    mov [cs:tc_col], ax
    mov ax, [cs:si + 2]
    mov [cs:tc_hi], ax
    mov ax, [cs:si + 4]
    mov [cs:tc_sh], ax
    mov ax, [cs:si + 6]
    mov [cs:tc_tl], ax
    mov ax, [cs:si + 8]
    mov [cs:tc_tc], ax

    ; compute body geometry from tc_t and tc_xm
    mov ax, [cs:tc_t]
    mulc 11
    divc 36
    mov [cs:tc_w], ax

    mulc 5
    divc 8
    mov [cs:tc_h], ax

    mov ax, [cs:tc_w]
    shr ax, 1
    mov bx, [cs:tc_xm]
    sub bx, ax
    mov [cs:tc_xl], bx

    mov ax, [cs:tc_y]
    sub ax, [cs:tc_h]
    mov [cs:tc_yt], ax

    mov ax, [cs:tc_h]
    add ax, ax
    divc 5
    mov [cs:tc_hc], ax
    add ax, [cs:tc_yt]
    mov [cs:tc_y0], ax

    mov ax, [cs:tc_h]
    divc 5
    mov bx, 2
    call tc_atleast
    mov [cs:tc_th], ax
    mov ax, [cs:tc_w]
    divc 9
    mov bx, 2
    call tc_atleast
    mov [cs:tc_tw], ax

    mov ax, [cs:tc_h]
    sub ax, [cs:tc_hc]
    mov cx, ax
    mov ax, [cs:tc_th]
    shr ax, 1
    sub cx, ax
    mov [cs:tc_bh], cx

    mov ax, [cs:tc_h]
    sub ax, [cs:tc_hc]
    divc 4
    mov bx, 1
    call tc_atleast
    mov [cs:tc_bump], ax

    ; cabin is 3/4 of width, parity matched to tc_w so (w - cw) is even
    mov ax, [cs:tc_w]
    mulc 3
    shr ax, 1
    shr ax, 1
    mov bx, ax
    mov ax, [cs:tc_w]
    and ax, 1
    and bx, 0xFFFE
    or bx, ax
    mov [cs:tc_cw], bx
    shr bx, 1
    mov ax, [cs:tc_xm]
    sub ax, bx
    mov [cs:tc_cx], ax

    mov ax, [cs:tc_w]
    divc 6
    mov bx, 2
    call tc_atleast
    mov [cs:tc_tlw], ax
    mov ax, [cs:tc_h]
    sub ax, [cs:tc_hc]
    divc 3
    mov bx, 1
    call tc_atleast
    mov [cs:tc_tlh], ax

    ; license plate width parity matched to tc_w so (w - pw) is even
    mov ax, [cs:tc_w]
    divc 5
    mov bx, 3
    call tc_atleast
    mov bx, ax
    mov ax, [cs:tc_w]
    and ax, 1
    and bx, 0xFFFE
    or bx, ax
    mov [cs:tc_pw], bx
    mov ax, [cs:tc_h]
    divc 9
    mov bx, 1
    call tc_atleast
    mov [cs:tc_ph], ax

    mov ax, [cs:tc_cw]
    divc 8
    mov bx, 1
    call tc_atleast
    mov cx, ax
    add ax, [cs:tc_cx]
    mov [cs:tc_gx], ax
    mov ax, [cs:tc_cw]
    sub ax, cx
    sub ax, cx
    mov [cs:tc_gw], ax

    mov ax, [cs:tc_yt]
    mov cx, [cs:tc_hc]
    cmp cx, 5
    jl pdc_sm_glass
    add ax, 2
    sub cx, 3
    jmp pdc_gl_set
pdc_sm_glass:
    inc ax
    sub cx, 2
    jg pdc_gl_set               ; more than 0 rows left, keep them
    cmp word [cs:tc_gw], 4
    jl pdc_gl_zero
    mov cx, 1
    jmp pdc_gl_set
pdc_gl_zero:
    xor cx, cx
pdc_gl_set:
    mov [cs:tc_gy], ax
    mov [cs:tc_gh], cx

    ; 1. ground contact shadow under car (0x14 dark asphalt shadow)
    ; grounds the tires and chassis onto the pavement, fills undercarriage between wheels
    mov ax, [cs:tc_xl]
    dec ax
    mov bx, [cs:tc_y]
    dec bx
    mov cx, [cs:tc_w]
    add cx, 2
    mov dx, 1
    cmp word [cs:tc_w], 20
    jl pdc_sh_1
    inc dx                      ; 2-row shadow for near cars
pdc_sh_1:
    mov si, 0x14
    call tc_fill

    ; render with existing tc_paint routines
    call tc_paint_body
    call tc_paint_cabin
    call tc_paint_lights
    call tc_paint_tires

pdc_ret:
    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; park_draw_cone: draws a 3D traffic cone at world (AX, BX)
; everything lives in cn_* memory variables, tc_fill keeps all registers
; ---
cn_x    dw 0                    ; screen x of the middle
cn_y    dw 0                    ; ground row
cn_t    dw 0
cn_w    dw 0                    ; base width
cn_h    dw 0                    ; height in rows
cn_xl   dw 0                    ; left edge of the base
cn_s0   dw 0                    ; first stripe row (counted from the bottom)
cn_s1   dw 0                    ; row after the stripe
cn_i    dw 0

park_draw_cone:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    call park_project
    jnc pcn_vis
    jmp pcn_ret
pcn_vis:
    mov [cs:cn_x], ax
    mov [cs:cn_y], dx
    mov [cs:cn_t], bx

    mov ax, [cs:cn_t]           ; height = t / 6, at least 6
    divc 6
    mov bx, 6
    call tc_atleast
    mov [cs:cn_h], ax

    mov ax, [cs:cn_t]           ; base width = t / 8, at least 5
    divc 8
    mov bx, 5
    call tc_atleast
    mov [cs:cn_w], ax

    mov ax, [cs:cn_h]           ; white stripe on the middle third
    divc 3
    mov [cs:cn_s0], ax
    add ax, ax
    mov [cs:cn_s1], ax

    mov ax, [cs:cn_w]           ; left edge of the base
    shr ax, 1
    mov bx, [cs:cn_x]
    sub bx, ax
    mov [cs:cn_xl], bx

    ; ground shadow, one pixel wider on each side
    mov ax, [cs:cn_xl]
    dec ax
    mov bx, [cs:cn_y]
    dec bx
    mov cx, [cs:cn_w]
    add cx, 2
    mov dx, 1
    mov si, 0x15
    call tc_fill

    ; black base plate, 2 rows
    mov ax, [cs:cn_xl]
    mov bx, [cs:cn_y]
    sub bx, 2
    mov cx, [cs:cn_w]
    mov dx, 2
    xor si, si
    call tc_fill

    ; tapered body, one row at a time from the bottom up
    mov word [cs:cn_i], 0
pcn_loop:
    mov ax, [cs:cn_i]
    cmp ax, [cs:cn_h]
    jl pcn_row
    jmp pcn_ret
pcn_row:
    mul word [cs:cn_w]          ; dx:ax = i * w (dx = 0)
    div word [cs:cn_h]          ; ax = i * w / h
    mov cx, [cs:cn_w]
    sub cx, ax                  ; row width
    cmp cx, 2
    jge pcn_w_ok
    mov cx, 2
pcn_w_ok:
    mov ax, cx
    shr ax, 1
    mov bx, [cs:cn_x]
    sub bx, ax
    mov ax, bx                  ; ax = row left edge
    mov bx, [cs:cn_y]
    sub bx, 3
    sub bx, [cs:cn_i]           ; bx = row
    mov si, 0xF9                ; orange
    mov dx, [cs:cn_i]
    cmp dx, [cs:cn_s0]
    jb pcn_paint
    cmp dx, [cs:cn_s1]
    jae pcn_paint
    mov si, 0x0F                ; white band
pcn_paint:
    mov dx, 1
    call tc_fill
    inc word [cs:cn_i]
    jmp pcn_loop

pcn_ret:
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; park_draw_bay: green bay outline and the white P
; bay world bounds: X -300..+300, Z 19500..25500
; the side lines are projected row by row (x = 160 + (X - park_x) * t / 1152, y = 32 + t),
; so they stay exact however the car moves, and a clipped end just loses its cross line
; ---
BAY_Z_FRONT     equ 19500
BAY_Z_BACK      equ 25500
BAY_COLOR       equ 0x0A

pk_tb       dw 0                ; t of the far end (first row)
pk_tf       dw 0                ; t of the near end (last row)
pk_xl       dw 0
pk_xr       dw 0
pk_xll      dw 0                ; outer left divider of stall -1 (X = -900)
pk_xrr      dw 0                ; outer right divider of stall +1 (X = +900)
bay_cur_col dw 0x0A             ; pulsed target bay color
pk_back_vis db 0
pk_front_vis db 0
p_let_x0    dw 0
p_let_y0    dw 0
p_let_w     dw 0
p_let_h     dw 0

; in: di = t, out: pk_xl, pk_xr, pk_xll, pk_xrr
; uses symmetric rounding to nearest pixel (+/- 576) so all 4 lines stay 100% straight and uniform
pdb_calc:
    push ax
    push cx
    push dx

    ; 1. left green bay edge: X = -300
    mov ax, -300
    sub ax, [cs:park_x]
    imul di                     ; dx:ax = x_rel * t
    or dx, dx
    js pdb_round_l_neg
    add ax, 576
    adc dx, 0
    jmp pdb_div_l
pdb_round_l_neg:
    sub ax, 576
    sbb dx, 0
pdb_div_l:
    mov cx, 1152
    idiv cx
    add ax, 160
    mov [cs:pk_xl], ax

    ; 2. right green bay edge: X = +300
    mov ax, 300
    sub ax, [cs:park_x]
    imul di                     ; dx:ax = x_rel * t
    or dx, dx
    js pdb_round_r_neg
    add ax, 576
    adc dx, 0
    jmp pdb_div_r
pdb_round_r_neg:
    sub ax, 576
    sbb dx, 0
pdb_div_r:
    mov cx, 1152
    idiv cx
    add ax, 160
    mov [cs:pk_xr], ax

    ; 3. outer left stall divider: X = -900
    mov ax, -900
    sub ax, [cs:park_x]
    imul di
    or dx, dx
    js pdb_round_ll_neg
    add ax, 576
    adc dx, 0
    jmp pdb_div_ll
pdb_round_ll_neg:
    sub ax, 576
    sbb dx, 0
pdb_div_ll:
    mov cx, 1152
    idiv cx
    add ax, 160
    mov [cs:pk_xll], ax

    ; 4. outer right stall divider: X = +900
    mov ax, 900
    sub ax, [cs:park_x]
    imul di
    or dx, dx
    js pdb_round_rr_neg
    add ax, 576
    adc dx, 0
    jmp pdb_div_rr
pdb_round_rr_neg:
    sub ax, 576
    sbb dx, 0
pdb_div_rr:
    mov cx, 1152
    idiv cx
    add ax, 160
    mov [cs:pk_xrr], ax

    pop dx
    pop cx
    pop ax
    ret

; in: di = t, draws a 2 row cross line over the full bay width
pdb_cross:
    call pdb_calc
    mov ax, [cs:pk_xl]
    mov bx, di
    add bx, 32
    mov cx, [cs:pk_xr]
    sub cx, ax
    inc cx                      ; span pk_xl..pk_xr inclusive
    mov dx, 2
    mov si, [cs:bay_cur_col]
    call tc_fill
    ret

; in: ax = 2000000 / ax (z -> t), z must be at least 13900
pk_z_to_t:
    push dx
    push bx
    mov bx, ax
    mov dx, 0x001E
    mov ax, 0x8480
    div bx
    pop bx
    pop dx
    ret

park_draw_bay:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    ; dynamic pulsing green for the goal bay (arcade feedback)
    ; pulses between bright neon green 0x0A and deeper green 0x02
    mov si, 0x0A
    cmp byte [cs:park_in_bay], 0
    je pdb_not_in_bay
    ; when parked in bay: celebratory white/green flash
    mov si, 0x0F
    test byte [cs:hud_last_tick], 4
    jnz pdb_col_set
    mov si, 0x0A
    jmp pdb_col_set
pdb_not_in_bay:
    test byte [cs:hud_last_tick], 8
    jz pdb_col_set
    mov si, 0x02
pdb_col_set:
    mov [cs:bay_cur_col], si

    mov byte [cs:pk_back_vis], 0
    mov byte [cs:pk_front_vis], 0

    ; far end
    mov ax, BAY_Z_BACK
    sub ax, [cs:park_z]
    jb pdb_early                ; car is past the bay
    cmp ax, TRAFFIC_Z_NEAR
    jb pdb_early                ; bay is under the hood
    cmp ax, TRAFFIC_Z_FAR
    ja pdb_back_far
    call pk_z_to_t
    mov [cs:pk_tb], ax
    mov byte [cs:pk_back_vis], 1
    jmp pdb_front
pdb_early:
    jmp pdb_ret                 ; short hop so the jb above stays inside 8086 range
pdb_back_far:
    mov word [cs:pk_tb], 50     ; bay runs on past the horizon

pdb_front:
    mov ax, BAY_Z_FRONT
    sub ax, [cs:park_z]
    jb pdb_front_near
    cmp ax, TRAFFIC_Z_NEAR
    jb pdb_front_near
    cmp ax, TRAFFIC_Z_FAR
    ja pdb_early                ; the whole bay is behind the horizon (hops to pdb_ret)
    call pk_z_to_t
    mov [cs:pk_tf], ax
    mov byte [cs:pk_front_vis], 1
    jmp pdb_sides
pdb_front_near:
    mov word [cs:pk_tf], 143    ; near end is under the hood, sides run to the last row

pdb_sides:
    mov di, [cs:pk_tb]
pdb_side_loop:
    cmp di, [cs:pk_tf]
    jle pdb_side_row
    jmp pdb_ends
pdb_side_row:
    call pdb_calc
    mov bx, di
    add bx, 32
    mov dx, 1

    ; 1. Target bay floor tint (dark green 0x02 goal zone, Dr. Driving style)
    mov ax, [cs:pk_xl]
    add ax, 2
    mov cx, [cs:pk_xr]
    sub cx, ax
    dec cx                      ; span between the two green lines
    jle pdb_no_floor
    mov si, 0x02                ; dark green goal zone tint
    call tc_fill
pdb_no_floor:

    ; 2. Outer stall divider lines (clean concrete white/gray 0x1B, width 2)
    mov cx, 2
    mov si, 0x1B
    mov ax, [cs:pk_xll]
    call tc_fill                ; stall -1 outer line [pk_xll, pk_xll + 1]
    mov ax, [cs:pk_xrr]
    dec ax
    call tc_fill                ; stall +1 outer line [pk_xrr - 1, pk_xrr]

    ; 3. Green center target bay side lines (pulsing green, symmetric width 2)
    mov ax, [cs:pk_xl]
    mov cx, 2
    mov si, [cs:bay_cur_col]
    call tc_fill                ; left bay line [pk_xl, pk_xl + 1]
    mov ax, [cs:pk_xr]
    dec ax                      ; right bay line [pk_xr - 1, pk_xr]
    call tc_fill
    inc di
    jmp pdb_side_loop

pdb_ends:
    cmp byte [cs:pk_back_vis], 0
    jne pdb_has_back
    jmp pdb_no_back
pdb_has_back:

    ; refresh projection for the back row di = pk_tb
    mov di, [cs:pk_tb]
    call pdb_calc

    ; 1. Adjacent stalls back lines (white/concrete 0x1B)
    ; Stall -1 back line: from pk_xll to pk_xl
    mov ax, [cs:pk_xll]
    mov bx, di
    add bx, 32
    mov cx, [cs:pk_xl]
    sub cx, ax
    inc cx
    mov dx, 2
    mov si, 0x1B
    call tc_fill

    ; Stall +1 back line: from pk_xr to pk_xrr
    mov ax, [cs:pk_xr]
    mov bx, di
    add bx, 32
    mov cx, [cs:pk_xrr]
    sub cx, ax
    inc cx
    mov dx, 2
    mov si, 0x1B
    call tc_fill

    ; 2. Target bay back line (pulsing green)
    call pdb_cross

    ; 3. 3D Concrete Wheel Stop inside the target bay
    ; Inset curb block: ax = pk_xl + 3, width = pk_xr - pk_xl - 6
    mov ax, [cs:pk_xl]
    add ax, 3
    mov cx, [cs:pk_xr]
    sub cx, [cs:pk_xl]
    sub cx, 6
    cmp cx, 8
    jl pdb_no_back              ; too narrow at extreme distance

    ; Top highlight: concrete white (0x1B) at row Y - 1
    mov bx, di
    add bx, 31
    mov dx, 1
    mov si, 0x1B
    call tc_fill

    ; Body: medium concrete gray (0x18) at row Y
    mov bx, di
    add bx, 32
    mov dx, 1
    mov si, 0x18
    call tc_fill

    ; Contact shadow: dark asphalt shadow (0x14) at row Y + 1
    mov bx, di
    add bx, 33
    mov dx, 1
    mov si, 0x14
    call tc_fill

pdb_no_back:
    ; front end of bay stays open so the player drives into an open U-stall

    ; the P, centered in the bay at Z = 22500, drawn upright on the asphalt
    mov ax, 0
    mov bx, 22500
    call park_project
    jnc pdb_p_vis
pdb_gone:
    jmp pdb_ret
pdb_p_vis:
    mov si, ax                  ; middle x
    mov di, dx                  ; base row

    mov ax, bx                  ; height = t / 8, at least 8
    divc 8
    mov bx, 8
    call tc_atleast
    mov [cs:p_let_h], ax

    add ax, ax                  ; width = 2 h / 3, at least 6
    divc 3
    mov bx, 6
    call tc_atleast
    mov [cs:p_let_w], ax

    shr ax, 1
    mov bx, si
    sub bx, ax
    mov [cs:p_let_x0], bx
    mov ax, di
    sub ax, [cs:p_let_h]
    mov [cs:p_let_y0], ax

    ; stem
    mov ax, [cs:p_let_x0]
    mov bx, [cs:p_let_y0]
    mov cx, 2
    mov dx, [cs:p_let_h]
    mov si, 0x0F
    call tc_fill
    ; top bar
    mov cx, [cs:p_let_w]
    mov dx, 2
    call tc_fill
    ; middle bar
    mov dx, [cs:p_let_h]
    shr dx, 1
    add bx, dx
    mov dx, 2
    call tc_fill
    ; right side of the loop
    mov ax, [cs:p_let_x0]
    add ax, [cs:p_let_w]
    sub ax, 2
    mov bx, [cs:p_let_y0]
    mov cx, 2
    mov dx, [cs:p_let_h]
    shr dx, 1
    add dx, 2
    call tc_fill

pdb_ret:
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; draw_parking_scene: renders complete 3D parking lot with perspective objects
; ---
draw_parking_scene:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    mov es, [cs:back_seg]       ; back buffer
    cld

    ; 1. Sky: rows 0 to 65 in sky blue (color 0x4D, matches highway)
    xor di, di
    mov ax, 0x4D4D
    mov cx, 10560               ; 66 * 320 / 2 words
    rep stosw

    ; 2. Horizon haze: rows 66 to 71 (matches highway haze 0xEA..0xEF)
    mov al, 0xEA
dps_haze_loop:
    mov ah, al
    mov cx, 160
    rep stosw
    inc al
    cmp al, 0xF0
    jb dps_haze_loop

    ; 3. Perimeter Concrete Barrier Wall with Red Safety Trim (rows 72 to 79, Dr. Driving style)
    ; Row 72: Concrete cap / coping (0x1B concrete white/gray)
    mov ax, 0x1B1B
    mov cx, 160
    rep stosw

    ; Rows 73-74: Upper concrete wall face (0x18 medium concrete gray)
    mov ax, 0x1818
    mov cx, 320                 ; 2 rows * 160 words
    rep stosw

    ; Rows 75-76: High-visibility Red & White hazard safety stripe band (2 rows)
    ; 16-pixel alternating blocks of Red (0x28) and White (0x0F)
    mov cx, 640                 ; 2 rows * 320 pixels
dps_hazard_loop:
    mov ax, cx
    and ax, 16
    jnz dps_hz_red
    mov al, 0x0F                ; white safety reflector block
    stosb
    jmp dps_hz_next
dps_hz_red:
    mov al, 0x28                ; vivid red safety reflector block
    stosb
dps_hz_next:
    loop dps_hazard_loop

    ; Rows 77-78: Lower concrete wall base (0x18 medium concrete gray)
    mov ax, 0x1818
    mov cx, 320                 ; 2 rows * 160 words
    rep stosw

    ; Row 79: Wall base contact shadow / seam (0x14 dark charcoal shadow)
    mov ax, 0x1414
    mov cx, 160
    rep stosw

    ; 4. Parking lot asphalt: rows 80 to 199 (color 0x19)
    mov ax, 0x1919
    mov cx, 19200               ; 120 * 320 / 2 words
    rep stosw

    ; 5. Ground line markings & P-Bay
    call park_draw_bay

    ; 6. Parked Cars (ordered far to near for correct occlusion)
    ; Far red car (X=0, Z=32000)
    mov ax, 0
    mov bx, 32000
    mov si, park_car3_pal
    call park_draw_car

    ; Left silver car (X=-640, Z=22000)
    mov ax, -640
    mov bx, 22000
    mov si, park_car1_pal
    call park_draw_car

    ; Right dark blue car (X=640, Z=22000)
    mov ax, 640
    mov bx, 22000
    mov si, park_car2_pal
    call park_draw_car

    ; 7. Traffic Cones at the front corners of the P-Bay (nearer than cars)
    ; Left cone (X=-300, Z=19500)
    mov ax, -300
    mov bx, 19500
    call park_draw_cone

    ; Right cone (X=300, Z=19500)
    mov ax, 300
    mov bx, 19500
    call park_draw_cone

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; =================================================================
; Phase 3, Part 3: Parking Motion & Camera (Zaid)
; =================================================================

PARK_Z_GAIN         equ 6           ; Z displacement per speed unit per frame
PARK_Z_MIN          equ 0           ; lot entrance boundary
; the car front sits TRAFFIC_Z_NEAR ahead of park_z (that is where the hood hides things),
; the bay runs Z 19500..25500, so the front can reach 24900 and the car still fits inside
PARK_CAR_FRONT      equ TRAFFIC_Z_NEAR  ; car front in world Z = park_z + this (Part 4 uses it too)
PARK_Z_MAX          equ 11000       ; max forward depth, front edge ends inside the bay
PARK_X_MIN          equ -700        ; left boundary of lot
PARK_X_MAX          equ 700         ; right boundary of lot
PARK_VX_MAX         equ 10          ; max lateral velocity
PARK_VX_ACCEL       equ 2           ; lateral acceleration per frame

park_vx             dw 0            ; current lateral velocity (internal to scene.asm)

; ---
; update_parking_motion: updates player car position (park_x, park_z) in parking lot
; called once per frame from mode_parking in main.asm
; reads: player_speed, reverse_flag, steer_dir (or whl_key fallback), collision_timer
; writes: park_x, park_z, park_vx
; preserves all registers
; ---
update_parking_motion:
    push ax
    push bx
    push dx

    ; 1. in the crash cooldown the car is frozen, sideways glide included, so it cannot
    ; slip sideways into the thing it just hit
    cmp byte [cs:collision_timer], 0
    je upm_go
    mov word [cs:park_vx], 0
    jmp upm_exit
upm_go:

    ; 2. longitudinal motion (Z)
    mov ax, [cs:player_speed]
    or ax, ax
    jz upm_steer_only

    mov bx, PARK_Z_GAIN
    mul bx                      ; ax = speed * gain (dx is 0)
    mov dx, ax                  ; dx = step

    cmp byte [cs:reverse_flag], 0
    jne upm_reverse

    ; forward: park_z increases
    mov ax, [cs:park_z]
    add ax, dx
    cmp ax, PARK_Z_MAX
    jbe upm_z_save
    mov ax, PARK_Z_MAX
    jmp upm_z_save

upm_reverse:
    ; backward: park_z decreases
    mov ax, [cs:park_z]
    sub ax, dx
    jnc upm_z_chk_min
    xor ax, ax                  ; underflow clamp
    jmp upm_z_save
upm_z_chk_min:
    cmp ax, PARK_Z_MIN
    jae upm_z_save
    mov ax, PARK_Z_MIN

upm_z_save:
    mov [cs:park_z], ax

upm_steer_only:
    ; 3. lateral steering (X)
    ; read steer_dir (-1 = left, +1 = right, 0 = none)
    mov al, [cs:steer_dir]
    cmp al, 1
    je upm_steer_right
    cmp al, -1
    je upm_steer_left

    ; fallback: check whl_key (1 = left, 2 = right, 0 = none)
    mov al, [cs:whl_key]
    cmp al, 1
    je upm_steer_left
    cmp al, 2
    je upm_steer_right

    ; no steering active: apply damping/friction to park_vx
    mov ax, [cs:park_vx]
    or ax, ax
    jz upm_apply_x
    js upm_damp_neg
    dec ax                      ; positive vx decays towards 0
    jmp upm_vx_damped
upm_damp_neg:
    inc ax                      ; negative vx decays towards 0
upm_vx_damped:
    mov [cs:park_vx], ax
    jmp upm_apply_x

upm_steer_left:
    mov ax, [cs:park_vx]
    sub ax, PARK_VX_ACCEL
    cmp ax, -PARK_VX_MAX
    jge upm_vx_left_ok
    mov ax, -PARK_VX_MAX
upm_vx_left_ok:
    mov [cs:park_vx], ax
    jmp upm_apply_x

upm_steer_right:
    mov ax, [cs:park_vx]
    add ax, PARK_VX_ACCEL
    cmp ax, PARK_VX_MAX
    jle upm_vx_right_ok
    mov ax, PARK_VX_MAX
upm_vx_right_ok:
    mov [cs:park_vx], ax

upm_apply_x:
    mov ax, [cs:park_x]
    add ax, [cs:park_vx]

    ; clamp park_x between PARK_X_MIN and PARK_X_MAX
    cmp ax, PARK_X_MIN
    jge upm_chk_max
    mov ax, PARK_X_MIN
    mov word [cs:park_vx], 0
    jmp upm_x_save
upm_chk_max:
    cmp ax, PARK_X_MAX
    jle upm_x_save
    mov ax, PARK_X_MAX
    mov word [cs:park_vx], 0

upm_x_save:
    mov [cs:park_x], ax

upm_exit:
    pop dx
    pop bx
    pop ax
    ret

; =================================================================
; Phase 3, Part 4: Parking Collision & Sensor Distance (Zaid)
; =================================================================

; Obstacle world tables: 2 cones at entrance, 2 side cars, 1 far car
park_obs_x          dw -300, 300, -640, 640, 0
park_obs_z          dw 19500, 19500, 22000, 22000, 32000
park_obs_reach      dw 200, 200, 352, 352, 352
PARK_OBS_COUNT      equ 5

; Bay success bounding box (where the whole car fits inside the P bay)
BAY_X_TOLERANCE     equ 140         ; |park_x| <= 140 (car width 320 stays within -300..+300)
BAY_Z_ENTER         equ 9600        ; car rear clears front cones at 19500 (rear = park_z + 9900)
BAY_Z_LEAVE         equ 11000       ; car front stays before back line at 25500

; ---
; check_parking_collision: handles parking collisions, sensor distance and bay check
; called once per frame from mode_parking in main.asm
; reads: park_x, park_z, collision_timer, player_score, game_state
; writes: park_hit, park_in_bay, sensor_dist, collision_timer, collision_flag, player_speed
; preserves all registers
; ---
check_parking_collision:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    cmp byte [cs:game_state], 0     ; round over (parked or game over)? skip collision
    je cpc_active
    jmp cpc_done
cpc_active:

    mov word [cs:bonnet_dx], 0
    mov word [cs:bonnet_dy], 0

    ; 1. handle active crash cooldown
    mov al, [cs:collision_timer]
    or al, al
    jz cpc_no_cooldown
    dec al
    mov [cs:collision_timer], al
    mov word [cs:player_speed], 0   ; hold speed at 0 during crash recovery
    jz cpc_cooldown_ended           ; last frame of cooldown
    mov byte [cs:collision_flag], 1
    mov byte [cs:park_hit], 1
    call crash_shake                ; hood shudder and camera shake
    jmp cpc_calc_sensor
cpc_cooldown_ended:
    mov byte [cs:collision_flag], 0
    mov byte [cs:park_hit], 0
    jmp cpc_calc_sensor

cpc_no_cooldown:
    ; 2. check collision against all 5 obstacles
    xor bx, bx                      ; obstacle index 0..4
cpc_obs_loop:
    mov si, bx
    add si, si                      ; word offset

    ; relative Z = Z_obs - park_z
    mov ax, [cs:park_obs_z + si]
    sub ax, [cs:park_z]

    ; check if within front bumper impact zone [13900, 16667]
    cmp ax, COLLISION_Z_MAX
    ja cpc_next_obs
    cmp ax, COLLISION_Z_MIN
    jb cpc_next_obs

    ; check lateral overlap: |X_obs - park_x| < reach
    mov ax, [cs:park_obs_x + si]
    sub ax, [cs:park_x]
    or ax, ax
    jns cpc_x_pos
    neg ax
cpc_x_pos:
    cmp ax, [cs:park_obs_reach + si]
    jb cpc_trigger_crash

cpc_next_obs:
    inc bx
    cmp bx, PARK_OBS_COUNT
    jb cpc_obs_loop
    jmp cpc_calc_sensor

cpc_trigger_crash:
    mov byte [cs:collision_flag], 1
    mov byte [cs:park_hit], 1
    mov byte [cs:collision_timer], COLLISION_COOLDOWN
    mov word [cs:player_speed], 0

    ; snap park_z back so obstacle sits just outside the impact zone (prevents repeat hits)
    mov ax, [cs:park_obs_z + si]
    sub ax, COLLISION_Z_MAX + 1
    mov [cs:park_z], ax

    ; deduct 50 points, floor at 0
    mov ax, [cs:player_score]
    cmp ax, COLLISION_PENALTY
    jbe cpc_score_zero
    sub ax, COLLISION_PENALTY
    jmp cpc_score_set
cpc_score_zero:
    xor ax, ax
cpc_score_set:
    mov [cs:player_score], ax

    mov al, [cs:collision_timer]
    call crash_shake

cpc_calc_sensor:
    ; 3. find nearest forward obstacle distance for sensor_dist (0 = touching impact line)
    mov di, 0x7FFF                  ; di = min_dist (start at max)
    xor bx, bx
cpc_sensor_loop:
    mov si, bx
    add si, si

    ; relative Z = Z_obs - park_z
    mov ax, [cs:park_obs_z + si]
    sub ax, [cs:park_z]

    ; only look at obstacles ahead of front bumper (z_rel >= 13900)
    cmp ax, TRAFFIC_Z_NEAR
    jb cpc_sensor_next

    ; dist = max(0, z_rel - COLLISION_Z_MAX) so 0 = touching
    cmp ax, COLLISION_Z_MAX
    jb cpc_sensor_touching
    sub ax, COLLISION_Z_MAX
    jmp cpc_sensor_dist_ok
cpc_sensor_touching:
    xor ax, ax
cpc_sensor_dist_ok:
    mov cx, ax                      ; cx = distance to impact line

    ; check if obstacle is within sensor cone (|dx| <= 450)
    mov ax, [cs:park_obs_x + si]
    sub ax, [cs:park_x]
    or ax, ax
    jns cpc_sensor_x_pos
    neg ax
cpc_sensor_x_pos:
    cmp ax, 450
    ja cpc_sensor_next

    ; closer than current min_dist?
    cmp cx, di
    jae cpc_sensor_next
    mov di, cx                      ; update min_dist

cpc_sensor_next:
    inc bx
    cmp bx, PARK_OBS_COUNT
    jb cpc_sensor_loop

    mov [cs:sensor_dist], di        ; write shared sensor_dist

    ; 4. bay occupancy check (park_in_bay = 1 if whole car is inside bay)
    ; lateral check: |park_x| <= BAY_X_TOLERANCE
    mov ax, [cs:park_x]
    or ax, ax
    jns cpc_bay_x_pos
    neg ax
cpc_bay_x_pos:
    cmp ax, BAY_X_TOLERANCE
    ja cpc_bay_no

    ; longitudinal check: BAY_Z_ENTER <= park_z <= BAY_Z_LEAVE
    mov ax, [cs:park_z]
    cmp ax, BAY_Z_ENTER
    jb cpc_bay_no
    cmp ax, BAY_Z_LEAVE
    ja cpc_bay_no

    ; car must not currently be touching an obstacle
    cmp byte [cs:park_hit], 0
    jne cpc_bay_no

    mov byte [cs:park_in_bay], 1
    jmp cpc_done

cpc_bay_no:
    mov byte [cs:park_in_bay], 0

cpc_done:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
