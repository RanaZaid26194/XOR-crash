; hud.asm - mere 6 elements
; positions follow Figure 1, NASM 0.98.39 friendly (no dot labels)
; layout of the bottom strip now (left to right):
;   pedals 9..51, speed box 58..117, indicator box 124..181, fuel box 187..250, wheel

; ---
; Element 2: score, distance and the "Time" label
; plain white text gets lost on the pale sky, so every word is drawn with a
; 1 px black outline (draw_outlined), like old arcade games
; words are drawn one by one so the gaps stay small
; (a real space in the 8x8 font is a full 8 px, too wide)
; SCORE is top left now, DIST is top right
; ---
draw_dist_score:
    pusha

    ; real numbers into the strings first (4 digits, zero padded)
    mov ax, [player_score]
    mov di, dsc_score_b
    call u16_to_4
    mov ax, [distance_m]
    mov di, dsc_dist_b
    call u16_to_4

    mov di, dsc_table
dsc_loop:
    cmp byte [game_mode], 2
    jne dsc_go
    cmp di, dsc_table + 14      ; first 2 lines are SCORE, the rest is DIST
    jae dsc_done
dsc_go:
    mov si, [di]            ; string, 0 = end of the table
    cmp si, 0
    je dsc_done
    mov ax, [di + 2]        ; x
    mov bx, [di + 4]        ; y
    mov dl, [di + 6]        ; colour
    call draw_outlined
    add di, 7
    jmp dsc_loop
dsc_done:

    ; digital countdown number sitting right above the time bar (Concept B)
    call draw_countdown_number

    popa
    ret

; ---
; draw_countdown_number: 2-digit digital countdown (Concept B)
; located above time bar at x=2..8, y=16..20 (centerline x=5)
; 3x5 digits with 1px black outline for contrast against sky
; yellow 0x0E when >= 20, flashes alert red 0x0C when < 20
; ---
draw_countdown_number:
    pusha

    ; determine color: yellow 0x0E, or blinking red 0x0C when < 20
    mov si, 0x0E                ; bright yellow
    cmp word [time_remaining], 20
    jae dcn_color_ok
    test byte [hud_last_tick], 2
    jz dcn_color_ok
    mov si, 0x0C                ; pulsing alert red
dcn_color_ok:
    mov [dcn_col], si

    ; get tens and units digits (capped at 99)
    mov ax, [time_remaining]
    cmp ax, 99
    jbe dcn_cap_ok
    mov ax, 99
dcn_cap_ok:
    mov bl, 10
    div bl                      ; al = tens, ah = units
    mov [dcn_tens], al
    mov [dcn_ones], ah

    ; 1. draw black outline at 4 neighbor offsets (x-1, x+1, y-1, y+1)
    xor si, si                  ; black 0x00

    mov al, [dcn_tens]
    mov bx, 16
    mov cx, 1
    call dcn_glyph_3x5          ; (1, 16)
    mov al, [dcn_tens]
    mov cx, 3
    call dcn_glyph_3x5          ; (3, 16)
    mov al, [dcn_tens]
    mov bx, 15
    mov cx, 2
    call dcn_glyph_3x5          ; (2, 15)
    mov al, [dcn_tens]
    mov bx, 17
    mov cx, 2
    call dcn_glyph_3x5          ; (2, 17)

    mov al, [dcn_ones]
    mov bx, 16
    mov cx, 5
    call dcn_glyph_3x5          ; (5, 16)
    mov al, [dcn_ones]
    mov cx, 7
    call dcn_glyph_3x5          ; (7, 16)
    mov al, [dcn_ones]
    mov bx, 15
    mov cx, 6
    call dcn_glyph_3x5          ; (6, 15)
    mov al, [dcn_ones]
    mov bx, 17
    mov cx, 6
    call dcn_glyph_3x5          ; (6, 17)

    ; 2. draw main digits in color at (2, 16) and (6, 16)
    mov si, [dcn_col]
    mov al, [dcn_tens]
    mov bx, 16
    mov cx, 2
    call dcn_glyph_3x5

    mov al, [dcn_ones]
    mov bx, 16
    mov cx, 6
    call dcn_glyph_3x5

    popa
    ret

; helper: draws one 3x5 digit from dcn_font table
; al = digit (0..9), cx = x, bx = y, si = color
dcn_glyph_3x5:
    pusha
    xor ah, ah
    mov di, ax
    shl di, 1
    shl di, 1
    add di, ax                  ; di = digit * 5
    add di, dcn_font
    mov bp, 5                   ; 5 rows
dcn_row_loop:
    mov dl, [cs:di]             ; 3 bits in bits 2, 1, 0
    test dl, 100b
    jz dcn_c1_skip
    mov ax, cx
    call put_pixel
dcn_c1_skip:
    test dl, 010b
    jz dcn_c2_skip
    mov ax, cx
    inc ax
    call put_pixel
dcn_c2_skip:
    test dl, 001b
    jz dcn_c3_skip
    mov ax, cx
    add ax, 2
    call put_pixel
dcn_c3_skip:
    inc di
    inc bx                      ; next row down
    dec bp
    jnz dcn_row_loop
    popa
    ret

dcn_tens db 0
dcn_ones db 0
dcn_col  dw 0

; 5 rows per digit (3 columns = bits 2, 1, 0)
dcn_font:
    db 111b, 101b, 101b, 101b, 111b ; 0
    db 010b, 110b, 010b, 010b, 111b ; 1
    db 111b, 001b, 111b, 100b, 111b ; 2
    db 111b, 001b, 111b, 001b, 111b ; 3
    db 101b, 101b, 111b, 001b, 001b ; 4
    db 111b, 100b, 111b, 001b, 111b ; 5
    db 111b, 100b, 111b, 101b, 111b ; 6
    db 111b, 001b, 010b, 010b, 010b ; 7
    db 111b, 101b, 111b, 101b, 111b ; 8
    db 111b, 101b, 111b, 001b, 111b ; 9

    popa
    ret

; one line per word: string, x, y, colour (7 bytes), ended by a 0
; SCORE is yellow top left, DIST is white top right (ends at x 318)
dsc_table: 
        dw dsc_score_a, 2, 2
        db 0x0E
        dw dsc_score_b, 46, 2
        db 0x0E
        dw dsc_dist_a, 198, 2
        db 0x0F
        dw dsc_dist_b, 232, 2
        db 0x0F
        dw dsc_dist_c, 264, 2
        db 0x0F
        dw dsc_dist_d, 274, 2
        db 0x0F
        dw dsc_dist_e, 306, 2
        db 0x0F
        dw 0

; ---
; Element 6: speedometer box
; rounded panel on rows 178 to 199, small thin 7 segment digits on the
; left (dim unlit segments behind them), km/h on the right, and a little
; led strip at the bottom that shows the speed level
; moved left to make room for the indicator buttons, now X 58 to 117
; ---
draw_speed_box:
    pusha

    call speed_to_digits        ; digits and led count from the real speed

    mov ax, 58
    mov bx, 178
    mov cx, 60
    mov dx, 22
    call draw_panel

    ; digits, 10 px apart
    mov si, spd_digits_txt
    mov ax, 62
spd_dloop:
    mov dl, [si]
    cmp dl, 0
    je spd_ddone
    sub dl, '0'
    mov bx, 181
    push dx
    mov word [bd_col], 0x14 ; unlit segments, very dim
    mov dl, 8
    call draw_big_digit
    pop dx
    mov word [bd_col], 0x0E ; lit segments, yellow
    call draw_big_digit
    add ax, 10
    inc si
    jmp spd_dloop
spd_ddone:

    ; km/h next to the digits, bottom lined up with them
    mov si, spd_unit_txt
    mov ax, 92
    mov bx, 187
    mov dx, 0x0F
    call draw_tiny_str

    ; led strip, 12 cells, lit ones follow the speed
    mov word [lc_w], 3
    mov word [lc_h], 3
    mov si, spd_cell_cols
    mov ax, 65
    mov bx, 194
    mov cx, 12
    mov dx, [spd_lit]
    call draw_cells

    popa
    ret

; ---
; Element 7: fuel gauge
; same rounded panel look as the speed box, X 187 to 250, rows 178 to 199
; tiny FUEL label on top, then E, 10 led cells (green, red when low) and F
; pulled in a bit (64 wide now) so the steering wheel still has some air
; ---
draw_fuel_bar:
    pusha

    mov ax, 187
    mov bx, 178
    mov cx, 64
    mov dx, 22
    call draw_panel

    ; "FUEL" label
    mov si, fuel_label_txt
    mov ax, 208
    mov bx, 182
    mov dx, 0x0F
    call draw_tiny_str

    ; cells, one lit cell per 10 percent of fuel (rounded up)
    mov ax, [fuel_level]
    add ax, 9
    xor dx, dx
    mov bx, 10
    div bx
    mov bp, ax              ; bp = lit cells

    mov si, fuel_cols_ok    ; green normally
    cmp word [fuel_level], 25
    jae fb_cols_set
    mov si, fuel_cols_low   ; red once it is under 25
fb_cols_set:
    mov word [lc_w], 3
    mov word [lc_h], 6
    mov ax, 200
    mov bx, 190
    mov cx, 10
    mov dx, bp
    call draw_cells

    ; "E" and "F" on both sides of the cells
    mov dx, 0x07
    mov bx, 191
    mov si, fuel_e_txt
    mov ax, 194
    call draw_tiny_str
    mov si, fuel_f_txt
    mov ax, 242
    call draw_tiny_str

    popa
    ret

; ---
; draw_parking_sensor: small and simple, top right, 20 x 15 (x 298..317, y 2..16)
; three bars above a tiny car: far = green (widest), middle = yellow, near = red (narrowest)
; they light up one by one as sensor_dist gets smaller, unlit = dim grey (0x13)
; almost touching (SENS_BEEP): the frame blinks red (bios tick, same at any speed)
; touching (sensor_dist 0): all bars and the car turn red
; ---
draw_parking_sensor:
    pusha

    ; frame colour: grey, or red on the blink phase when almost touching
    mov word [sns_bc], 0x07
    cmp word [sensor_dist], SENS_BEEP
    jae sns_frame
    test byte [hud_last_tick], 2
    jz sns_frame
    mov word [sns_bc], 0x0C
sns_frame:
    mov ax, 298
    mov bx, 2
    mov cx, 20
    mov dx, 15
    mov si, [sns_bc]
    call rounded_rect
    mov ax, 299
    mov bx, 3
    mov cx, 18
    mov dx, 13
    xor si, si
    call rounded_rect

    mov dx, 2                   ; every bar is 2 px tall

    ; far bar, green
    mov si, 0x13
    cmp word [sensor_dist], SENS_GREEN
    jae sns_far
    mov si, 0x0A
sns_far:
    cmp word [sensor_dist], 0
    jne sns_far_go
    mov si, 0x0C
sns_far_go:
    mov ax, 301
    mov bx, 5
    mov cx, 14
    call fill_rect

    ; middle bar, yellow
    mov si, 0x13
    cmp word [sensor_dist], SENS_YELLOW
    jae sns_mid
    mov si, 0x0E
sns_mid:
    cmp word [sensor_dist], 0
    jne sns_mid_go
    mov si, 0x0C
sns_mid_go:
    mov ax, 303
    mov bx, 8
    mov cx, 10
    call fill_rect

    ; near bar, red
    mov si, 0x13
    cmp word [sensor_dist], SENS_RED
    jae sns_near
    mov si, 0x0C
sns_near:
    mov ax, 305
    mov bx, 11
    mov cx, 6
    call fill_rect

    ; tiny car under the bars (white, red when touching)
    mov si, 0x0F
    cmp word [sensor_dist], 0
    jne sns_car
    mov si, 0x0C
sns_car:
    mov ax, 305
    mov bx, 14
    mov cx, 6
    call fill_rect

    popa
    ret
; ---
; draw_parking_banner: dark box at the top center with the level name
; the hyphen is blank in the big font, so two spaces are used instead
; ---
draw_parking_banner:
    pusha

    mov ax, 88
    mov bx, 1
    mov cx, 144
    mov dx, 16
    call draw_panel

    mov si, pkb_txt
    mov ax, 96
    mov bx, 5
    mov dx, 0x0E
    call draw_string

    popa
    ret

; ---
; Element 8: steering wheel, cut off by the right and bottom edges
; centre (299, 179), rim radius about 30 to 42, hub radius about 13
; copied from the reference photo: dark rim with a light arc on its upper
; left, a left spoke with two little button pads, a bottom spoke and a round
; button in the middle of the hub. every edge is hard so nothing looks blurry
; the hub is orange, it uses the hood's palette slots 0xF9 and 0xF8 from scene.asm
; no right spoke, it ran into Zaid's black side pillar
; the wheel turns with the arrow keys: straight, left about 30 degrees or right
; the rim and the hub are round so they look the same turned or not, so the
; rim carries turning marks to show the turn: 8 light marks every 45 degrees
; (the one at 12 o'clock is yellow) and the light arc, all of them turn with
; the wheel. the spokes and the two pads turn too (whl_gap)
; every pixel that is not hub or plain rim is turned back by whl_rot to find
; where it sits on a straight wheel, and the shapes are checked there
; ---
draw_steering_wheel:
    pusha

    call whl_set_angle          ; sin and cos for the turn we want right now

    mov bp, -43             ; bp = dy
whl_row:
    mov di, -43             ; di = dx
whl_col:
    mov ax, di
    imul di                 ; dx * dx
    mov cx, ax
    mov ax, bp
    imul bp                 ; dy * dy
    add ax, cx              ; ax = d

    mov si, 0x00            ; black unless said otherwise
    cmp ax, 12
    jbe whl_btn             ; little button in the middle of the hub
    cmp ax, 25
    jbe whl_plot            ; black ring round the button
    cmp ax, 169
    jbe whl_hub             ; hub body
    cmp ax, 210
    jbe whl_plot            ; hub outline, black
    cmp ax, 900
    jae whl_not_gap
    jmp whl_gap
whl_not_gap:
    cmp ax, 1740
    ja whl_next             ; outside the rim
    jmp whl_rim             ; the rim, with its turning marks and the light arc
whl_btn:
    mov si, 0x07            ; centre button, back to the original light gray
    jmp whl_plot
whl_hub:
    mov si, 0xF9            ; hub body, the hood's own orange (Zaid's draw_bonnet palette)
    cmp ax, 110
    jb whl_plot             ; inside of the hub stays bright orange
    mov si, 0xF8            ; thin darker orange edge, gives the hub some depth

whl_plot:
    mov ax, di
    add ax, 299             ; x
    cmp ax, 320
    jae whl_next            ; off screen (negative too)
    mov bx, bp
    add bx, 179             ; y
    cmp bx, 200
    jae whl_next
    call put_pixel

whl_next:
    inc di
    cmp di, 20
    jle whl_col
    inc bp
    cmp bp, 20
    jle whl_row

    popa
    ret

; ---
; whl_rot: turns the pixel (di = dx, bp = dy) back by the wheel angle
; returns ax = straight dx, bx = straight dy (where this pixel sits on a straight wheel)
; sin and cos are scaled by 256, so the shift by 8 is a divide by 256
; clobbers ax, bx, cx, dx
; ---
whl_rot:
    mov ax, di
    imul word [whl_cos]
    mov bx, ax                  ; bx = dx * cos
    mov ax, bp
    imul word [whl_sin]
    sub bx, ax                  ; dx * cos - dy * sin
    add bx, 128                 ; rounds instead of always going down
    mov cl, 8
    sar bx, cl
    mov [whl_sx], bx

    mov ax, di
    imul word [whl_sin]
    mov bx, ax                  ; bx = dx * sin
    mov ax, bp
    imul word [whl_cos]
    add bx, ax                  ; dx * sin + dy * cos
    add bx, 128
    sar bx, cl                  ; cl is still 8

    mov ax, [whl_sx]            ; ax = straight dx, bx = straight dy
    ret

; ---
; whl_rim: pixel on the rim (belongs to draw_steering_wheel)
; comes in with ax = d, di = dx, bp = dy, si = 0, always goes on to whl_plot
; the pixel is turned back to the straight wheel (whl_rot), then:
;   inner band (d 950 to 1250): turning marks, 3 px wide, every 45 degrees
;       straight up (12 o'clock) = yellow, so you can see where the top went
;       the other seven = light gray
;   middle band (d 1260 to 1482): the light arc on the upper left
;   everything else stays black
; ---
whl_rim:
    mov [whl_d], ax
    call whl_rot                ; ax = straight dx, bx = straight dy

    cmp word [whl_d], 1250
    ja whl_rim_mid
    cmp word [whl_d], 950
    jb whl_plot                 ; too close to the hub gap, plain black

    mov cx, ax
    cmp cx, 0
    jge wr_ax
    neg cx                      ; cx = |straight dx|
wr_ax:
    mov dx, bx
    cmp dx, 0
    jge wr_ay
    neg dx                      ; dx = |straight dy|
wr_ay:
    cmp cx, 1
    jbe whl_mark_v              ; vertical mark, up or down
    cmp dx, 1
    jbe whl_mark                ; horizontal mark, left or right
    sub cx, dx                  ; diagonal: |dx| and |dy| about the same
    cmp cx, 0
    jge wr_diff
    neg cx
wr_diff:
    cmp cx, 1
    jbe whl_mark
    jmp whl_plot                ; plain black rim

whl_mark_v:
    cmp bx, 0
    jge whl_mark                ; down, normal mark
    mov si, 0x0E                ; up, yellow marker
    jmp whl_plot
whl_mark:
    mov si, 0x07
    jmp whl_plot

whl_rim_mid:
    cmp word [whl_d], 1260
    jb whl_plot
    cmp word [whl_d], 1482
    ja whl_plot                 ; outer black edge of the rim

; ---
; the light arc on the upper left of the rim, now turned with the wheel
; ax = straight dx, bx = straight dy
; only pixels with dx and dy both negative count, and the slope |dy| / |dx|
; has to be between about 7/8 and 4, so it sits between 10 and 12 o'clock
; ---
    cmp ax, 0
    jge whl_plot
    cmp bx, 0
    jge whl_plot
    mov cx, ax
    neg cx                      ; cx = |dx|
    mov dx, bx
    neg dx                      ; dx = |dy|
    mov ax, cx
    shl ax, 1
    shl ax, 1                   ; ax = 4 * |dx|
    cmp dx, ax
    ja whl_plot                 ; too steep, that is up near the top
    mov ax, dx
    shl ax, 1
    shl ax, 1
    shl ax, 1                   ; ax = 8 * |dy|
    mov bx, cx
    shl bx, 1
    shl bx, 1
    shl bx, 1
    sub bx, cx                  ; bx = 7 * |dx|
    cmp ax, bx
    jb whl_plot                 ; too flat, that is down by the left side
    cmp word [whl_d], 1332
    jb whl_arc_dim
    cmp word [whl_d], 1406
    jbe whl_arc_lit
whl_arc_dim:
    mov si, 0x08                ; soft gray on the two outer pixel rows
    jmp whl_plot
whl_arc_lit:
    mov si, 0x07                ; bright centre line
    jmp whl_plot

; ---
; whl_gap: pixel between the hub and the rim (belongs to draw_steering_wheel)
; di = dx, bp = dy from the wheel centre, goes back to whl_plot or whl_next
; the pixel is turned back by the wheel angle (whl_rot) to find where it sits on a
; straight wheel, then the spoke and pad boxes are checked there (all in dx, dy now):
;   left spoke  dx up to -9, dy -4 to 3     bottom spoke  dx -5 to 5, dy from 7
;   pads        dx -24 to -22 and -19 to -17, dy -2 to 1
; the spokes are a lighter gray now (0x18) so you can see them turn
; ---
whl_gap:
    call whl_rot                ; ax = straight dx, bx = straight dy

    ; pads first, they sit on top of the spoke
    cmp bx, -2
    jl whl_spoke_l
    cmp bx, 1
    jg whl_spoke_l
    cmp ax, -24
    jl whl_spoke_l
    cmp ax, -22
    jle whl_pad
    cmp ax, -19
    jl whl_spoke_l
    cmp ax, -17
    jg whl_spoke_l
whl_pad:
    mov si, 0x07
    jmp whl_plot

whl_spoke_l:
    cmp bx, -4
    jl whl_spoke_b
    cmp bx, 3
    jg whl_spoke_b
    cmp ax, -9
    jg whl_spoke_b
    mov si, 0x18
    jmp whl_plot

whl_spoke_b:
    cmp bx, 7
    jl whl_next
    cmp ax, -5
    jl whl_next
    cmp ax, 5
    jg whl_next
    mov si, 0x18
    jmp whl_plot

; ---
; whl_set_angle: picks sin and cos for whl_turn (0 straight, 1 left, 2 right)
; about 30 degrees, so sin = 128 and cos = 222 (the real values times 256)
; a left turn is the wheel going anticlockwise, right is the same with sin flipped
; ---
whl_set_angle:
    push ax
    mov word [whl_cos], 256     ; straight
    mov word [whl_sin], 0
    mov al, [whl_turn]
    cmp al, 0
    je wsa_done
    mov word [whl_cos], 222
    mov word [whl_sin], 128     ; left
    cmp al, 1
    je wsa_done
    mov word [whl_sin], -128    ; right
wsa_done:
    pop ax
    ret

; ---
; Element 10: gear box indicator (Dr. Driving Bonus 1)
; located at bottom-left (x=10, y=139, w=17, h=22), directly above brake pedal
; shows [D] (Drive) on top and [R] (Reverse) below, driven by reverse_flag (0 = D, 1 = R)
; active gear lights up with an illuminated colored badge; inactive gear is dim
; ---
draw_gear_box:
    ; only display gear box in parking mode (game_mode = 2)
    cmp byte [game_mode], 2
    je gb_run
    ret
gb_run:
    pusha

    ; 1. outer bezel & dark cavity (matches the other dashboard panels)
    mov ax, 10
    mov bx, 139
    mov cx, 17
    mov dx, 22
    call draw_panel

    ; 2. center separator groove between D and R slots
    mov ax, 11
    mov bx, 149
    mov cx, 15
    mov dx, 1
    mov si, 0x16                ; dark cockpit gray divider
    call fill_rect

    ; 3. check reverse_flag (0 = Drive, 1 = Reverse)
    cmp byte [reverse_flag], 0
    jne gb_reverse

gb_drive:
    ; --- D is ACTIVE, R is INACTIVE ---
    ; D active pill background (emerald green)
    mov ax, 12
    mov bx, 141
    mov cx, 13
    mov dx, 8
    mov si, 0x02                ; dark green badge background
    call fill_rect

    ; D letter in bright white
    mov si, gear_d_str
    mov ax, 14
    mov bx, 141
    mov dx, 0x0F                ; illuminated white on green badge
    call draw_string

    ; R letter in dim gray (no background pill)
    mov si, gear_r_str
    mov ax, 14
    mov bx, 151
    mov dx, 0x15                ; dim inactive gray
    call draw_string
    jmp gb_done

gb_reverse:
    ; --- R is ACTIVE, D is INACTIVE ---
    ; D letter in dim gray
    mov si, gear_d_str
    mov ax, 14
    mov bx, 141
    mov dx, 0x15                ; dim inactive gray
    call draw_string

    ; R active pill background (alert red)
    mov ax, 12
    mov bx, 151
    mov cx, 13
    mov dx, 8
    mov si, 0x28                ; dark red badge background
    call fill_rect

    ; R letter in bright white
    mov si, gear_r_str
    mov ax, 14
    mov bx, 151
    mov dx, 0x0F                ; illuminated white on red badge
    call draw_string

gb_done:
    popa
    ret

gear_d_str: db "D", 0
gear_r_str: db "R", 0

; ---
; Element 9: accelerator and brake pedals, bottom left
; both are plain grippy rubber pads, no text on them. the accelerator is
; the big one on the right, the brake is the smaller one next to it
; they float 6 px above the bottom edge now (pd_y + pd_h = 194), so the
; bottom corners are rounded and outlined like the top ones
; a pressed pedal slides down into its slot, up to PED_DEPTH (input.asm) px, and a dark
; gap opens where it was, so it looks like it goes deeper. the colours do not change
; pedal_acc_pos and pedal_brk_pos (input.asm) glide from 0 to PED_DEPTH and back
; a little each frame, so the press and the release are smooth
; ---
draw_pedals:
    ; brake first, small and on the far left
    mov al, [pedal_brk_pos]
    xor ah, ah
    mov [pd_press], ax
    mov word [pd_x], 9
    mov word [pd_y], 164
    mov word [pd_w], 18
    mov word [pd_h], 30
    mov word [pd_pitch], 5
    call draw_pedal

    ; accelerator, taller and wider
    mov al, [pedal_acc_pos]
    xor ah, ah
    mov [pd_press], ax
    mov word [pd_x], 30
    mov word [pd_y], 146
    mov word [pd_w], 22
    mov word [pd_h], 48
    mov word [pd_pitch], 4
    call draw_pedal
    ret

; ---
; draw_pedal: one pedal, size and spot come from pd_x, pd_y, pd_w, pd_h
; pd_pitch = rows between two grip ribs
; pd_y + pd_h = 194, that leaves 6 px of free space under each pedal
; ---
draw_pedal:
    pusha

    cmp word [pd_press], 0
    je pd_up1
    mov ax, [pd_x]              ; dark gap where the pedal was, drawn first so the pedal covers its end
    add ax, 2
    mov bx, [pd_y]
    inc bx
    mov cx, [pd_w]
    sub cx, 4
    mov dx, [pd_press]
    inc dx
    xor si, si
    call fill_rect
    mov ax, [pd_press]
    add [pd_y], ax              ; the pedal goes down by how far it is pressed
pd_up1:

    ; outline and body are rounded rects, everything else plain rects
    mov word [ped_fn], rounded_rect
    mov bp, ped_rrects
    call ped_rects
    mov word [ped_fn], fill_rect
    mov bp, ped_frects
    call ped_rects

    ; grip ribs, a dark groove with a lit lip right under it
    mov bp, [pd_y]
    add bp, 6               ; bp = row of the next groove
pd_rib:
    mov ax, [pd_y]
    add ax, [pd_h]
    sub ax, 6               ; last groove row, keeps the rib clear of the bottom outline
    cmp bp, ax
    ja pd_rib_done
    mov ax, [pd_x]
    add ax, 4
    mov bx, bp
    mov cx, [pd_w]
    sub cx, 8
    mov dx, 1
    mov si, 0x12
    call fill_rect
    mov ax, [pd_x]
    add ax, 4
    mov bx, bp
    inc bx
    mov cx, [pd_w]
    sub cx, 8
    mov dx, 1
    mov si, 0x1A
    call fill_rect
    add bp, [pd_pitch]
    jmp pd_rib
pd_rib_done:

    mov ax, [pd_press]
    sub [pd_y], ax              ; back to the normal spot

    popa
    ret

; ---
; ped_rects: draw a table of rects relative to the pedal (pd_x, pd_y, pd_w, pd_h)
; BP = table, [ped_fn] = rounded_rect or fill_rect, ended by 0xFFFF
; 5 words per rect: x, y, w, h, colour
;   x, y: 0 or more counts from the pedal's left and top edge,
;         less than 0 counts back from its right and bottom edge
;   w, h: more than 0 is the size itself, 0 or less is the pedal's width
;         or height plus that (so 0 = as big as the pedal, -6 = 6 smaller)
; ---
ped_rects:
    pusha

pdr_loop:
    mov ax, [bp]
    cmp ax, 0xFFFF
    je pdr_done
    cmp ax, 0
    jge pdr_x
    add ax, [pd_w]
pdr_x:
    add ax, [pd_x]
    mov bx, [bp + 2]
    cmp bx, 0
    jge pdr_y
    add bx, [pd_h]
pdr_y:
    add bx, [pd_y]
    mov cx, [bp + 4]
    cmp cx, 0
    jg pdr_w
    add cx, [pd_w]
pdr_w:
    mov dx, [bp + 6]
    cmp dx, 0
    jg pdr_h
    add dx, [pd_h]
pdr_h:
    mov si, [bp + 8]
    call word [ped_fn]
    add bp, 10
    jmp pdr_loop
pdr_done:

    popa
    ret

ped_rrects:
        dw 0, 0, 0, 0, 0x00          ; black outline, all four corners cut
        dw 1, 1, -2, -2, 0x17        ; rubber body, one px in on every side
        dw 0xFFFF
ped_frects:
        dw 3, 2, -6, 1, 0x1C         ; glint along the top
        dw 1, 3, 1, -6, 0x1B         ; light on the left side, two columns
        dw 2, 3, 1, -6, 0x19
        dw -3, 3, 1, -6, 0x14        ; shade on the right side, two columns
        dw -2, 3, 1, -6, 0x12
        dw 0xFFFF

; ---
; Element 10: indicator buttons (left, hazard, right)
; all three symbols sit in one shared box. they are the buttons and the
; lights in one, so there is no second set of lamps. unlit = mid coloured
; symbol, lit = lighter symbol
; ind_state says what is on: bit 0 left, bit 1 right, bit 2 hazard
; hazard on lights both arrows as well, like a real car
; update_indicators (below) sets it every frame: the side blinks for a moment after a
; lane change, and the hazard blinks while the car is in a crash
; ---
draw_indicators:
    pusha

    ; one shared box for all three, same look as the speed and fuel boxes
    mov ax, 124
    mov bx, 178
    mov cx, 58
    mov dx, 22
    call draw_panel

    mov byte [ind_n], 3
    mov si, ind_table
ind_next:
    mov ax, [si]            ; x
    mov di, [si + 2]        ; bitmap
    mov dl, [si + 4]        ; the state bit this button owns
    mov cl, [si + 5]        ; lit colour
    mov ch, [si + 6]        ; unlit colour
    mov bx, 181             ; symbol cell top, symbols end up centred in the box
    call draw_ind_button
    add si, 7
    dec byte [ind_n]
    jnz ind_next

    popa
    ret

; ---
; draw_ind_button: one symbol, centred in a 16 x 16 cell
; AX = x, BX = y, DI = bitmap, DL = its state bit, CL = lit colour, CH = unlit colour
; ---
draw_ind_button:
    pusha

    ; is this one on? hazard drags both arrows along
    mov dh, [ind_state]
    test dh, 4
    jz ib_nohaz
    or dh, 3
ib_nohaz:
    and dh, dl
    mov dl, ch              ; off: unlit colour
    jz ib_pick
    mov dl, cl              ; on: lit colour
ib_pick:
    ; centre the symbol inside its cell
    mov cl, 16
    sub cl, [di + 1]
    shr cl, 1
    xor ch, ch
    add ax, cx              ; x + (16 - width) / 2
    mov cl, 16
    sub cl, [di]
    shr cl, 1
    add bx, cx              ; y + (16 - rows) / 2
    call draw_bitmap

    popa
    ret

; ---
; draw_bitmap: small 1 colour picture, up to 16 px wide
; DI = data (db rows, db width, then one dw per row, leftmost dot is bit 15)
; AX = x, BX = y, DL = colour
; ---
draw_bitmap:
    pusha

    xor dh, dh
    mov si, dx              ; put_pixel wants the colour in si
    xor ch, ch
    mov cl, [di]
    mov bp, cx              ; bp = rows left
    add di, 2               ; skip the rows and width bytes
bm_row:
    mov dx, [di]
    mov cx, 16
    push ax                 ; remember where the row starts
bm_col:
    shl dx, 1
    jnc bm_skip
    call put_pixel
bm_skip:
    inc ax
    loop bm_col
    pop ax
    inc bx
    add di, 2
    dec bp
    jnz bm_row

    popa
    ret

; ---
; aa_blend: darken a palette colour by some quarters
; AL = colour index, CL = how many quarters of black (1 to 3)
; returns AL = index of the darkened colour
; the first time a (colour, quarters) pair shows up, it reads the colour from the
; dac, darkens it and writes it into the next free entry (0x80 up to 0xDF)
; later pairs reuse the same entry through aa_map
; ---
aa_blend:
    push bx
    push cx
    push dx
    push si

    mov bl, al              ; bl = background colour
    cmp al, 0
    je aa_done              ; black stays black

    mov dh, cl
    dec dh
    mov dl, bl
    mov si, dx              ; si = (quarters - 1) * 256 + colour
    mov al, [aa_map + si]
    cmp al, 0
    jne aa_done             ; already made

    mov al, [aa_next]
    cmp al, 0xE0
    jae aa_full
    inc byte [aa_next]
    mov [aa_map + si], al
    mov bh, al              ; bh = the new index

    mov ch, 4
    sub ch, cl              ; ch = how much of the colour is kept, in quarters
    mov dx, 0x03C7          ; dac read index port
    mov al, bl
    out dx, al
    mov dx, 0x03C9
    mov si, aa_rgb
    mov cl, 3
aa_read:
    in al, dx
    mul ch
    shr ax, 1
    shr ax, 1
    mov [si], al
    inc si
    dec cl
    jnz aa_read

    mov dx, 0x03C8          ; dac write index port
    mov al, bh
    out dx, al
    inc dx
    mov si, aa_rgb
    mov cl, 3
aa_write:
    mov al, [si]
    out dx, al
    inc si
    dec cl
    jnz aa_write
    mov al, bh
    jmp aa_done

aa_full:
    xor al, al              ; no free entries left, just use black

aa_done:
    pop si
    pop dx
    pop cx
    pop bx
    ret

; ---
; rounded_rect: filled rect with the corners cut a bit
; AX = x, BX = y, CX = width, DX = height, SI = colour
; stacks 3 rects, each one a bit wider than the last (rr_tab says how much
; each one is pulled in on x, on y, in width and in height)
; ---
rounded_rect:
    pusha

    mov [rr_x], ax
    mov [rr_y], bx
    mov [rr_w], cx
    mov [rr_h], dx
    mov [rr_c], si

    mov di, rr_tab
rr_loop:
    mov ax, [rr_x]
    add ax, [di]
    mov bx, [rr_y]
    add bx, [di + 2]
    mov cx, [rr_w]
    sub cx, [di + 4]
    mov dx, [rr_h]
    sub dx, [di + 6]
    mov si, [rr_c]
    push di                 ; fill_rect might use di, keep our pointer safe
    call fill_rect
    pop di
    add di, 8
    cmp di, rr_tab + 24
    jb rr_loop

    popa
    ret

; x in, y in, width less, height less
rr_tab dw 2, 0, 4, 0            ; inset 2, full height
       dw 1, 1, 2, 2            ; inset 1, one row in
       dw 0, 2, 0, 4            ; full width, two rows in

; ---
; draw_big_digit: one 7 segment digit, 7 x 11 px, 1 px strokes, colour in bd_col
; AX = x, BX = y, DL = digit 0 to 9
; segment bits: a=1 b=2 c=4 d=8 e=16 f=32 g=64
; ---
draw_big_digit:
    pusha

    mov [bd_x], ax
    mov [bd_y], bx
    mov byte [bd_cnt], 7

    xor dh, dh
    mov si, dx
    mov al, [bd_masks + si]
    xor ah, ah
    mov bp, ax              ; bp = which segments are on
    mov di, bd_segs

bd_loop:
    test bp, 1
    jz bd_skip
    xor ah, ah
    mov al, [di]
    add ax, [bd_x]          ; seg x
    xor bh, bh
    mov bl, [di + 1]
    add bx, [bd_y]          ; seg y
    xor ch, ch
    mov cl, [di + 2]        ; seg width
    xor dh, dh
    mov dl, [di + 3]        ; seg height
    mov si, [bd_col]
    call fill_rect
bd_skip:
    add di, 4
    shr bp, 1
    dec byte [bd_cnt]
    jnz bd_loop

    popa
    ret

; ---
; draw_tiny_glyph: 5 rows, up to 5 columns, 1 px per dot
; DI = glyph data (5 bytes, leftmost dot is bit 7)
; AX = x, BX = y, DX = colour
; ---
draw_tiny_glyph:
    pusha

    mov si, dx              ; put_pixel wants the colour in si
    mov ch, 5
tg_row:
    mov dl, [di]
    mov cl, 5
    push ax                 ; remember where the row starts
tg_col:
    shl dl, 1
    jnc tg_skip
    call put_pixel
tg_skip:
    inc ax
    dec cl
    jnz tg_col
    pop ax
    inc bx
    inc di
    dec ch
    jnz tg_row

    popa
    ret

; ---
; draw_tiny_str: string of tiny letters, 6 px per letter
; SI = zero terminated string (only letters from tg_keys)
; AX = x, BX = y, DX = colour
; ---
draw_tiny_str:
    pusha

tstr_next:
    mov cl, [si]
    cmp cl, 0
    je tstr_done
    mov di, tg_keys
tstr_find:
    cmp cl, [di]
    je tstr_found
    inc di
    jmp tstr_find
tstr_found:
    sub di, tg_keys         ; index of the letter
    mov cx, di
    shl di, 1
    shl di, 1
    add di, cx              ; index * 5
    add di, tg_font
    call draw_tiny_glyph
    add ax, 6
    inc si
    jmp tstr_next

tstr_done:
    popa
    ret

; ---
; draw_cells: a row of led cells, 1 px apart
; AX = x, BX = y, CX = how many cells, DX = how many are lit
; SI = one colour byte per cell, lc_w and lc_h = cell size
; unlit cells are dim gray
; ---
draw_cells:
    pusha

    mov [lc_n], cx
    mov bp, dx              ; bp counts the lit cells down
    mov di, si              ; di walks the colour table
lc_loop:
    mov si, 0x13            ; dim by default
    cmp bp, 0
    je lc_draw
    dec bp
    mov cl, [di]
    xor ch, ch
    mov si, cx              ; lit colour from the table
lc_draw:
    mov cx, [lc_w]
    mov dx, [lc_h]
    call fill_rect
    add ax, [lc_w]
    inc ax
    inc di
    dec word [lc_n]
    jnz lc_loop

    popa
    ret

; ---
; draw_outlined: draw_string with a black outline around it
; SI = string, AX = x, BX = y, DL = colour
; draw_tiny_outlined: the same for the tiny font (draw_tiny_str)
; SI = string, AX = x, BX = y, DX = colour
; first the string goes down black at the 8 neighbouring spots,
; then the real colour goes on top
; ---
draw_tiny_outlined:
    mov word [ol_fn], draw_tiny_str
    jmp ol_start
draw_outlined:
    mov word [ol_fn], draw_string
ol_start:
    pusha

    mov [ol_x], ax
    mov [ol_y], bx
    mov [ol_c], dx
    mov [ol_s], si          ; reload si before each call, just to be safe
    mov di, ol_offs
    mov cx, 8
ol_loop:
    mov al, [di + 1]
    cbw
    add ax, [ol_y]
    mov bx, ax
    mov al, [di]
    cbw
    add ax, [ol_x]
    xor dx, dx              ; black
    mov si, [ol_s]
    call word [ol_fn]
    add di, 2
    loop ol_loop

    mov ax, [ol_x]
    mov bx, [ol_y]
    mov dx, [ol_c]
    mov si, [ol_s]
    call word [ol_fn]

    popa
    ret

; ---
; draw_panel: gray border with a black inside (speed, fuel and indicator box)
; AX = x, BX = y, CX = width, DX = height
; ---
draw_panel:
    pusha

    mov si, 0x07
    call rounded_rect
    inc ax
    inc bx
    sub cx, 2
    sub dx, 2
    mov si, 0x00
    call rounded_rect

    popa
    ret

; ---
; draw_rects: a list of fill_rect calls from a table (same idea as Zaid's
; traffic and bonnet tables). BP = table, 5 words per rect (x, y, w, h, colour),
; ended by 0xFFFF
; ---
draw_rects:
    pusha

dr_loop:
    mov ax, [bp]
    cmp ax, 0xFFFF
    je dr_done
    mov bx, [bp + 2]
    mov cx, [bp + 4]
    mov dx, [bp + 6]
    mov si, [bp + 8]
    call fill_rect
    add bp, 10
    jmp dr_loop
dr_done:

    popa
    ret

; ---
; live hud numbers (Part 2)
; the pace is measured with the bios clock (18.2 ticks a second), not with frames,
; so it feels the same whether dosbox runs the game fast or slow
; time: one percent every TIME_TICKS ticks (about 1 second)
; fuel: speed times the ticks that went by is added up, each time it passes fuel_cost
; one percent is gone. fuel_cost lives in pickup.asm, it grows when you keep picking up cans
; ---
TIME_TICKS      equ 18

; distance: speed * ticks is added up in dist_acc, each time it passes DIST_COST
; one meter is covered. 1000 m take about 75 s at 78 km/h (78 * 1365 ticks / 1000)
; score: SCORE_PER_M points for every meter (the crash penalty lives in scene.asm)
SENS_GREEN      equ 3200        ; parking sensor: sensor_dist under this lights the far arc (green)
SENS_YELLOW     equ 1500        ; under this the middle arc lights too (yellow)
SENS_RED        equ 600         ; under this the near arc lights too (red)
SENS_BEEP       equ 250         ; under this the frame blinks red (almost touching)
DIST_COST       equ 106
DIST_GOAL       equ 1000
SCORE_PER_M     equ 2
PARK_START_SCORE equ 500        ; parking starts with this score, every crash costs 50 (scene.asm)
PARK_BONUS      equ 200        ; points for parking in the bay (time and fuel left are added)

; ---
; update_hud_state: once per frame, called from the game loop
; works out hud_dt (ticks since the last frame, pickup.asm uses it too),
; then drains the time and the fuel while the round is on
; ---
update_hud_state:
    push ax
    push bx
    push dx
    push es

    ; ticks since the last frame, low word of the bios tick counter is enough
    mov ax, 0x0040
    mov es, ax
    mov ax, [es:0x006C]
    mov bx, ax
    sub ax, [hud_last_tick]
    mov [hud_last_tick], bx
    cmp ax, 4
    jbe uh_dt_ok
    mov ax, 4                   ; first frame or a long stall, don't dump it all at once
uh_dt_ok:
    mov [hud_dt], ax

    call update_indicators

    ; one heart per new crash, only on the rising edge of collision_flag
    cmp byte [game_mode], 1
    jne uh_nohit
    mov al, [collision_flag]
    cmp al, [hit_prev]
    mov [hit_prev], al
    jbe uh_nohit                ; still the same crash (or no crash), no new life lost
    cmp byte [game_state], 0
    jne uh_nohit
    call lose_life              ; at 0 hearts this sets game_state 2, draw_banner shows GAME OVER
uh_nohit:

    cmp byte [game_state], 0
    je uh_active_game
    jmp uh_done
uh_active_game:

    ; time
    mov ax, [hud_dt]
    add [time_tick], ax
uh_time_loop:
    cmp word [time_tick], TIME_TICKS
    jb uh_fuel
    sub word [time_tick], TIME_TICKS
    cmp word [time_remaining], 0
    je uh_time_loop
    dec word [time_remaining]
    jmp uh_time_loop

uh_fuel:
    ; fuel only goes when the car is moving, speed 0 adds nothing
    mov ax, [player_speed]
    mul word [hud_dt]
    add [fuel_acc], ax
uh_fuel_loop:
    mov ax, [fuel_cost]
    cmp [fuel_acc], ax
    jb uh_dist
    sub [fuel_acc], ax
    cmp word [fuel_level], 0
    je uh_fuel_loop
    dec word [fuel_level]
    jmp uh_fuel_loop

uh_dist:
    cmp byte [game_mode], 2     ; parking has no distance, score or 1000 m goal
    jne uh_dist_hw
    jmp uh_park_check
uh_dist_hw:
    ; distance, same idea as the fuel: speed times ticks, one meter per DIST_COST
    mov ax, [player_speed]
    mul word [hud_dt]
    add [dist_acc], ax
uh_dist_loop:
    cmp word [dist_acc], DIST_COST
    jb uh_check_end
    sub word [dist_acc], DIST_COST
    cmp word [distance_m], DIST_GOAL
    jae uh_dist_loop            ; goal reached, stop counting (just eat the rest)
    inc word [distance_m]
    add word [player_score], SCORE_PER_M
    jmp uh_dist_loop

uh_check_end:
    ; victory first, so reaching 1000 m on the last drop of fuel still wins
    cmp word [distance_m], DIST_GOAL
    jb uh_check_over
    mov byte [game_state], 1
    jmp uh_stop

uh_park_check:
    ; parking success first, so parking on the last drop of fuel or the last second still wins
    ; stopped, whole car in the bay and not touching anything = parked (game_state 3)
    cmp word [player_speed], 0
    jne uh_check_over
    cmp byte [park_in_bay], 0
    je uh_check_over
    cmp byte [park_hit], 0
    jne uh_check_over
    mov byte [game_state], 3
    ; bonus for parking: a fixed part plus 2 points for every percent of time and fuel left
    mov ax, [time_remaining]
    add ax, [fuel_level]
    add ax, ax
    add ax, PARK_BONUS
    add [player_score], ax
    jmp uh_stop
uh_check_over:
    cmp word [fuel_level], 0
    je uh_over
    cmp word [time_remaining], 0
    jne uh_done
uh_over:
    mov byte [game_state], 2
uh_stop:
    mov word [player_speed], 0  ; road, traffic and cans stand still (they all run on speed)

uh_done:
    pop es
    pop dx
    pop bx
    pop ax
    ret

; ---
; u16_to_4: number into 4 ascii digits, zero padded (9999 is the most it shows)
; AX = value, DI = 4 byte buffer
; ---
u16_to_4:
    pusha

    cmp ax, 9999
    jbe un_ok
    mov ax, 9999
un_ok:
    mov bx, 10
    mov cx, 4
    add di, 3                   ; fill from the last digit backwards
un_loop:
    xor dx, dx
    div bx
    add dl, '0'
    mov [di], dl
    dec di
    loop un_loop

    popa
    ret

; ---
; speed_to_digits: player_speed into 3 ascii digits inside spd_digits_txt
; also sets spd_lit, the number of led cells to light (one per 10 km/h, 0 to 12)
; ---
speed_to_digits:
    push ax
    push bx
    push dx

    mov ax, [player_speed]
    xor dx, dx
    mov bx, 10
    div bx                      ; ax = speed / 10, dx = ones digit
    mov [spd_lit], ax
    add dl, '0'
    mov [spd_digits_txt + 2], dl

    xor dx, dx
    div bx                      ; ax = hundreds, dx = tens digit
    add dl, '0'
    mov [spd_digits_txt + 1], dl
    add al, '0'
    mov [spd_digits_txt], al

    pop dx
    pop bx
    pop ax
    ret

; ---
; draw_time_fill: the real time bar fill, called right after Zaid's draw_time_bar
; his routine paints a fixed fill, so the cavity is wiped first and the fill is
; drawn again from the bottom, as tall as time_remaining says (117 rows = 100)
; sleek 2-pixel column inside rounded capsule frame (x=4..5, y=27..143)
; ---
draw_time_fill:
    pusha

    ; wipe the 2-pixel empty cavity (rows 27..143)
    mov ax, 4
    mov bx, 27
    mov cx, 2
    mov dx, 117
    mov si, 0x14                ; empty cavity colour
    call fill_rect

    mov ax, [time_remaining]
    cmp ax, 100
    jbe tf_ok
    mov ax, 100
tf_ok:
    mov bx, 117
    mul bx                      ; time * 117
    mov bx, 100
    xor dx, dx
    div bx                      ; ax = bar height in rows
    cmp ax, 0
    je tf_done
    mov bp, ax                  ; bp = height
    mov di, 144
    sub di, bp                  ; di = top row of the fill

    ; red body (2px wide at x=4..5)
    mov ax, 4
    mov bx, di
    mov cx, 2
    mov dx, bp
    mov si, 0x28                ; red body
    call fill_rect

    ; left shine (glossy highlight on left column)
    mov ax, 4
    mov bx, di
    mov cx, 1
    mov dx, bp
    mov si, 0x40                ; left shine
    call fill_rect

    ; top white glint across the meniscus (x=4..5, row di)
    mov ax, 4
    mov bx, di
    mov cx, 2
    mov dx, 1
    mov si, 0x0F                ; white glint on top
    call fill_rect

tf_done:
    popa
    ret

; ---
; draw_banner: end of round box in the middle of the screen, drawn last in the frame
; game_state 1 = VICTORY (green border), 2 = GAME OVER (red border), 3 = PARKED (green border),
; 0 = nothing
; box x 70..249, y 48..123: 3 px border, black inside
; title, then SCORE with the final score, then ESC TO MENU
; ---
draw_banner:
    cmp byte [game_state], 0
    jne bn_active
    jmp bn_ret
bn_active:
    pusha

    mov word [bn_title], bn_victory_txt
    mov word [bn_tx], 132
    mov word [bn_col], 0x0A     ; green
    cmp byte [game_state], 1
    je bn_draw
    mov word [bn_title], bn_parked_txt
    mov word [bn_tx], 136
    cmp byte [game_state], 3    ; parked is green as well
    je bn_draw
    mov word [bn_title], bn_over_txt
    mov word [bn_tx], 124
    mov word [bn_col], 0x0C     ; red

bn_draw:
    ; border, then the black inside on top of it
    mov ax, 70
    mov bx, 48
    mov cx, 180
    mov dx, 76
    mov si, [bn_col]
    call fill_rect
    mov ax, 73
    mov bx, 51
    mov cx, 174
    mov dx, 70
    xor si, si
    call fill_rect

    ; title
    mov si, [bn_title]
    mov ax, [bn_tx]
    mov bx, 60
    mov dx, [bn_col]
    call draw_string

    ; SCORE and the final score
    mov si, bn_score_lbl
    mov ax, 120
    mov bx, 84
    mov dx, 0x0E
    call draw_string
    mov ax, [player_score]
    mov di, bn_score_txt
    call u16_to_4
    mov si, bn_score_txt
    mov ax, 168
    mov bx, 84
    mov dx, 0x0E
    call draw_string

    ; only esc works now, it goes back to the menu
    mov si, bn_key_txt
    mov ax, 116
    mov bx, 104
    mov dx, 0x0F
    call draw_string

    popa
bn_ret:
    ret

; ---
; update_indicators: once per frame (called from update_hud_state), sets ind_state
; - lane change: the arrow of that side blinks for IND_TICKS bios ticks (about 1.5 s)
; - crash (collision_flag): hazard blinks, hazard also lights both arrows
; - round over: everything off
; blink speed comes from the bios tick counter, so it is the same at any frame rate
; ---
IND_TICKS       equ 28

update_indicators:
    push ax
    push bx

    cmp byte [game_state], 0
    jne ui_off

    ; did the lane change since the last frame?
    mov al, [player_lane]
    cmp al, [ind_prev_lane]
    je ui_timer
    mov bl, 1                   ; went to a lower lane number = left
    jb ui_set_side
    mov bl, 2                   ; right
ui_set_side:
    mov [ind_side], bl
    mov word [ind_timer], IND_TICKS
    mov [ind_prev_lane], al

ui_timer:
    mov ax, [hud_dt]
    cmp [ind_timer], ax
    ja ui_count
    mov word [ind_timer], 0
    jmp ui_pick
ui_count:
    sub [ind_timer], ax

ui_pick:
    xor bl, bl                  ; wanted bits, 0 = nothing
    cmp word [ind_timer], 0
    je ui_crash
    mov bl, [ind_side]
ui_crash:
    cmp byte [collision_flag], 0
    je ui_blink
    mov bl, 4                   ; hazard

ui_blink:
    mov ax, [hud_last_tick]
    test al, 8                  ; on for 8 ticks, off for 8 ticks
    jnz ui_store
    xor bl, bl
ui_store:
    mov [ind_state], bl
    jmp ui_done

ui_off:
    mov byte [ind_state], 0
    mov word [ind_timer], 0
    mov al, [player_lane]
    mov [ind_prev_lane], al

ui_done:
    pop bx
    pop ax
    ret

; ---
; reset_hud_state: puts every hud and rules variable back to its start value
; reset_level (main.asm) calls it each time a level starts, so nothing from the
; last round is left over (score, fuel, time, distance, pedals, indicators, fuel cans)
; ---
reset_hud_state:
    push ax
    push es

    mov word [fuel_level], 100
    mov word [time_remaining], 100
    mov word [player_score], 0
    cmp byte [game_mode], 2
    jne rhs_score_set
    mov word [player_score], PARK_START_SCORE   ; parking starts with points, crashes take them away
rhs_score_set:
    mov word [distance_m], 0
    mov byte [game_state], 0
    mov byte [player_lives], START_LIVES
    mov byte [reverse_flag], 0
    mov byte [hit_prev], 0

    ; the little counters that add up between frames
    mov word [fuel_acc], 0
    mov word [time_tick], 0
    mov word [dist_acc], 0
    mov word [hud_dt], 0

    ; start the tick clock from now, or the first frame sees a huge gap
    mov ax, 0x0040
    mov es, ax
    mov ax, [es:0x006C]
    mov [hud_last_tick], ax

    mov word [fuel_cost], FP_COST_0

    ; pedals
    mov byte [pedal_acc], 0
    mov byte [pedal_brk], 0
    mov byte [pedal_acc_pos], 0
    mov byte [pedal_brk_pos], 0

    ; steering wheel back to straight
    mov byte [whl_key], 0
    mov byte [whl_hold], 0
    mov byte [whl_turn], 0

    ; indicators, the car starts in the middle lane
    mov byte [ind_state], 0
    mov word [ind_timer], 0
    mov byte [ind_side], 0
    mov byte [ind_prev_lane], 1

    ; fuel cans
    mov byte [fp_active], 0
    mov word [fp_wait], FP_WAIT_FIRST
    mov byte [fp_idx], 0
    mov byte [fp_streak], 0
    mov byte [fp_flash], 0

    pop es
    pop ax
    ret

; ---
; lose_life: called on every crash (highway and parking)
; one life gone, at zero the round is over, same game over as running out of fuel
; touches no registers so the crash code that calls it doesn't care
; ---
lose_life:
    cmp byte [player_lives], 0
    je ll_done
    dec byte [player_lives]
    jnz ll_done
    mov byte [game_state], 2    ; game over, draw_banner picks it up
    mov word [player_speed], 0
ll_done:
    ret

; ---
; draw_lives: top center box with the heart and the lives number
; x 141..178, 15 rows tall. highway y = 2, parking y = 19 (level banner owns the top there)
; number works like the speed box digits, dim 8 behind and the lit digit on top
; ---
draw_lives:
    pusha

    mov bx, 2
    cmp byte [game_mode], 2
    jne lv_y_ok
    mov bx, 19
lv_y_ok:
    mov [lv_y], bx

    mov ax, 141
    mov cx, 38
    mov dx, 15
    call draw_panel

    ; heart is 3 layers, body then the dark side then the white shine
    mov ax, 149
    mov bx, [lv_y]
    add bx, 4
    mov di, bmp_heart
    mov dl, 0x28
    call draw_bitmap
    mov di, bmp_heart_sh
    mov dl, 0x04
    call draw_bitmap
    mov di, bmp_heart_hi
    mov dl, 0x0F
    call draw_bitmap

    ; the number
    mov ax, 164
    mov bx, [lv_y]
    add bx, 2
    mov word [bd_col], 0x14     ; unlit segments
    mov dl, 8
    call draw_big_digit
    mov word [bd_col], 0x0F     ; lit ones, white
    mov dl, [player_lives]
    call draw_big_digit

    popa
    ret

; steering wheel scratch, whl_turn itself lives in input.asm
whl_sin dw 0
whl_cos dw 256
whl_sx  dw 0
whl_d   dw 0            ; d of the rim pixel being drawn (whl_rim)

; ---
; data
; ---
dsc_time_txt   db "Time", 0
dsc_dist_a     db "DIST", 0
dsc_dist_b     db "0000", 0
dsc_dist_c     db "/", 0
dsc_dist_d     db "1000", 0
dsc_dist_e     db "m", 0
dsc_score_a    db "SCORE", 0
dsc_score_b    db "0000", 0

spd_digits_txt db "078", 0
spd_unit_txt   db "km/h", 0

fuel_label_txt db "FUEL", 0
fuel_e_txt     db "E", 0
fuel_f_txt     db "F", 0

; banner text and scratch
bn_victory_txt db "VICTORY", 0
bn_over_txt    db "GAME OVER", 0
bn_score_lbl   db "SCORE", 0
bn_score_txt   db "0000", 0
bn_parked_txt  db "PARKED", 0
bn_key_txt     db "ESC TO MENU", 0
bn_title dw 0
bn_tx    dw 0
bn_col   dw 0

; live hud scratch
spd_lit   dw 0
time_tick dw 0
fuel_acc  dw 0
dist_acc  dw 0
hud_dt        dw 0      ; bios ticks since the last frame
hud_last_tick dw 0

rr_x dw 0
rr_y dw 0
rr_w dw 0
rr_h dw 0
rr_c dw 0

bd_x   dw 0
bd_y   dw 0
bd_cnt db 0
bd_col dw 0x0E
lc_w   dw 0
lc_h   dw 0
lc_n   dw 0

aa_next db 0x80
aa_rgb  db 0, 0, 0
aa_map  times 768 db 0

ol_x   dw 0
ol_y   dw 0
ol_c   dw 0
ol_fn  dw 0
ol_s   dw 0
ol_offs db -1, -1, 0, -1, 1, -1, -1, 0, 1, 0, -1, 1, 0, 1, 1, 1

; pedal scratch
pd_x     dw 0
pd_y     dw 0
pd_w     dw 0
pd_h     dw 0
pd_pitch dw 4
pd_press dw 0           ; how many px the pedal being drawn is pushed in (0 to PED_DEPTH)
ped_fn   dw 0

; indicator scratch
ind_n   db 0
ind_state db 0          ; bit 0 left, bit 1 right, bit 2 hazard
ind_prev_lane db 1      ; lane of the last frame, to spot a lane change
ind_side db 0           ; which arrow is blinking (1 left, 2 right)
ind_timer dw 0          ; bios ticks left of the lane change blink

; one line per button: x, bitmap, state bit, lit colour, unlit colour (7 bytes)
; arrows are green, hazard is red, unlit ones are medium and solid, lit ones go lighter
ind_table dw 129, bmp_arrow_l
          db 1, 0x48, 0x78
          dw 146, bmp_hazard
          db 4, 0x40, 0x04
          dw 163, bmp_arrow_r
          db 2, 0x48, 0x78

; arrow pointing left, 9 x 9 (rows, width)
bmp_arrow_l db 9, 9
            dw 0x0800, 0x1800, 0x3800, 0x7F80, 0xFF80, 0x7F80, 0x3800, 0x1800, 0x0800

; same arrow mirrored, pointing right
bmp_arrow_r db 9, 9
            dw 0x0800, 0x0C00, 0x0E00, 0xFF00, 0xFF80, 0xFF00, 0x0E00, 0x0C00, 0x0800

; hazard sign, one plain triangle, 10 rows x 11 wide
bmp_hazard: 
        db 10, 11
        dw 0x0400, 0x0A00, 0x0A00, 0x1100, 0x1100, 0x2080, 0x2080, 0x4040, 0x4040, 0xFFE0

sns_bc        dw 0
lv_y          dw 2
hit_prev      db 0              ; collision_flag of the last frame

; heart, 9 x 8
bmp_heart    db 8, 9
             dw 0x6300, 0xF780, 0xFF80, 0xFF80, 0x7F00, 0x3E00, 0x1C00, 0x0800

; dark lower right side of the heart
bmp_heart_sh db 8, 9
             dw 0x0000, 0x0000, 0x0080, 0x0180, 0x0300, 0x0600, 0x0400, 0x0800

; white shine on the upper left
bmp_heart_hi db 8, 9
             dw 0x0000, 0x6000, 0x4000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000

pkb_txt       db "PARKING  LEVEL 2", 0

; led colours: green, then yellow, then red for the speed strip
spd_cell_cols  db 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0E, 0x0E, 0x0E, 0x0C, 0x0C, 0x0C
; fuel cells: all green normally, all red under 25 percent
fuel_cols_ok  db 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A
fuel_cols_low db 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C

; segments a to g: x offset, y offset, width, height
bd_segs:
        db 1, 0, 5, 1
        db 6, 1, 1, 4
        db 6, 6, 1, 4
        db 1, 10, 5, 1
        db 0, 6, 1, 4
        db 0, 1, 1, 4
        db 1, 5, 5, 1

; which segments are lit for 0 to 9
bd_masks db 63, 6, 91, 79, 102, 109, 125, 7, 127, 111