; ---
; XOR CRASH - Cockpit Instrumentation, Dynamic HUD & Sensors Subsystem
; Author / Subsystem Owner: Muhammad Ahsan
; Target: 16-bit Real Mode DOS / VGA Mode 13h (320x200, 256 colors)
;
; Component Overview:
;   - Phase 1: Instrument pods, 7-segment big digits, fuel bar, pedals, steering
;   - Phase 2: Dynamic telemetry, speed integration, fuel burn, crash lives, banners
;   - Phase 3: Ultrasonic proximity sensor, gearbox indicator, victory criteria
;
; Screen Layout (Bottom Instrument Cluster):
;   Pedals (X: 10..42) | Speedometer (X: 58..118) | Indicators (X: 124..182) |
;   Fuel Gauge (X: 188..250) | Steering Wheel (X: 258..316)
; ---

; ---
; Element 2: score and distance, dark panels like the speed and fuel boxes
; everything (labels, digits, "/1000m") is the same 8x8 font
; SCORE panel top left   x 1..86,    y 2..16
; DIST  panel top right  x 193..318, y 2..16   (highway only)
; text y = 6, 8 px font centred in the 13 px inside
; lives panel moved to x 91 (was 141) so it sits right of SCORE
; ---
;
; Draws the score and (outside parking mode) distance panels.
; Converts each 16-bit value to four ASCII digits before drawing the labels and numbers.
draw_dist_score:
    pusha

    ; refresh the text buffers from the live score and distance
    mov ax, [player_score]
    mov di, dsc_score_b
    call u16_to_4
    mov ax, [distance_m]
    mov di, dsc_dist_b
    call u16_to_4

    ; ---- SCORE panel ----
    mov ax, 1
    mov bx, 2
    mov cx, 86
    mov dx, 15
    call draw_panel

    mov si, dsc_score_a         ; "SCORE:"
    mov ax, 4
    mov bx, 6
    mov dx, 0x0F                ; white
    call draw_string

    mov si, dsc_score_b         ; digits
    mov ax, 52
    mov bx, 6
    mov dx, 0x0E                ; yellow
    call draw_string

    ; parking has no distance, only the score
    cmp byte [game_mode], 2
    je dsc_done

    ; ---- DIST panel ----
    mov ax, 193
    mov bx, 2
    mov cx, 126
    mov dx, 15
    call draw_panel

    mov si, dsc_dist_a          ; "DIST:"
    mov ax, 196
    mov bx, 6
    mov dx, 0x0B                ; light cyan
    call draw_string

    mov si, dsc_dist_b          ; digits
    mov ax, 236
    mov bx, 6
    mov dx, 0x0F                ; white
    call draw_string

    mov si, dsc_dist_f          ; "/1000m"
    mov ax, 268
    mov bx, 6
    mov dx, 0x0A                ; green
    call draw_string
dsc_done:

    call draw_countdown_number

    popa
    ret

; ---
; draw_countdown_number: 2-digit digital countdown (Concept B)
; located above time bar at x=2..8, y=18..22
; y values shifted down by 2 to make room for the score panels
; 3x5 digits with 1px black outline for contrast against sky
; yellow 0x0E when >= 20, flashes alert red 0x0C when < 20
; ---
;
; Draws the remaining time as two large 3x5 digits.
; Values above 99 are capped; below 20 the colour flashes red for a warning.
draw_countdown_number:
    pusha

    ; pick the digit colour: yellow normally, flashing red when time is low
    mov si, 0x0E
    cmp word [time_remaining], 20
    jae dcn_color_ok
    test byte [hud_last_tick], 2
    jz dcn_color_ok
    mov si, 0x0C
dcn_color_ok:
    mov [dcn_col], si

    ; split the (capped) time into tens and ones
    mov ax, [time_remaining]
    cmp ax, 99
    jbe dcn_cap_ok
    mov ax, 99
dcn_cap_ok:
    mov bl, 10
    div bl
    mov [dcn_tens], al
    mov [dcn_ones], ah

    ; first pass: SI = 0 draws the black outline (digit shifted 1 px in 4 directions)
    xor si, si

    mov al, [dcn_tens]
    mov bx, 18
    mov cx, 1
    call dcn_glyph_3x5
    mov al, [dcn_tens]
    mov cx, 3
    call dcn_glyph_3x5
    mov al, [dcn_tens]
    mov bx, 17
    mov cx, 2
    call dcn_glyph_3x5
    mov al, [dcn_tens]
    mov bx, 19
    mov cx, 2
    call dcn_glyph_3x5

    mov al, [dcn_ones]
    mov bx, 18
    mov cx, 5
    call dcn_glyph_3x5
    mov al, [dcn_ones]
    mov cx, 7
    call dcn_glyph_3x5
    mov al, [dcn_ones]
    mov bx, 17
    mov cx, 6
    call dcn_glyph_3x5
    mov al, [dcn_ones]
    mov bx, 19
    mov cx, 6
    call dcn_glyph_3x5

    ; second pass: the real digits on top, in the chosen colour
    mov si, [dcn_col]
    mov al, [dcn_tens]
    mov bx, 18
    mov cx, 2
    call dcn_glyph_3x5

    mov al, [dcn_ones]
    mov bx, 18
    mov cx, 6
    call dcn_glyph_3x5

    popa
    ret

;
; Plots one 3x5 digit. AL = digit, BX = starting Y, CX = starting X,
; SI = colour. Each font row stores three bits, one bit per pixel.
dcn_glyph_3x5:
    pusha
    xor ah, ah
    mov di, ax
    shl di, 1
    shl di, 1
    add di, ax                  ; di = digit * 5 (five rows per glyph)
    add di, dcn_font
    mov bp, 5
dcn_row_loop:
    mov dl, [cs:di]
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
    inc bx
    dec bp
    jnz dcn_row_loop
    popa
    ret

dcn_tens db 0
dcn_ones db 0
dcn_col  dw 0

; 3x5 font for digits 0-9, five rows each, one bit per pixel
dcn_font:
    db 111b, 101b, 101b, 101b, 111b
    db 010b, 110b, 010b, 010b, 111b
    db 111b, 001b, 111b, 100b, 111b
    db 111b, 001b, 111b, 001b, 111b
    db 101b, 101b, 111b, 001b, 001b
    db 111b, 100b, 111b, 001b, 111b
    db 111b, 100b, 111b, 101b, 111b
    db 111b, 001b, 010b, 010b, 010b
    db 111b, 101b, 111b, 101b, 111b
    db 111b, 101b, 111b, 001b, 111b

; ---
; Element 6: speedometer box
; ---
;
; Draws the speed panel: numeric speed, km/h label, and coloured speed cells.
draw_speed_box:
    pusha

    call speed_to_digits

    mov ax, 58
    mov bx, 178
    mov cx, 60
    mov dx, 22
    call draw_panel

    ; draw each digit twice: a dark shadow first, then the yellow digit on top
    mov si, spd_digits_txt
    mov ax, 62
spd_dloop:
    mov dl, [si]
    cmp dl, 0
    je spd_ddone
    sub dl, '0'
    mov bx, 181
    push dx
    mov word [bd_col], 0x14
    mov dl, 8
    call draw_big_digit
    pop dx
    mov word [bd_col], 0x0E
    call draw_big_digit
    add ax, 10
    inc si
    jmp spd_dloop
spd_ddone:

    mov si, spd_unit_txt
    mov ax, 92
    mov bx, 187
    mov dx, 0x0F
    call draw_tiny_str

    ; 12 speed cells, one lit per 10 km/h (green, then yellow, then red)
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
; ---
;
; Draws the fuel panel. Fuel is converted into a number of filled cells;
; low fuel selects the red colour table instead of the normal green table.
draw_fuel_bar:
    pusha

    mov ax, 187
    mov bx, 178
    mov cx, 64
    mov dx, 22
    call draw_panel

    mov si, fuel_label_txt
    mov ax, 208
    mov bx, 182
    mov dx, 0x0F
    call draw_tiny_str

    ; cells = (fuel + 9) / 10, so any fuel left shows at least one cell
    mov ax, [fuel_level]
    add ax, 9
    xor dx, dx
    mov bx, 10
    div bx
    mov bp, ax

    ; below 25 fuel the whole bar switches to the red colour table
    mov si, fuel_cols_ok
    cmp word [fuel_level], 25
    jae fb_cols_set
    mov si, fuel_cols_low
fb_cols_set:
    mov word [lc_w], 3
    mov word [lc_h], 6
    mov ax, 200
    mov bx, 190
    mov cx, 10
    mov dx, bp
    call draw_cells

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
; draw_parking_sensor
; ---
;
; Draws the parking-distance sensor. The three bars change colour as
; the vehicle gets closer; zero distance is treated as an immediate warning.
draw_parking_sensor:
    pusha

    ; frame turns flashing red once the distance is below the beep limit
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

    mov dx, 2

    ; far bar: dim until close, then green (red at distance 0)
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

    ; middle bar: dim until closer, then yellow (red at distance 0)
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

    ; near bar: dim until very close, then red
    mov si, 0x13
    cmp word [sensor_dist], SENS_RED
    jae sns_near
    mov si, 0x0C
sns_near:
    mov ax, 305
    mov bx, 11
    mov cx, 6
    call fill_rect

    ; small car mark at the bottom, white normally and red at distance 0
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
; draw_parking_banner
; ---
;
; Displays the fixed parking-level title inside a panel.
draw_parking_banner:
    pusha

    mov ax, 133
    mov bx, 1
    mov cx, 144
    mov dx, 16
    call draw_panel

    mov si, pkb_txt
    mov ax, 141
    mov bx, 5
    mov dx, 0x0E
    call draw_string

    popa
    ret

; ---
; Element 8: steering wheel
; Colors used:
;   0x00 = black        (rim body, ring around center button)
;   0x07 = light gray   (center button, turn markers, steering pad)
;   0x0E = yellow       (top turn marker only)
;   0x18 = gray         (spokes)
;   0xF9 = orange       (hub center)
;   0xF8 = orange edge  (hub outer ring, from your custom palette)
; ---
;
; Draws the wheel pixel by pixel. For every pixel in a square around the centre
; it computes x*x + y*y (squared distance from the centre) and uses that value
; to decide if the pixel belongs to the button, hub, spokes or rim.
; The wheel centre is drawn at screen position (299, 179).
draw_steering_wheel:
    pusha

    call whl_set_angle

    mov bp, -43                 ; bp = y offset from the wheel centre
whl_row:
    mov di, -43                 ; di = x offset from the wheel centre
whl_col:
    mov ax, di
    imul di
    mov cx, ax
    mov ax, bp
    imul bp
    add ax, cx                  ; ax = x*x + y*y

    mov si, 0x00                ; default: black
    cmp ax, 12
    jbe whl_btn                 ; inside the centre button
    cmp ax, 25
    jbe whl_plot                ; black ring around button
    cmp ax, 169
    jbe whl_hub                 ; orange hub
    cmp ax, 210
    jbe whl_plot                ; black ring around hub
    cmp ax, 900
    jae whl_not_gap
    jmp whl_gap                 ; between hub and rim: spokes area
whl_not_gap:
    cmp ax, 1740
    ja whl_next                 ; outside the wheel, draw nothing
    jmp whl_rim
whl_btn:
    mov si, 0x07                ; light gray center button
    jmp whl_plot
whl_hub:
    mov si, 0xF9                ; orange hub center
    cmp ax, 110
    jb whl_plot
    mov si, 0xF8                ; orange hub edge

; convert wheel-local coordinates to screen coordinates and skip off-screen pixels
whl_plot:
    mov ax, di
    add ax, 299
    cmp ax, 320
    jae whl_next
    mov bx, bp
    add bx, 179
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

; rotate (di,bp) by current angle -> ax = rotated x, bx = rotated y
; uses 8.8 fixed point: the cos/sin values are scaled by 256, so results are shifted right by 8
whl_rot:
    mov ax, di
    imul word [whl_cos]
    mov bx, ax
    mov ax, bp
    imul word [whl_sin]
    sub bx, ax
    add bx, 128                 ; +128 rounds before the shift
    mov cl, 8
    sar bx, cl
    mov [whl_sx], bx

    mov ax, di
    imul word [whl_sin]
    mov bx, ax
    mov ax, bp
    imul word [whl_cos]
    add bx, ax
    add bx, 128
    sar bx, cl

    mov ax, [whl_sx]
    ret

; --- outer rim: BLACK, with turn markers at 45-degree steps ---
whl_rim:
    mov [whl_d], ax
    call whl_rot

    cmp word [whl_d], 1250
    ja whl_rim_out              ; outer part of rim: plain black
    cmp word [whl_d], 950
    jb whl_plot                 ; inner edge of rim: plain black

    ; marker band (950..1250): find |x| and |y| of rotated coords
    mov cx, ax
    cmp cx, 0
    jge wr_ax
    neg cx
wr_ax:
    mov dx, bx
    cmp dx, 0
    jge wr_ay
    neg dx
wr_ay:
    cmp cx, 1
    jbe whl_mark_v              ; vertical marker (top/bottom)
    cmp dx, 1
    jbe whl_mark                ; horizontal marker (left/right)
    sub cx, dx
    cmp cx, 0
    jge wr_diff
    neg cx
wr_diff:
    cmp cx, 1
    jbe whl_mark                ; diagonal marker (45 degrees)
    jmp whl_plot                ; otherwise black rim

whl_mark_v:
    cmp bx, 0
    jge whl_mark                ; bottom marker: gray
    mov si, 0x0E                ; TOP marker: yellow
    jmp whl_plot
whl_mark:
    mov si, 0x07                ; light gray marker
    jmp whl_plot

whl_rim_out:
    jmp whl_plot                ; black (si is still 0x00)

; --- spokes (inside the rim) ---
; the pad and the left and bottom spokes are tested on the rotated coordinates
; so they turn together with the wheel when steering
whl_gap:
    call whl_rot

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
    mov si, 0x07                ; light gray steering pad
    jmp whl_plot

whl_spoke_l:
    cmp bx, -4
    jl whl_spoke_b
    cmp bx, 3
    jg whl_spoke_b
    cmp ax, -9
    jg whl_spoke_b
    mov si, 0x18                ; gray left spoke
    jmp whl_plot

whl_spoke_b:
    cmp bx, 7
    jl whl_next
    cmp ax, -5
    jl whl_next
    cmp ax, 5
    jg whl_next
    mov si, 0x18                ; gray bottom spoke
    jmp whl_plot

; (This block was missing in the paste, it is needed to complete the rim design)
; draws the small arc highlight on the upper-left part of the rim
whl_rim_mid:
    cmp word [whl_d], 1260
    jb whl_plot
    cmp word [whl_d], 1482
    ja whl_plot

    cmp ax, 0
    jge whl_plot
    cmp bx, 0
    jge whl_plot
    mov cx, ax
    neg cx
    mov dx, bx
    neg dx
    mov ax, cx
    shl ax, 1
    shl ax, 1
    cmp dx, ax
    ja whl_plot
    mov ax, dx
    shl ax, 1
    shl ax, 1
    shl ax, 1
    mov bx, cx
    shl bx, 1
    shl bx, 1
    shl bx, 1
    sub bx, cx
    cmp ax, bx
    jb whl_plot
    cmp word [whl_d], 1332
    jb whl_arc_dim
    cmp word [whl_d], 1406
    jbe whl_arc_lit
whl_arc_dim:
    mov si, 0x08
    jmp whl_plot
whl_arc_lit:
    mov si, 0x07
    jmp whl_plot

;
; Selects the fixed-point rotation coefficients from the current steering input.
; whl_turn = 0 is straight, 1 is one direction, and the other value is opposite.
whl_set_angle:
    push ax
    mov word [whl_cos], 256     ; cos 0 = 1.0 and sin 0 = 0 in 8.8 fixed point
    mov word [whl_sin], 0
    mov al, [whl_turn]
    cmp al, 0
    je wsa_done
    mov word [whl_cos], 222     ; about a 30 degree turn (cos = 0.87, sin = 0.5)
    mov word [whl_sin], 128
    cmp al, 1
    je wsa_done
    mov word [whl_sin], -128    ; opposite direction
wsa_done:
    pop ax
    ret

; ---
; Element 10: gear box indicator
; ---
;
; Draws the D/R gear indicator only in the driving game mode.
draw_gear_box:
    cmp byte [game_mode], 2
    je gb_run
    ret
gb_run:
    pusha

    mov ax, 10
    mov bx, 139
    mov cx, 17
    mov dx, 22
    call draw_panel

    mov ax, 11
    mov bx, 149
    mov cx, 15
    mov dx, 1
    mov si, 0x16
    call fill_rect

    cmp byte [reverse_flag], 0
    jne gb_reverse

gb_drive:
    ; D is highlighted with a green block, R is shown dim
    mov ax, 12
    mov bx, 141
    mov cx, 13
    mov dx, 8
    mov si, 0x02
    call fill_rect

    mov si, gear_d_str
    mov ax, 14
    mov bx, 141
    mov dx, 0x0F
    call draw_string

    mov si, gear_r_str
    mov ax, 14
    mov bx, 151
    mov dx, 0x15
    call draw_string
    jmp gb_done

gb_reverse:
    ; R is highlighted with a red block, D is shown dim
    mov si, gear_d_str
    mov ax, 14
    mov bx, 141
    mov dx, 0x15
    call draw_string

    mov ax, 12
    mov bx, 151
    mov cx, 13
    mov dx, 8
    mov si, 0x28
    call fill_rect

    mov si, gear_r_str
    mov ax, 14
    mov bx, 151
    mov dx, 0x0F
    call draw_string

gb_done:
    popa
    ret

gear_d_str: db "D", 0
gear_r_str: db "R", 0

; ---
; Element 9: pedals
; ---
;
; Loads the brake and accelerator positions, then draws both pedal shapes.
draw_pedals:
    ; brake pedal (smaller, left)
    mov al, [pedal_brk_pos]
    xor ah, ah
    mov [pd_press], ax
    mov word [pd_x], 9
    mov word [pd_y], 164
    mov word [pd_w], 18
    mov word [pd_h], 30
    mov word [pd_pitch], 5
    call draw_pedal

    ; accelerator pedal (taller, right)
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

;
; Draws one pedal. pd_press controls how far its face moves down,
; while the rectangle tables define its layered body and the loop draws grip ribs.
draw_pedal:
    pusha

    ; when pressed, draw a black shadow strip and move the pedal face down
    cmp word [pd_press], 0
    je pd_up1
    mov ax, [pd_x]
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
    add [pd_y], ax
pd_up1:

    mov word [ped_fn], rounded_rect
    mov bp, ped_rrects
    call ped_rects
    mov word [ped_fn], fill_rect
    mov bp, ped_frects
    call ped_rects

    ; grip ribs: two thin lines repeated down the pedal every pd_pitch pixels
    mov bp, [pd_y]
    add bp, 6
pd_rib:
    mov ax, [pd_y]
    add ax, [pd_h]
    sub ax, 6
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
    sub [pd_y], ax              ; restore the original pedal position

    popa
    ret

;
; Reads 10-byte rectangle records until the 0xFFFF terminator.
; Coordinates can be negative (relative to the far edge) or positive (from the near edge).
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
    call word [ped_fn]          ; rounded_rect or fill_rect, chosen by the caller
    add bp, 10
    jmp pdr_loop
pdr_done:

    popa
    ret

; pedal body records: x, y, w, h, colour (negative values are measured from the far edge)
; black outer shape, then a lighter inner shape
ped_rrects:
        dw 0, 0, 0, 0, 0x00
        dw 1, 1, -2, -2, 0x17
        dw 0xFFFF
; highlight and shade strips along the pedal edges
ped_frects:
        dw 3, 2, -6, 1, 0x1C
        dw 1, 3, 1, -6, 0x1B
        dw 2, 3, 1, -6, 0x19
        dw -3, 3, 1, -6, 0x14
        dw -2, 3, 1, -6, 0x12
        dw 0xFFFF

; ---
; Element 10: indicator buttons
; ---
;
; Draws the indicator panel by processing each entry in ind_table.
draw_indicators:
    pusha

    mov ax, 124
    mov bx, 178
    mov cx, 58
    mov dx, 22
    call draw_panel

    mov byte [ind_n], 3         ; three buttons: left, hazard, right
    mov si, ind_table
ind_next:
    mov ax, [si]                ; x position
    mov di, [si + 2]            ; bitmap address
    mov dl, [si + 4]            ; state bit that lights this button
    mov cl, [si + 5]            ; lit colour
    mov ch, [si + 6]            ; dim colour
    mov bx, 181
    call draw_ind_button
    add si, 7
    dec byte [ind_n]
    jnz ind_next

    popa
    ret

;
; Chooses the bitmap colour from the active indicator state.
; Hazard state (bit 2) activates both left and right arrows.
draw_ind_button:
    pusha

    mov dh, [ind_state]
    test dh, 4
    jz ib_nohaz
    or dh, 3
ib_nohaz:
    and dh, dl
    mov dl, ch
    jz ib_pick
    mov dl, cl
ib_pick:
    ; centre the bitmap inside its 16x16 button area
    mov cl, 16
    sub cl, [di + 1]
    shr cl, 1
    xor ch, ch
    add ax, cx
    mov cl, 16
    sub cl, [di]
    shr cl, 1
    add bx, cx
    call draw_bitmap

    popa
    ret

;
; Draws a bitmap whose header contains width and height.
; Each row is a 16-bit mask; set bits are plotted as pixels.
draw_bitmap:
    pusha

    xor dh, dh
    mov si, dx
    xor ch, ch
    mov cl, [di]
    mov bp, cx
    add di, 2
bm_row:
    mov dx, [di]
    mov cx, 16
    push ax
bm_col:
    shl dx, 1                   ; the next bit moves into the carry flag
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
; aa_blend
; ---
;
; Allocates a palette entry for an antialiased colour and writes its RGB value.
; aa_map prevents the same source colour/coverage pair from being allocated twice.
aa_blend:
    push bx
    push cx
    push dx
    push si

    mov bl, al
    cmp al, 0
    je aa_done

    ; look in aa_map to see if this colour/coverage pair already has an entry
    mov dh, cl
    dec dh
    mov dl, bl
    mov si, dx
    mov al, [aa_map + si]
    cmp al, 0
    jne aa_done

    mov al, [aa_next]
    cmp al, 0xE0
    jae aa_full
    inc byte [aa_next]
    mov [aa_map + si], al
    mov bh, al

    ; read the source colour RGB from the VGA DAC and scale it by (4 - coverage) / 4
    mov ch, 4
    sub ch, cl
    mov dx, 0x03C7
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

    ; write the blended colour into the new palette entry
    mov dx, 0x03C8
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
    xor al, al                  ; palette full, fall back to colour 0

aa_done:
    pop si
    pop dx
    pop cx
    pop bx
    ret

; ---
; rounded_rect
; ---
;
; Draws a rounded rectangle as three horizontal/vertical fill-rectangle layers
; using the offset table rr_tab. AX/BX = origin, CX/DX = size, SI = colour.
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
    push di
    call fill_rect
    pop di
    add di, 8
    cmp di, rr_tab + 24
    jb rr_loop

    popa
    ret

; each row: x offset, y offset, width trim, height trim (one row per layer)
rr_tab dw 2, 0, 4, 0
       dw 1, 1, 2, 2
       dw 0, 2, 0, 4

; ---
; draw_big_digit
; ---
;
; Draws a seven-segment digit. DL selects the digit and bd_col its colour;
; bd_masks tells which of the seven segment rectangles must be filled.
draw_big_digit:
    pusha

    mov [bd_x], ax
    mov [bd_y], bx
    mov byte [bd_cnt], 7

    xor dh, dh
    mov si, dx
    mov al, [bd_masks + si]     ; segment mask of this digit
    xor ah, ah
    mov bp, ax
    mov di, bd_segs

bd_loop:
    test bp, 1                  ; is this segment part of the digit?
    jz bd_skip
    xor ah, ah
    mov al, [di]
    add ax, [bd_x]
    xor bh, bh
    mov bl, [di + 1]
    add bx, [bd_y]
    xor ch, ch
    mov cl, [di + 2]
    xor dh, dh
    mov dl, [di + 3]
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
; draw_tiny_glyph
; ---
;
; Draws one 5x5 glyph from the bitmap stored at DI.
draw_tiny_glyph:
    pusha

    mov si, dx
    mov ch, 5
tg_row:
    mov dl, [di]
    mov cl, 5
    push ax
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
; draw_tiny_str
; ---
;
; Draws a zero-terminated string using the tiny-font lookup table.
; Each character is found in tg_keys, then its five-byte glyph is drawn.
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
    sub di, tg_keys             ; position of the character in the key list
    mov cx, di
    shl di, 1
    shl di, 1
    add di, cx                  ; position * 5 = offset of its glyph
    add di, tg_font
    call draw_tiny_glyph
    add ax, 6                   ; next character, 5 px wide plus 1 px gap
    inc si
    jmp tstr_next

tstr_done:
    popa
    ret

; ---
; draw_cells
; ---
;
; Draws a horizontal row of cells. DX is the number of active cells;
; active cells use the colour table, remaining cells use the dim background colour.
draw_cells:
    pusha

    mov [lc_n], cx
    mov bp, dx
    mov di, si
lc_loop:
    mov si, 0x13                ; dim colour by default
    cmp bp, 0
    je lc_draw
    dec bp
    mov cl, [di]                ; lit cell, take its colour from the table
    xor ch, ch
    mov si, cx
lc_draw:
    mov cx, [lc_w]
    mov dx, [lc_h]
    call fill_rect
    add ax, [lc_w]
    inc ax                      ; 1 px gap between cells
    inc di
    dec word [lc_n]
    jnz lc_loop

    popa
    ret

; ---
; draw_outlined
; ---
;
; Wrapper: draw a tiny-font string with an eight-pixel outline.
draw_tiny_outlined:
    mov word [ol_fn], draw_tiny_str
    jmp ol_start
;
; Wrapper: draw a normal-font string with an eight-pixel outline.
draw_outlined:
    mov word [ol_fn], draw_string
;
; Saves the original drawing arguments, draws eight offset copies as an outline,
; then draws the actual string in the requested foreground colour.
ol_start:
    pusha

    mov [ol_x], ax
    mov [ol_y], bx
    mov [ol_c], dx
    mov [ol_s], si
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
    xor dx, dx                  ; outline colour is black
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
; draw_panel
; ---
;
; Creates a bordered panel: first the outer rounded rectangle, then
; a smaller dark rectangle inside it.
draw_panel:
    pusha

    mov si, 0x07                ; gray border
    call rounded_rect
    inc ax
    inc bx
    sub cx, 2
    sub dx, 2
    mov si, 0x00                ; black inside
    call rounded_rect

    popa
    ret

; ---
; draw_rects
; ---
;
; Draws a list of rectangle records from BP until the 0xFFFF terminator.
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
; live hud numbers
; ---
TIME_TICKS      equ 18          ; BIOS timer ticks in about one second

SENS_GREEN      equ 3200        ; sensor distance limits for each bar colour
SENS_YELLOW     equ 1500
SENS_RED        equ 600
SENS_BEEP       equ 250         ; closer than this the sensor frame flashes
DIST_COST       equ 106         ; speed * ticks needed for one metre
DIST_GOAL       equ 1000        ; distance shown as the target (1000 m)
SCORE_GOAL      equ 2000        ; reaching this score wins the round
SCORE_PER_M     equ 2           ; score gained for every metre
PARK_START_SCORE equ 500        ; parking mode starts with this score
PARK_BONUS      equ 200         ; fixed bonus added on a successful park

; ---
; update_hud_state
; ---
;
; Updates gameplay HUD values using BIOS timer ticks.
; hud_dt is capped so a delayed frame cannot cause an excessively large update.
update_hud_state:
    push ax
    push bx
    push dx
    push es

    ; BIOS data area: timer tick counter is stored at 0040:006C.
    mov ax, 0x0040
    mov es, ax
    mov ax, [es:0x006C]
    mov bx, ax
    sub ax, [hud_last_tick]
    mov [hud_last_tick], bx
    cmp ax, 4
    jbe uh_dt_ok
    mov ax, 4
uh_dt_ok:
    mov [hud_dt], ax

    call update_indicators

    ; highway mode: lose a life when the collision flag changes from 0 to 1
    cmp byte [game_mode], 1
    jne uh_nohit
    mov al, [collision_flag]
    cmp al, [hit_prev]
    mov [hit_prev], al
    jbe uh_nohit
    cmp byte [game_state], 0
    jne uh_nohit
    call lose_life
uh_nohit:

    cmp byte [game_state], 0
    je uh_active_game
    jmp uh_done
uh_active_game:

    ; Accumulate elapsed BIOS ticks; one second is approximately 18 ticks.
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
    ; Fuel consumption is proportional to speed and elapsed ticks.
    ; fuel_acc keeps the fractional progress until one full fuel_cost is reached.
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
    cmp byte [game_mode], 2
    jne uh_dist_hw
    jmp uh_park_check
uh_dist_hw:
    ; Distance uses an accumulator for fractional metres, just like fuel.
    mov ax, [player_speed]
    mul word [hud_dt]
    add [dist_acc], ax
uh_dist_loop:
    cmp word [dist_acc], DIST_COST
    jb uh_check_end
    sub word [dist_acc], DIST_COST
    cmp word [distance_m], DIST_GOAL
    jae uh_dist_score
    inc word [distance_m]
uh_dist_score:
    add word [player_score], SCORE_PER_M
    jmp uh_dist_loop

uh_check_end:
    ; Reaching the score target ends the round successfully.
    cmp word [player_score], SCORE_GOAL
    jb uh_check_over
    mov byte [game_state], 1
    jmp uh_stop

uh_park_check:
    ; Parking succeeds only when the car is stopped inside the bay
    ; and has not hit an obstacle.
    cmp word [player_speed], 0
    jne uh_check_over
    cmp byte [park_in_bay], 0
    je uh_check_over
    cmp byte [park_hit], 0
    jne uh_check_over
    mov byte [game_state], 3
    ; Parking bonus combines remaining time and fuel, then adds a fixed bonus.
    mov ax, [time_remaining]
    add ax, [fuel_level]
    add ax, ax
    add ax, PARK_BONUS
    add [player_score], ax
    jmp uh_stop
uh_check_over:
    ; the round is lost when fuel or time reaches zero
    cmp word [fuel_level], 0
    je uh_over
    cmp word [time_remaining], 0
    jne uh_done
uh_over:
    mov byte [game_state], 2
    mov byte [over_reason], 1   ; 1 = time ran out
    cmp word [fuel_level], 0
    jne uh_stop
    mov byte [over_reason], 0   ; 0 = out of fuel
uh_stop:
    mov word [player_speed], 0

uh_done:
    pop es
    pop dx
    pop bx
    pop ax
    ret

; ---
; u16_to_4
; ---
;
; Converts AX to exactly four decimal ASCII digits at DI.
; Values greater than 9999 are capped; division remainders are written right-to-left.
u16_to_4:
    pusha

    cmp ax, 9999
    jbe un_ok
    mov ax, 9999
un_ok:
    mov bx, 10
    mov cx, 4
    add di, 3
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
; speed_to_digits
; ---
;
; Converts player_speed into a three-character decimal string
; and stores the final digit separately for the speed-cell display.
speed_to_digits:
    push ax
    push bx
    push dx

    mov ax, [player_speed]
    xor dx, dx
    mov bx, 10
    div bx
    mov [spd_lit], ax           ; speed / 10 = number of speed cells to light
    add dl, '0'
    mov [spd_digits_txt + 2], dl

    xor dx, dx
    div bx
    add dl, '0'
    mov [spd_digits_txt + 1], dl
    add al, '0'
    mov [spd_digits_txt], al

    pop dx
    pop bx
    pop ax
    ret

; ---
; draw_time_fill
; ---
;
; Draws the vertical time bar. Remaining time is capped at 100,
; then converted proportionally into a bar height.
draw_time_fill:
    pusha

    ; empty bar background
    mov ax, 4
    mov bx, 27
    mov cx, 2
    mov dx, 117
    mov si, 0x14
    call fill_rect

    ; Convert percentage remaining into a pixel height (maximum 117 pixels).
    mov ax, [time_remaining]
    cmp ax, 100
    jbe tf_ok
    mov ax, 100
tf_ok:
    mov bx, 117
    mul bx
    mov bx, 100
    xor dx, dx
    div bx
    cmp ax, 0
    je tf_done
    mov bp, ax                  ; bp = bar height in pixels
    mov di, 144
    sub di, bp                  ; di = top of the filled part (the bar grows upward)

    ; filled bar, then a shaded left edge and a white top line
    mov ax, 4
    mov bx, di
    mov cx, 2
    mov dx, bp
    mov si, 0x28
    call fill_rect

    mov ax, 4
    mov bx, di
    mov cx, 1
    mov dx, bp
    mov si, 0x40
    call fill_rect

    mov ax, 4
    mov bx, di
    mov cx, 2
    mov dx, 1
    mov si, 0x0F
    call fill_rect

tf_done:
    popa
    ret

; ---
; Banner colour sentinels
; ---
BN_ACC  equ 0x8001              ; replaced by the accent colour when drawing
BN_DRK  equ 0x8002              ; replaced by the dark colour when drawing

BN_ZX     equ 68                ; position and size of the striped bars
BN_ZW     equ 184
BN_ZH     equ 5
BN_ZY_TOP equ 62
BN_ZY_BOT equ 112

; ---
; draw_banner (v3)
; ---
;
; Draws the end-of-round overlay. game_state selects victory, parked,
; or game-over text, colours and message; bn_tick drives its simple animation.
draw_banner:
    cmp byte [game_state], 0
    jne bn_active
    mov word [bn_tick], 0
    ret
bn_active:
    pusha
    inc word [bn_tick]

    ; start with the victory settings, then switch for parked or game over
    mov word [bn_title], bn_victory_txt
    mov word [bn_col], 0x0A
    mov word [bn_dark], 0x02
    mov word [bn_pal], bn_pal_win
    mov word [bn_msg], bn_win_txt
    cmp byte [game_state], 1
    je bn_draw

    mov word [bn_col], 0x0A
    mov word [bn_dark], 0x02
    mov word [bn_title], bn_parked_txt
    mov word [bn_msg], bn_bonus_txt
    mov word [bn_pal], bn_pal_park
    cmp byte [game_state], 3
    je bn_draw

    ; game over: red colours, and the message depends on over_reason
    mov word [bn_title], bn_over_txt
    mov word [bn_col], 0x0C
    mov word [bn_dark], 0x04
    mov word [bn_pal], bn_pal_over
    mov bl, [over_reason]
    mov word [bn_msg], bn_fuel_txt
    cmp bl, 1
    jne bn_not_time
    mov word [bn_msg], bn_time_txt
bn_not_time:
    cmp bl, 2
    jne bn_draw
    mov word [bn_msg], bn_hp_txt

bn_draw:
    ; draw the panel layers from the bn_rects table, resolving the colour sentinels
    mov word [bn_ptr], bn_rects
bn_rl:
    mov bx, [bn_ptr]
    mov ax, [bx]
    cmp ax, 0xFFFF
    je bn_rl_done
    mov cx, [bx+4]
    mov dx, [bx+6]
    mov si, [bx+8]
    cmp si, BN_ACC
    jne bn_c_not_acc
    mov si, [bn_col]
    jmp bn_c_go
bn_c_not_acc:
    cmp si, BN_DRK
    jne bn_c_go
    mov si, [bn_dark]
bn_c_go:
    mov bx, [bx+2]
    call fill_rect
    add word [bn_ptr], 10
    jmp bn_rl
bn_rl_done:

    mov ax, BN_ZX
    mov bx, BN_ZY_TOP
    mov cx, BN_ZW
    mov dx, BN_ZH
    call bn_zebra

    mov ax, BN_ZX
    mov bx, BN_ZY_BOT
    mov cx, BN_ZW
    mov dx, BN_ZH
    call bn_zebra

    ; moving light bars: scan position = (tick * 2) mod 176
    mov ax, [bn_tick]
    shl ax, 1
    xor dx, dx
    mov cx, 176
    div cx
    mov [bn_scan], dx

    mov ax, [bn_scan]
    add ax, 66
    mov bx, 41
    mov cx, 12
    mov dx, 2
    mov si, 0x0F
    call fill_rect

    mov ax, 176
    sub ax, [bn_scan]
    add ax, 66
    mov bx, 133
    mov cx, 12
    mov dx, 2
    mov si, 0x0F
    call fill_rect

    mov si, [bn_title]
    call bn_centre
    mov [bn_tx], ax

    ; animation phase 0..3, changes every 8 ticks
    mov ax, [bn_tick]
    shr ax, 3
    and ax, 3
    mov [bn_ph], ax

    ; title shadow, one pixel right and down
    mov si, [bn_title]
    mov ax, [bn_tx]
    inc ax
    mov bx, 51
    mov dx, [bn_dark]
    call draw_string

    ; title text, its colour cycles through the palette by phase
    mov bx, [bn_ph]
    add bx, [bn_pal]
    xor ax, ax
    mov al, [bx]
    mov [bn_tcol], ax
    mov si, [bn_title]
    mov ax, [bn_tx]
    mov bx, 50
    mov dx, [bn_tcol]
    call draw_string

    ; small squares on both sides of the title, using a shifted palette phase
    mov bx, [bn_ph]
    add bx, 2
    and bx, 3
    add bx, [bn_pal]
    xor ax, ax
    mov al, [bx]
    mov [bn_fcol], ax

    mov ax, [bn_tx]
    sub ax, 12
    mov bx, 52
    mov cx, 4
    mov dx, 4
    mov si, [bn_fcol]
    call fill_rect

    mov ax, 320
    sub ax, [bn_tx]
    add ax, 8
    mov bx, 52
    mov cx, 4
    mov dx, 4
    mov si, [bn_fcol]
    call fill_rect

    ; message line under the title, with two small marks beside it
    cmp word [bn_msg], 0
    je bn_no_msg
    mov si, [bn_msg]
    call bn_centre
    mov [bn_mx], ax
    mov si, [bn_msg]
    mov ax, [bn_mx]
    mov bx, 72
    mov dx, 0x0F
    call draw_string

    mov ax, [bn_mx]
    sub ax, 12
    mov bx, 75
    mov cx, 6
    mov dx, 2
    mov si, [bn_col]
    call fill_rect

    mov ax, 320
    sub ax, [bn_mx]
    add ax, 6
    mov bx, 75
    mov cx, 6
    mov dx, 2
    mov si, [bn_col]
    call fill_rect
bn_no_msg:

    mov si, bn_score_lbl
    mov ax, 120
    mov bx, 95
    mov dx, 0x0E
    call draw_string
    ; Refresh the score text before displaying the end-of-round banner.
    mov ax, [player_score]
    mov di, bn_score_txt
    call u16_to_4
    mov si, bn_score_txt
    mov ax, 168
    mov bx, 95
    mov dx, 0x0F
    call draw_string

    ; "ESC TO MENU" blinks between gray and white
    mov word [bn_ecol], 0x08
    test byte [bn_tick], 16
    jz bn_esc_go
    mov word [bn_ecol], 0x0F
bn_esc_go:
    mov si, bn_key_txt
    call bn_centre
    mov bx, 120
    mov dx, [bn_ecol]
    call draw_string

    popa
bn_ret:
    ret

;
; Draws the thin striped decoration used at the top and bottom of the banner.
bn_zebra:
    pusha
    mov [bn_zx], ax
    mov [bn_zy], bx
    mov [bn_zw], cx
    mov [bn_zh], dx
    xor si, si
    call fill_rect              ; black background strip

    ; each row draws 8 px yellow bars every 16 px, shifted by the row number (bp)
    ; so the stripes lean diagonally
    xor bp, bp
bnz_row:
    xor di, di
bnz_bar:
    mov ax, di
    shl ax, 4
    add ax, bp
    cmp ax, [bn_zw]
    jae bnz_next_row
    mov cx, [bn_zw]
    sub cx, ax
    cmp cx, 8
    jbe bnz_w_ok
    mov cx, 8
bnz_w_ok:
    add ax, [bn_zx]
    mov bx, [bn_zy]
    add bx, bp
    mov dx, 1
    mov si, 0x0E
    push bp
    push di
    call fill_rect
    pop di
    pop bp
    inc di
    jmp bnz_bar
bnz_next_row:
    inc bp
    cmp bp, [bn_zh]
    jb bnz_row
    popa
    ret

;
; Calculates the X coordinate needed to centre a zero-terminated string.
; The font is 8 pixels wide, so half the text width is length multiplied by four.
bn_centre:
    push cx
    push si
    xor cx, cx
bnc_loop:
    cmp byte [si], 0
    je bnc_done
    inc si
    inc cx
    jmp bnc_loop
bnc_done:
    shl cx, 2
    mov ax, 160                 ; screen centre
    sub ax, cx
    pop si
    pop cx
    ret

; banner panel layers: x, y, w, h, colour (BN_ACC / BN_DRK are replaced when drawing)
bn_rects:
    dw 64,  38, 200, 108, 0x08
    dw 60,  34, 200, 108, BN_ACC
    dw 62,  36, 196, 104, 0
    dw 63,  37, 194, 102, BN_DRK
    dw 64,  38, 192, 100, 0
    dw 66,  40, 188, 4,   BN_DRK
    dw 66,  41, 188, 2,   BN_ACC
    dw 100, 88, 120, 22,  0x0E
    dw 101, 89, 118, 20,  0
    dw 66, 132, 188, 4,   BN_DRK
    dw 66, 133, 188, 2,   BN_ACC
    dw 0xFFFF

; ---
; update_indicators
; ---
IND_TICKS       equ 28          ; how long the indicator stays on after a lane change

;
; Updates left/right/hazard indicator state and its blink timer.
; A lane change starts a short indicator period; collision overrides it with hazards.
update_indicators:
    push ax
    push bx

    cmp byte [game_state], 0
    jne ui_off

    ; Detect a lane change by comparing the current lane with the previous lane.
    mov al, [player_lane]
    cmp al, [ind_prev_lane]
    je ui_timer
    mov bl, 1                   ; 1 = left
    jb ui_set_side
    mov bl, 2                   ; 2 = right
ui_set_side:
    mov [ind_side], bl
    mov word [ind_timer], IND_TICKS
    mov [ind_prev_lane], al

ui_timer:
    ; count the indicator timer down by the elapsed ticks
    mov ax, [hud_dt]
    cmp [ind_timer], ax
    ja ui_count
    mov word [ind_timer], 0
    jmp ui_pick
ui_count:
    sub [ind_timer], ax

ui_pick:
    xor bl, bl
    cmp word [ind_timer], 0
    je ui_crash
    mov bl, [ind_side]
ui_crash:
    cmp byte [collision_flag], 0
    je ui_blink
    mov bl, 4                   ; 4 = hazard lights

ui_blink:
    ; blink: the state is only shown while bit 3 of the tick counter is set
    mov ax, [hud_last_tick]
    test al, 8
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
; reset_hud_state
; ---
;
; Resets all HUD/gameplay counters and animation state for a new round.
; Parking mode starts with PARK_START_SCORE; other modes start at zero.
reset_hud_state:
    push ax
    push es

    ; Start each round with full fuel and full time.
    mov word [fuel_level], 100
    mov word [time_remaining], 100
    mov word [player_score], 0
    cmp byte [game_mode], 2
    jne rhs_score_set
    mov word [player_score], PARK_START_SCORE
rhs_score_set:
    mov word [distance_m], 0
    mov byte [game_state], 0
    mov byte [over_reason], 0
    mov byte [player_lives], START_LIVES
    mov byte [reverse_flag], 0
    mov byte [hit_prev], 0

    ; clear the accumulators used for time, fuel and distance
    mov word [fuel_acc], 0
    mov word [time_tick], 0
    mov word [dist_acc], 0
    mov word [hud_dt], 0

    ; take the current BIOS tick as the starting point
    mov ax, 0x0040
    mov es, ax
    mov ax, [es:0x006C]
    mov [hud_last_tick], ax

    mov word [fuel_cost], FP_COST_0

    ; pedals and steering back to their rest position
    mov byte [pedal_acc], 0
    mov byte [pedal_brk], 0
    mov byte [pedal_acc_pos], 0
    mov byte [pedal_brk_pos], 0

    mov byte [whl_key], 0
    mov byte [whl_hold], 0
    mov byte [whl_turn], 0

    mov byte [ind_state], 0
    mov word [ind_timer], 0
    mov byte [ind_side], 0
    mov byte [ind_prev_lane], 1

    mov byte [fp_active], 0
    mov word [fp_wait], FP_WAIT_FIRST
    mov byte [fp_idx], 0
    mov byte [fp_streak], 0
    mov byte [fp_flash], 0

    mov word [bn_tick], 0

    pop es
    pop ax
    ret

; ---
; lose_life
; ---
;
; Removes one life. When the last life is lost, sets the game-over reason
; and stops the vehicle.
lose_life:
    ; Do not decrement below zero; zero lives already means no lives remain.
    cmp byte [player_lives], 0
    je ll_done
    dec byte [player_lives]
    jnz ll_done
    mov byte [over_reason], 2   ; 2 = all hearts lost
    mov byte [game_state], 2
    mov word [player_speed], 0
ll_done:
    ret

; ---
; draw_lives: lives panel, moved to x=91 (was 141) so it sits right of SCORE
; panel x 91..128, y 2..16 (or 19 in parking)
; ---
;
; Draws the lives panel, heart icon and numeric life count.
; Parking mode uses a lower Y position to avoid overlapping its banner.
draw_lives:
    pusha

    mov bx, 2                   ; same row as the score panel in every mode now
    mov [lv_y], bx

    mov ax, 91
    mov cx, 38
    mov dx, 15
    call draw_panel

    ; heart icon: red body, then a dark shade layer and a white highlight layer
    mov ax, 99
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

    ; life count as a big digit, with a dark shadow digit drawn first
    mov ax, 114
    mov bx, [lv_y]
    add bx, 2
    mov word [bd_col], 0x14
    mov dl, 8
    call draw_big_digit
    mov word [bd_col], 0x0F
    mov dl, [player_lives]
    call draw_big_digit

    popa
    ret

; steering wheel scratch, whl_turn itself lives in input.asm
whl_sin dw 0
whl_cos dw 256
whl_sx  dw 0
whl_d   dw 0

; ---
; data
; ---
dsc_dist_a     db "DIST:", 0
dsc_dist_b     db "0000", 0
dsc_score_a    db "SCORE:", 0
dsc_score_b    db "0000", 0
dsc_dist_f     db "/1000m", 0

spd_digits_txt db "078", 0
spd_unit_txt   db "km/h", 0

fuel_label_txt db "FUEL", 0
fuel_e_txt     db "E", 0
fuel_f_txt     db "F", 0

; --- banner strings ---
bn_victory_txt db "VICTORY", 0
bn_over_txt    db "GAME OVER", 0
bn_score_lbl   db "SCORE", 0
bn_score_txt   db "0000", 0
bn_parked_txt  db "PARKED", 0
bn_key_txt     db "ESC TO MENU", 0
bn_fuel_txt    db "YOU RAN OUT OF FUEL", 0
bn_time_txt    db "TIME RAN OUT", 0
bn_hp_txt      db "ALL HEARTS LOST", 0
bn_win_txt     db "2000 POINTS REACHED", 0
bn_bonus_txt   db "TIME AND FUEL BONUS", 0

; four title colours per banner type, cycled by the animation phase
bn_pal_win     db 0x0A, 0x0E, 0x0F, 0x0E
bn_pal_park    db 0x0A, 0x0F, 0x0A, 0x0E
bn_pal_over    db 0x0C, 0x0F, 0x0C, 0x0E

; banner scratch variables
bn_title dw 0
bn_tx    dw 0
bn_col   dw 0
bn_msg   dw 0
bn_mx    dw 0
bn_dark  dw 0
bn_pal   dw 0
bn_tick  dw 0
bn_ph    dw 0
bn_tcol  dw 0
bn_fcol  dw 0
bn_ecol  dw 0
bn_scan  dw 0
bn_ptr   dw 0

bn_zx    dw 0
bn_zy    dw 0
bn_zw    dw 0
bn_zh    dw 0

; why the round ended
over_reason    db 0

; live hud scratch
spd_lit   dw 0
time_tick dw 0
fuel_acc  dw 0
dist_acc  dw 0
hud_dt        dw 0
hud_last_tick dw 0

; rounded_rect scratch
rr_x dw 0
rr_y dw 0
rr_w dw 0
rr_h dw 0
rr_c dw 0

; big digit and cell row scratch
bd_x   dw 0
bd_y   dw 0
bd_cnt db 0
bd_col dw 0x0E
lc_w   dw 0
lc_h   dw 0
lc_n   dw 0

; antialiasing palette state: next free entry, temporary RGB, and the lookup map
aa_next db 0x80
aa_rgb  db 0, 0, 0
aa_map  times 768 db 0

; outline scratch, ol_offs holds the 8 neighbour offsets (x, y pairs)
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
pd_press dw 0
ped_fn   dw 0

; indicator scratch
ind_n   db 0
ind_state db 0
ind_prev_lane db 1
ind_side db 0
ind_timer dw 0

; indicator buttons: x position (dw), bitmap (dw), state bit, lit colour, dim colour
ind_table dw 129, bmp_arrow_l
          db 1, 0x48, 0x78
          dw 146, bmp_hazard
          db 4, 0x40, 0x04
          dw 163, bmp_arrow_r
          db 2, 0x48, 0x78

; bitmaps: width, height, then one 16-bit row mask per line
bmp_arrow_l db 9, 9
            dw 0x0800, 0x1800, 0x3800, 0x7F80, 0xFF80, 0x7F80, 0x3800, 0x1800, 0x0800

bmp_arrow_r db 9, 9
            dw 0x0800, 0x0C00, 0x0E00, 0xFF00, 0xFF80, 0xFF00, 0x0E00, 0x0C00, 0x0800

bmp_hazard: 
        db 10, 11
        dw 0x0400, 0x0A00, 0x0A00, 0x1100, 0x1100, 0x2080, 0x2080, 0x4040, 0x4040, 0xFFE0

sns_bc        dw 0
lv_y          dw 2
hit_prev      db 0

; heart icon in three layers: body, shade and highlight
bmp_heart    db 8, 9
             dw 0x6300, 0xF780, 0xFF80, 0xFF80, 0x7F00, 0x3E00, 0x1C00, 0x0800

bmp_heart_sh db 8, 9
             dw 0x0000, 0x0000, 0x0080, 0x0180, 0x0300, 0x0600, 0x0400, 0x0800

bmp_heart_hi db 8, 9
             dw 0x0000, 0x6000, 0x4000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000

pkb_txt       db "PARKING  LEVEL 2", 0

; colours of the 12 speed cells (green, yellow, red) and of the 10 fuel cells
spd_cell_cols  db 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0E, 0x0E, 0x0E, 0x0C, 0x0C, 0x0C
fuel_cols_ok  db 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A
fuel_cols_low db 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C, 0x0C

; seven segments of a big digit: x, y, width, height
; order: top, upper right, lower right, bottom, lower left, upper left, middle
bd_segs:
        db 1, 0, 5, 1
        db 6, 1, 1, 4
        db 6, 6, 1, 4
        db 1, 10, 5, 1
        db 0, 6, 1, 4
        db 0, 1, 1, 4
        db 1, 5, 5, 1

; one bit per segment for the digits 0 to 9 (bit 0 = top segment)
bd_masks db 63, 6, 91, 79, 102, 109, 125, 7, 127, 111