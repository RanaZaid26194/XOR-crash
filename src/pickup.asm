; pickup.asm - fuel cans on the road (Ahsan)
; A fuel can with a yellow F comes down the road.
; Drive into it to refill the tank.
; It is drawn like a little 3D box (front, top and side).
; It moves with the same speed and camera shift as traffic.
; Include this after scene.asm. It uses its drawing and collision helpers.

; ---
; Tuning values
; Pickup gaps and fuel costs are based on speed and BIOS timer ticks.
; ---
FP_WAIT_FIRST   equ 2000
FP_COUNT        equ 6
FP_COST_0       equ 600
FP_COST_1       equ 800
FP_COST_2       equ 1000
FP_COST_3       equ 1300

; Colours of the can.
FP_OUT          equ 0xB8        ; outline
FP_SH           equ 0x04        ; shadow
FP_RED          equ 0x28        ; body
FP_LT           equ 0x40        ; lit edge
FP_YEL          equ 0x2C        ; cap and F

; ---
; update_fuel_pickup: called once per frame after update_hud_state
; ---
update_fuel_pickup:
    push ax
    push bx
    push cx
    push dx
    push si

    inc byte [fp_blink]             ; update animation counter

    cmp byte [fp_flash], 0
    je ufp_no_flash
    dec byte [fp_flash]
ufp_no_flash:

    cmp byte [game_state], 0
    je ufp_active_game
    jmp ufp_done
ufp_active_game:

    cmp byte [fp_active], 0
    jne ufp_move

    ; No active can: reduce the distance remaining before the next spawn.
    mov ax, [player_speed]
    mul word [hud_dt]
    mov bx, ax
    mov ax, [fp_wait]
    sub ax, bx
    jbe ufp_spawn
    mov [fp_wait], ax
    jmp ufp_done

ufp_spawn:
    ; Select the next lane and place the can far ahead on the road.
    mov bl, [fp_idx]
    xor bh, bh
    mov al, [fp_lane_tab + bx]
    mov [fp_lane], al
    mov word [fp_z], TRAFFIC_Z_FAR
    mov byte [fp_active], 1
    jmp ufp_done

ufp_move:
    ; Move the can towards the player using the traffic speed calculation.
    mov ax, [player_speed]
    mov bx, TRAFFIC_GAIN
    mul bx
    mov bx, [fp_z]
    sub bx, ax
    mov [fp_z], bx
    cmp bx, TRAFFIC_Z_NEAR
    jb ufp_missed
    cmp bx, COLLISION_Z_MAX
    ja ufp_done

    ; Check whether the player's position is close enough to the can.
    mov al, [fp_lane]
    xor ah, ah
    add ax, ax
    mov si, ax
    mov ax, [lane_x_tab + si]
    add ax, [cam_pos]
    or ax, ax
    jns ufp_dist_ok
    neg ax
ufp_dist_ok:
    cmp ax, COLLISION_REACH
    jae ufp_done

    ; Pickup successful: refill fuel and update the streak.
    mov word [fuel_level], 100
    mov word [fuel_acc], 0
    mov byte [fp_flash], 45
    cmp byte [fp_streak], 3
    jae ufp_streak_max
    inc byte [fp_streak]
ufp_streak_max:
    call fp_schedule
    jmp ufp_done

ufp_missed:
    ; Missing a can resets the consecutive pickup streak.
    mov byte [fp_streak], 0
    call fp_schedule

ufp_done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; fp_schedule: choose the next pickup gap and fuel consumption rate.
; ---
fp_schedule:
    push ax
    push bx

    mov byte [fp_active], 0

    ; Move to the next table entry and wrap around after the last one.
    mov bl, [fp_idx]
    inc bl
    cmp bl, FP_COUNT
    jb fps_idx_ok
    xor bl, bl
fps_idx_ok:
    mov [fp_idx], bl
    xor bh, bh
    add bx, bx
    mov ax, [fp_gap_tab + bx]
    mov [fp_wait], ax

    ; Select fuel cost according to the current pickup streak.
    mov bl, [fp_streak]
    xor bh, bh
    add bx, bx
    mov ax, [fp_cost_tab + bx]
    mov [fuel_cost], ax

    pop bx
    pop ax
    ret

; ---
; draw_fuel_pickup: called after road lanes and before traffic.
; ---
draw_fuel_pickup:
    pusha

    cmp byte [fp_active], 0
    je dfp_done
    mov bx, [fp_z]
    cmp bx, TRAFFIC_Z_FAR
    ja dfp_done
    cmp bx, TRAFFIC_Z_NEAR
    jb dfp_done

    ; Convert distance into screen size, just like traffic cars.
    mov dx, 0x001E
    mov ax, 0x8480
    div bx
    mov [fp_t], ax

    call fp_geometry             ; calculate screen position and dimensions
    call fp_paint                ; draw the can

dfp_done:
    popa
    ret

; ---
; fp_load_pal: copy the selected can colours into the working palette.
; ---
fp_load_pal:
    push ax
    push cx
    push si
    push di
    push es
    mov al, [fp_type]
    xor ah, ah
    mov cl, 5
    shl ax, cl
    add ax, fp_types
    mov si, ax
    mov di, fp_pal
    push ds
    pop es
    mov cx, 16
    cld
    rep movsw                    ; copy 16 colour values into fp_pal
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret

; ---
; fp_geometry: calculate the can's size and position on screen.
; ---
fp_geometry:
    call fp_load_pal

    mov ax, [fp_t]
    add ax, 32
    mov [fp_yb], ax

    ; Calculate front width from perspective scale.
    mov ax, [fp_t]
    mulc 5
    divc 36
    mov bx, 6
    call tc_atleast
    mov [fp_w], ax

    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_neck], ax

    ; Calculate front height. Cans are slightly taller than their width.
    mov ax, [fp_w]
    cmp word [p_kind], 0
    jne fpg_bh_set
    mov cx, ax
    shr cx, 1
    shr cx, 1
    shr cx, 1
    add ax, cx
fpg_bh_set:
    mov [fp_bh], ax
    mov bx, [fp_yb]
    sub bx, ax
    mov [fp_by], bx

    ; Calculate the depth of the top and side faces.
    mov ax, [fp_w]
    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_oy], ax

    mov ax, [fp_w]
    mulc 3
    divc 10
    mov bx, 2
    call tc_atleast
    mov [fp_sd], ax

    ; Decide which side of the can faces the road centre.
    xor bx, bx
    cmp byte [fp_lane], 1
    je fpg_dr_set
    mov bx, 1
    jb fpg_dr_set
    mov bx, -1
fpg_dr_set:
    mov [fp_dr], bx
    mov ax, [fp_sd]
    or bx, bx
    jns fpg_ox_pos
    neg ax
fpg_ox_pos:
    or bx, bx
    jnz fpg_ox_set
    xor ax, ax
fpg_ox_set:
    mov [fp_ox], ax
    or ax, ax
    jns fpg_aox_set
    neg ax
fpg_aox_set:
    mov [fp_aox], ax

    ; Calculate the horizontal position according to the selected lane.
    mov ax, [fp_t]
    mulc 5
    divc 9
    mov dx, ax
    mov al, [fp_lane]
    mov bx, 160
    cmp al, 1
    je fpg_xm_done
    jb fpg_lane_left
    add bx, dx
    jmp fpg_xm_done
fpg_lane_left:
    sub bx, dx
fpg_xm_done:

    ; Apply camera movement so the can follows the road perspective.
    push bx
    mov ax, [cam_off4]
    imul word [fp_t]
    sar ax, 1
    sar ax, 1
    sar ax, 1
    sar ax, 1
    add ax, [cam_yaw18]
    add ax, 9
    cwd
    mov bx, 18
    idiv bx
    or dx, dx
    jns fpg_shift_pos
    dec ax
fpg_shift_pos:
    pop bx
    add bx, ax
    mov [fp_xm], bx

    ; Calculate the front's left edge and centre.
    mov ax, [fp_w]
    shr ax, 1
    sub bx, ax
    mov ax, [fp_ox]
    sar ax, 1
    mov [fp_hs], ax
    sub bx, ax
    mov [fp_xl], bx
    mov ax, [fp_w]
    shr ax, 1
    add ax, bx
    mov [fp_xm], ax

    ; Find the leftmost point, including the side face.
    mov bx, [fp_xl]
    cmp word [fp_ox], 0
    jge fpg_lo_set
    add bx, [fp_ox]
fpg_lo_set:
    mov [fp_lo], bx

    ; Calculate the handle's top position.
    mov ax, [fp_oy]
    shr ax, 1
    add ax, [fp_neck]
    mov bx, [fp_by]
    sub bx, ax
    mov [fp_yt], bx

    ; Calculate handle dimensions and position.
    mov ax, [fp_w]
    mulc 2
    divc 5
    mov bx, 3
    call tc_atleast
    mov [fp_hw], ax
    mov bx, [fp_xl]
    add bx, [fp_w]
    sub bx, ax
    sub bx, 2
    add bx, [fp_hs]
    mov [fp_hx], bx

    ; Calculate spout dimensions and position.
    mov ax, [fp_w]
    shr ax, 1
    shr ax, 1
    mov bx, 3
    call tc_atleast
    mov [fp_sw], ax
    mov ax, [fp_w]
    shr ax, 1
    shr ax, 1
    shr ax, 1
    mov bx, 1
    call tc_atleast
    inc ax
    add ax, [fp_xl]
    add ax, [fp_hs]
    mov [fp_sx], ax
    mov word [fp_over], 0
    cmp word [fp_w], 14
    jl fpg_over_done
    mov word [fp_over], 1
fpg_over_done:
    mov ax, [fp_neck]
    shr ax, 1
    mov bx, 1
    call tc_atleast
    mov [fp_cap], ax

    ; Calculate the yellow F position and stroke thickness.
    mov ax, [fp_bh]
    shr ax, 1
    mov [fp_fh], ax
    mov word [fp_s], 1
    cmp ax, 9
    jl fpg_s_done
    mov word [fp_s], 2
fpg_s_done:
    mulc 3
    divc 5
    cmp word [fp_s], 2
    jl fpg_fw_a
    inc ax
fpg_fw_a:
    mov bx, 4
    call tc_atleast
    mov [fp_fw], ax
    shr ax, 1
    mov bx, [fp_xm]
    sub bx, ax
    mov [fp_fx], bx
    mov ax, [fp_bh]
    sub ax, [fp_fh]
    shr ax, 1
    add ax, [fp_by]
    sub ax, [p_haz]
    mov [fp_fy], ax
    ret

; ---
; fp_paint: draw the can's 3D body and its details.
; Drawing order is important: back faces first, front details last.
; ---
fp_paint:
    ; Select normal or flashing colours for the F and road glow.
    mov ax, [p_f1]
    mov [fp_c1], ax
    mov ax, [p_g1]
    mov [fp_c2], ax
    test byte [fp_blink], 8
    jz fpp_cols_done
    mov ax, [p_f2]
    mov [fp_c1], ax
    mov ax, [p_g2]
    mov [fp_c2], ax
fpp_cols_done:

    ; Draw the glow and shadow underneath the can.
    mov ax, [fp_lo]
    sub ax, 3
    mov bx, [fp_yb]
    mov cx, [fp_w]
    add cx, [fp_aox]
    add cx, 6
    mov dx, 1
    mov si, [fp_c2]
    call tc_fill

    mov ax, [fp_lo]
    dec ax
    mov bx, [fp_yb]
    dec bx
    mov cx, [fp_w]
    add cx, [fp_aox]
    add cx, 2
    mov dx, 1
    mov si, 0x15
    call tc_fill

    ; Draw the side face one column at a time.
    cmp word [fp_dr], 0
    je fpp_no_side
    mov di, 1
fpp_side_loop:
    mov ax, [fp_xl]
    cmp word [fp_dr], 0
    jl fpp_side_left
    add ax, [fp_w]
    dec ax
    add ax, di
    jmp fpp_side_x
fpp_side_left:
    sub ax, di
fpp_side_x:
    push ax
    mov ax, di
    mul word [fp_oy]
    xor dx, dx
    div word [fp_sd]
    mov bx, [fp_by]
    sub bx, ax
    pop ax
    mov cx, 1
    mov dx, [fp_bh]
    mov si, [p_side]
    cmp di, [fp_sd]
    jne fpp_side_col
    mov si, [p_out]
fpp_side_col:
    call tc_fill
    add bx, [fp_bh]
    dec bx
    mov dx, 1
    mov si, [p_out]
    call tc_fill
    inc di
    cmp di, [fp_sd]
    jle fpp_side_loop
fpp_no_side:

    ; Draw the top face row by row.
    mov di, 1
fpp_top_loop:
    mov ax, di
    mul word [fp_sd]
    xor dx, dx
    div word [fp_oy]
    cmp word [fp_dr], 0
    jne fpp_top_dr
    xor ax, ax
    jmp fpp_top_pos
fpp_top_dr:
    jg fpp_top_pos
    neg ax
fpp_top_pos:
    add ax, [fp_xl]
    mov bx, [fp_by]
    sub bx, di
    mov cx, [fp_w]
    mov dx, 1
    mov si, [p_out]
    cmp di, [fp_oy]
    je fpp_top_row
    mov si, [p_top]
fpp_top_row:
    call tc_fill
    cmp di, [fp_oy]
    je fpp_top_next
    mov si, [p_out]
    mov cx, 1
    call tc_fill
    add ax, [fp_w]
    dec ax
    call tc_fill
fpp_top_next:
    inc di
    cmp di, [fp_oy]
    jle fpp_top_loop

    ; Draw the front face: outline, body, highlights and shading.
    mov ax, [fp_xl]
    mov bx, [fp_by]
    mov cx, [fp_w]
    mov dx, [fp_bh]
    mov si, [p_out]
    call tc_fill

    mov ax, [fp_xl]
    inc ax
    mov bx, [fp_by]
    inc bx
    mov cx, [fp_w]
    sub cx, 2
    mov dx, [fp_bh]
    sub dx, 2
    mov si, [p_body]
    call tc_fill

    mov dx, 1
    mov si, [p_lt]
    call tc_fill

    mov cx, 1
    mov dx, [fp_bh]
    sub dx, 2
    call tc_fill

    ; Add shading to the right edge.
    mov ax, [fp_xl]
    add ax, [fp_w]
    sub ax, 2
    mov bx, [fp_by]
    inc bx
    mov si, [p_sh]
    call tc_fill
    cmp word [fp_w], 14
    jl fpp_no_shade2
    mov ax, [fp_xl]
    add ax, [fp_w]
    sub ax, 3
    mov bx, [fp_by]
    add bx, 2
    mov dx, [fp_bh]
    sub dx, 4
    call tc_fill
fpp_no_shade2:

    ; Add a darker line along the bottom edge.
    mov ax, [fp_xl]
    inc ax
    mov bx, [fp_by]
    add bx, [fp_bh]
    sub bx, 2
    mov cx, [fp_w]
    sub cx, 2
    mov dx, 1
    mov si, [p_sh]
    call tc_fill

    ; Draw can ribs or crate panel depending on the selected type.
    cmp word [p_kind], 0
    jne fpp_crate

    ; Cans: two horizontal ribs on larger sizes.
    cmp word [fp_bh], 14
    jge fpp_ribs
    jmp fpp_details_done
fpp_ribs:
    mov ax, [fp_xl]
    add ax, 3
    mov bx, [fp_by]
    add bx, 3
    mov cx, [fp_w]
    sub cx, 6
    mov dx, 1
    mov si, [p_sh]
    call tc_fill
    mov bx, [fp_by]
    add bx, [fp_bh]
    sub bx, 5
    call tc_fill
    jmp fpp_details_done

fpp_crate:
    ; Crate: draw a pressed-in panel with highlighted edges.
    cmp word [fp_w], 12
    jge fpp_crate_panel
    jmp fpp_details_done
fpp_crate_panel:
    mov ax, [fp_xl]
    add ax, 3
    mov bx, [fp_by]
    add bx, 3
    mov cx, [fp_w]
    sub cx, 6
    mov dx, 1
    mov si, [p_sh]
    call tc_fill
    mov cx, 1
    mov dx, [fp_bh]
    sub dx, 6
    call tc_fill
    mov bx, [fp_by]
    add bx, [fp_bh]
    sub bx, 4
    mov cx, [fp_w]
    sub cx, 6
    mov dx, 1
    mov si, [p_lt]
    call tc_fill
    mov ax, [fp_xl]
    add ax, [fp_w]
    sub ax, 4
    mov bx, [fp_by]
    add bx, 3
    mov cx, 1
    mov dx, [fp_bh]
    sub dx, 6
    call tc_fill
    cmp word [fp_w], 14
    jl fpp_details_done

    ; Add four small white rivets in the corners.
    mov si, 0x0F
    mov dx, 1
    mov ax, [fp_xl]
    add ax, 2
    mov bx, [fp_by]
    add bx, 2
    call tc_fill
    add ax, [fp_w]
    sub ax, 5
    call tc_fill
    mov bx, [fp_by]
    add bx, [fp_bh]
    sub bx, 3
    call tc_fill
    mov ax, [fp_xl]
    add ax, 2
    call tc_fill
fpp_details_done:

    ; Draw the alternating yellow and black hazard band.
    cmp word [p_haz], 0
    je fpp_no_haz
    cmp word [fp_bh], 12
    jl fpp_no_haz
    mov bx, [fp_by]
    add bx, [fp_bh]
    sub bx, 3
    mov word [fp_lh], 1
    cmp word [fp_w], 14
    jl fpp_haz_go
    dec bx
    mov word [fp_lh], 2
fpp_haz_go:
    mov di, [fp_xl]
    inc di
    xor bp, bp
fpp_haz_loop:
    mov ax, [fp_xl]
    add ax, [fp_w]
    dec ax
    sub ax, di
    cmp ax, 2
    jle fpp_haz_w
    mov ax, 2
fpp_haz_w:
    mov cx, ax
    mov ax, di
    xor si, si
    or bp, bp
    jz fpp_haz_col
    mov si, 0x2C
fpp_haz_col:
    mov dx, [fp_lh]
    call tc_fill
    add di, 2
    xor bp, 1
    mov ax, [fp_xl]
    add ax, [fp_w]
    dec ax
    cmp di, ax
    jl fpp_haz_loop
fpp_no_haz:

    ; Draw the yellow F, with a small shadow behind it.
    cmp word [fp_fh], 6
    jl fpp_plate
    mov di, 1
    mov si, [p_fs]
    call fp_glyph
    xor di, di
    mov si, [fp_c1]
    call fp_glyph
    jmp fpp_f_done

    ; Very small cans use a simple coloured plate instead of the F.
fpp_plate:
    mov ax, [fp_bh]
    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_lh], ax
    mov ax, [fp_w]
    sub ax, 4
    mov bx, 2
    call tc_atleast
    mov cx, ax
    shr ax, 1
    mov dx, [fp_xm]
    sub dx, ax
    mov bx, [fp_bh]
    shr bx, 1
    add bx, [fp_by]
    dec bx
    mov ax, dx
    mov dx, [fp_lh]
    mov si, [fp_c1]
    call tc_fill
fpp_f_done:

    ; Draw the spout and handle. Crates do not have these parts.
    cmp word [p_kind], 0
    je fpp_has_neck
    jmp fpp_no_neck
fpp_has_neck:
    cmp word [fp_w], 10
    jl fpp_no_spout
    mov ax, [fp_sx]
    mov bx, [fp_yt]
    add bx, [fp_cap]
    mov cx, [fp_sw]
    mov dx, [fp_neck]
    inc dx
    sub dx, [fp_cap]
    mov si, [p_sh]
    call tc_fill

    ; Spout cap and its darker edge.
    mov ax, [fp_sx]
    sub ax, [fp_over]
    mov bx, [fp_yt]
    mov cx, [fp_sw]
    add cx, [fp_over]
    add cx, [fp_over]
    mov dx, [fp_cap]
    mov si, [p_cap]
    call tc_fill
    mov ax, [fp_sx]
    add ax, [fp_sw]
    dec ax
    add ax, [fp_over]
    mov bx, [fp_yt]
    mov cx, 1
    mov dx, [fp_cap]
    mov si, [p_capsh]
    call tc_fill
fpp_no_spout:

    ; Handle: top bar and two vertical posts.
    mov ax, [fp_hx]
    mov bx, [fp_yt]
    mov cx, [fp_hw]
    mov dx, 1
    mov si, [p_out]
    call tc_fill
    mov ax, [fp_hx]
    mov bx, [fp_yt]
    inc bx
    mov cx, 1
    mov dx, [fp_neck]
    call tc_fill
    mov ax, [fp_hx]
    add ax, [fp_hw]
    dec ax
    call tc_fill

    ; Add an inner highlight to larger handles.
    cmp word [fp_hw], 5
    jl fpp_no_neck
    cmp word [fp_neck], 3
    jl fpp_no_neck
    mov ax, [fp_hx]
    inc ax
    mov bx, [fp_yt]
    inc bx
    mov cx, [fp_hw]
    sub cx, 2
    mov dx, 1
    mov si, [p_sh]
    call tc_fill
fpp_no_neck:

    ; Draw a small sparkle for a few frames in each animation cycle.
    mov al, [fp_blink]
    and al, 0x3F
    cmp al, 8
    jae fpp_no_spark
    cmp word [fp_w], 10
    jl fpp_no_spark
    mov di, 1
    mov bp, [fp_xl]
    inc bp
    cmp word [fp_w], 16
    jl fpp_spark_go
    mov di, 2
    inc bp
fpp_spark_go:
    mov si, 0x0F
    mov ax, bp
    sub ax, di
    mov bx, [fp_by]
    add bx, 2
    mov cx, di
    add cx, di
    inc cx
    mov dx, 1
    call tc_fill
    mov ax, bp
    mov bx, [fp_by]
    add bx, 2
    sub bx, di
    mov cx, 1
    mov dx, di
    add dx, di
    inc dx
    call tc_fill
fpp_no_spark:
    ret

; ---
; fp_glyph: draw the F using three rectangular strokes.
; DI controls the shadow offset and SI contains the colour.
; ---
fp_glyph:
    mov ax, [fp_fx]
    add ax, di
    mov bx, [fp_fy]
    add bx, di
    mov cx, [fp_s]
    mov dx, [fp_fh]
    call tc_fill                    ; vertical stem
    mov cx, [fp_fw]
    mov dx, [fp_s]
    call tc_fill                    ; top horizontal bar
    mov dx, [fp_fh]
    sub dx, [fp_s]
    shr dx, 1
    add bx, dx
    mov cx, [fp_fw]
    dec cx
    mov dx, [fp_s]
    shr dx, 1
    sub cx, dx
    mov dx, [fp_s]
    call tc_fill                    ; middle horizontal bar
    ret

; ---
; Empty routine kept for compatibility with the game loop.
; ---
draw_fuel_flash:
    ret

; ---
; Data
; ---
fuel_cost   dw FP_COST_0
fp_active   db 0                ; 1 when a can is currently on the road
fp_lane     db 1
fp_z        dw 0
fp_wait     dw FP_WAIT_FIRST    ; distance remaining before the next spawn
fp_idx      db 0                ; current position in the pickup tables
fp_streak   db 0                ; consecutive successful pickups
fp_flash    db 0
fp_blink    db 0

; Lane and gap patterns for the six pickups.
fp_lane_tab db 2, 0, 1, 1, 0, 2
fp_gap_tab  dw 8000, 11000, 9000, 13000, 7500, 12000
fp_cost_tab dw FP_COST_0, FP_COST_1, FP_COST_2, FP_COST_3

; Each can look contains 16 colour and appearance values.
fp_types:
    dw 0x10, 0x12, 0x14, 0x18, 0x1E, 0x11, 0x2C, 0x0F, 0x10, 0x74, 0x2C, 0x2C, 0x74, 0, 0, 0
fp_type db 0                    ; selected can appearance

; Working palette loaded by fp_load_pal.
fp_pal:
p_out   dw 0
p_sh    dw 0
p_body  dw 0
p_lt    dw 0
p_top   dw 0
p_side  dw 0
p_f1    dw 0
p_f2    dw 0
p_fs    dw 0
p_g1    dw 0
p_g2    dw 0
p_cap   dw 0
p_capsh dw 0
p_kind  dw 0
p_haz   dw 0
p_spare dw 0

; Temporary values used while calculating and drawing the can.
fp_t    dw 0
fp_yb   dw 0
fp_yt   dw 0
fp_w    dw 0
fp_xm   dw 0
fp_xl   dw 0
fp_neck dw 0
fp_by   dw 0
fp_bh   dw 0
fp_oy   dw 0
fp_sd   dw 0
fp_dr   dw 0
fp_ox   dw 0
fp_aox  dw 0
fp_hs   dw 0
fp_lo   dw 0
fp_hw   dw 0
fp_hx   dw 0
fp_sw   dw 0
fp_sx   dw 0
fp_over dw 0
fp_cap  dw 0
fp_fh   dw 0
fp_fw   dw 0
fp_fx   dw 0
fp_fy   dw 0
fp_s    dw 0
fp_lh   dw 0
fp_c1   dw 0
fp_c2   dw 0