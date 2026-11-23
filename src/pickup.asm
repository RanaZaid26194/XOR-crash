; pickup.asm - fuel cans on the road (Ahsan)
; a fuel can with a yellow F comes down the road, drive into it and the tank is full again
; it is drawn like a little 3D box (front, top and the side that faces the middle of the road)
; it is a black jerry can with a yellow F
; it moves exactly like the traffic cars (same speed, same camera shift), so it sits on the road
; include this after scene.asm, it uses tc_fill, tc_atleast, the mulc and divc macros,
; cam_pos, cam_off4, cam_yaw18, lane_x_tab and the TRAFFIC_ and COLLISION_ settings from there

; ---
; tuning, all in one place
; FP_WAIT_FIRST and the gap table are speed times bios ticks (18.2 a second), so the cans
; come after a distance and it feels the same at any frame rate (driving fast brings them
; faster, standing still brings none). at 78 km/h one second is about 1400 units
; FP_COST_x is the same unit, how much it takes to burn 1 percent of fuel, bigger = the tank lasts longer
; at 78 km/h FP_COST_0 burns 1 percent in about half a second
; the cost goes up with every can in a row you pick up, miss one and it drops back to the start
; ---
FP_WAIT_FIRST   equ 2000
FP_COUNT        equ 6
FP_COST_0       equ 600
FP_COST_1       equ 800
FP_COST_2       equ 1000
FP_COST_3       equ 1300

; colours of the can, same reds the cars use so it belongs on the road
FP_OUT          equ 0xB8        ; almost black red, the outline
FP_SH           equ 0x04        ; shade
FP_RED          equ 0x28        ; body
FP_LT           equ 0x40        ; lit edge
FP_YEL          equ 0x2C        ; cap and the F

; ---
; update_fuel_pickup: once per frame, after update_hud_state
; waits until enough road has gone by, spawns a can behind the horizon, moves it towards us,
; and either fills the tank (we were side by side with it at the hood) or lets it go by
; ---
update_fuel_pickup:
    push ax
    push bx
    push cx
    push dx
    push si

    inc byte [fp_blink]             ; only used to make the yellow band flash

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

    ; no can on the road, count down the distance to the next one
    mov ax, [player_speed]
    mul word [hud_dt]
    mov bx, ax                      ; road covered since the last frame
    mov ax, [fp_wait]
    sub ax, bx
    jbe ufp_spawn                   ; ran out (or hit exactly 0)
    mov [fp_wait], ax
    jmp ufp_done

ufp_spawn:
    mov bl, [fp_idx]
    xor bh, bh
    mov al, [fp_lane_tab + bx]
    mov [fp_lane], al
    mov word [fp_z], TRAFFIC_Z_FAR
    mov byte [fp_active], 1
    jmp ufp_done

ufp_move:
    ; same pace as the cars, speed * TRAFFIC_GAIN per frame
    mov ax, [player_speed]
    mov bx, TRAFFIC_GAIN
    mul bx
    mov bx, [fp_z]
    sub bx, ax
    mov [fp_z], bx
    cmp bx, TRAFFIC_Z_NEAR
    jb ufp_missed                   ; went under the hood and we did not get it
    cmp bx, COLLISION_Z_MAX
    ja ufp_done                     ; still ahead of the hood

    ; at the hood, are we side by side? (same check as the crash code)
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
    jae ufp_done                    ; too far to the side, maybe still next frame

    ; got it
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
; fp_schedule: the can is gone (picked up or missed), plan the next one
; moves on to the next gap and lane in the tables and sets the burn rate from the streak
; ---
fp_schedule:
    push ax
    push bx

    mov byte [fp_active], 0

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

    mov bl, [fp_streak]
    xor bh, bh
    add bx, bx
    mov ax, [fp_cost_tab + bx]
    mov [fuel_cost], ax             ; update_hud_state reads this

    pop bx
    pop ax
    ret

; ---
; draw_fuel_pickup: call after draw_road_lanes and before draw_traffic, so cars cover it
; and the hood covers its lower part, same as everything else on the road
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

    ; t = 2000000 / z, same as the cars
    mov dx, 0x001E
    mov ax, 0x8480
    div bx
    mov [fp_t], ax

    call fp_geometry
    call fp_paint

dfp_done:
    popa
    ret

; ---
; fp_load_pal: copies the colours of this can's look into p_out and friends (16 words)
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
    shl ax, cl                      ; 32 bytes for each look
    add ax, fp_types
    mov si, ax
    mov di, fp_pal
    push ds
    pop es
    mov cx, 16
    cld
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret

; ---
; sizes of the can from t (same idea as the cars)
; bottom row = 32 + t, front width = 5 t / 36 (never under 6)
; front height = w + w / 8 for the cans, just w for the crate
; depth: oy rows of top face going up, sd columns of side going out, the side is the one
; that faces the middle of the road (left lane shows its right side and the other way round)
; the middle lane shows no side, just the top
; ---
fp_geometry:
    call fp_load_pal

    mov ax, [fp_t]
    add ax, 32
    mov [fp_yb], ax

    mov ax, [fp_t]
    mulc 5
    divc 36
    mov bx, 6
    call tc_atleast                 ; never thinner than 6 px
    mov [fp_w], ax

    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_neck], ax               ; spout and handle height

    mov ax, [fp_w]
    cmp word [p_kind], 0
    jne fpg_bh_set
    mov cx, ax
    shr cx, 1
    shr cx, 1
    shr cx, 1
    add ax, cx                      ; cans are an eighth taller than wide, the crate is a cube
fpg_bh_set:
    mov [fp_bh], ax
    mov bx, [fp_yb]
    sub bx, ax
    mov [fp_by], bx                 ; first row of the front

    mov ax, [fp_w]
    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_oy], ax                 ; rows of top face

    mov ax, [fp_w]
    mulc 3
    divc 10
    mov bx, 2
    call tc_atleast
    mov [fp_sd], ax                 ; columns of side face

    xor bx, bx                      ; dr = 1 shows the right side, -1 the left, 0 none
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
    mov [fp_ox], ax                 ; sideways depth with its sign
    or ax, ax
    jns fpg_aox_set
    neg ax
fpg_aox_set:
    mov [fp_aox], ax                ; and without

    ; lane offset = 5 t / 9, middle lane has none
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
    ; camera shift of this row, copied from the cars so both slide together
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
    dec ax                          ; floor, not towards zero
fpg_shift_pos:
    pop bx
    add bx, ax
    mov [fp_xm], bx

    mov ax, [fp_w]
    shr ax, 1
    sub bx, ax
    mov ax, [fp_ox]
    sar ax, 1
    mov [fp_hs], ax                 ; half the side depth, things on the top sit that far over
    sub bx, ax                      ; front moves back a bit so the whole box stays in its lane
    mov [fp_xl], bx
    mov ax, [fp_w]
    shr ax, 1
    add ax, bx
    mov [fp_xm], ax                 ; middle of the front, the F goes here

    mov bx, [fp_xl]                 ; left end of everything, for the shadow
    cmp word [fp_ox], 0
    jge fpg_lo_set
    add bx, [fp_ox]
fpg_lo_set:
    mov [fp_lo], bx

    ; top of the handle, the neck stands on the middle of the top face
    mov ax, [fp_oy]
    shr ax, 1
    add ax, [fp_neck]
    mov bx, [fp_by]
    sub bx, ax
    mov [fp_yt], bx

    ; handle, 2 w / 5 wide (at least 3), two pixels in from the right edge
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

    ; spout, w / 4 wide (at least 3), the cap is half the neck and sticks out a pixel on big cans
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

    ; the F on the front, half the front high, strokes get 2 px thick once it is big enough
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
    sub ax, [p_haz]                 ; the hazard band takes a row at the bottom
    mov [fp_fy], ax
    ret

; ---
; the can itself, everything goes through tc_fill (it clips and skips empty sizes)
; back to front: glow and shadow, side, top, front with its details, F, spout and handle, sparkle
; ---
fp_paint:
    ; the F and the glow on the road flash together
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

    ; glow on the road under the can, so you spot it from far away
    mov ax, [fp_lo]
    sub ax, 3
    mov bx, [fp_yb]
    mov cx, [fp_w]
    add cx, [fp_aox]
    add cx, 6
    mov dx, 1
    mov si, [fp_c2]
    call tc_fill

    ; shadow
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

    ; side face, one column at a time, each one sits a bit higher than the one before (di = column)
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
    sub bx, ax                      ; top of this column
    pop ax
    mov cx, 1
    mov dx, [fp_bh]
    mov si, [p_side]
    cmp di, [fp_sd]
    jne fpp_side_col
    mov si, [p_out]                 ; the far edge is the outline
fpp_side_col:
    call tc_fill
    add bx, [fp_bh]                 ; dark pixel at the foot of the column
    dec bx
    mov dx, 1
    mov si, [p_out]
    call tc_fill
    inc di
    cmp di, [fp_sd]
    jle fpp_side_loop
fpp_no_side:

    ; top face, one row at a time, going back it slides sideways like the side does (di = row)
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
    je fpp_top_row                  ; the back edge is all outline
    mov si, [p_top]
fpp_top_row:
    call tc_fill
    cmp di, [fp_oy]
    je fpp_top_next
    mov si, [p_out]
    mov cx, 1
    call tc_fill                    ; left end of the row
    add ax, [fp_w]
    dec ax
    call tc_fill                    ; right end of the row
fpp_top_next:
    inc di
    cmp di, [fp_oy]
    jle fpp_top_loop

    ; front: outline, face, lit top and left, shade right and bottom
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

    mov dx, 1                       ; lit top edge
    mov si, [p_lt]
    call tc_fill

    mov cx, 1                       ; lit left edge
    mov dx, [fp_bh]
    sub dx, 2
    call tc_fill

    mov ax, [fp_xl]                 ; shade on the right
    add ax, [fp_w]
    sub ax, 2
    mov bx, [fp_by]
    inc bx
    mov si, [p_sh]
    call tc_fill
    cmp word [fp_w], 14
    jl fpp_no_shade2
    mov ax, [fp_xl]                 ; a second column on the wider ones
    add ax, [fp_w]
    sub ax, 3
    mov bx, [fp_by]
    add bx, 2
    mov dx, [fp_bh]
    sub dx, 4
    call tc_fill
fpp_no_shade2:

    mov ax, [fp_xl]                 ; darker row at the bottom
    inc ax
    mov bx, [fp_by]
    add bx, [fp_bh]
    sub bx, 2
    mov cx, [fp_w]
    sub cx, 2
    mov dx, 1
    mov si, [p_sh]
    call tc_fill

    cmp word [p_kind], 0
    jne fpp_crate

    ; cans: two stamped ribs, only on bigger ones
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
    ; crate: a pressed in panel, dark on top and left, light on bottom and right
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
    cmp word [fp_w], 14             ; four white rivets in the corners
    jl fpp_details_done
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

    ; hazard band along the bottom, black and yellow pieces (di = x, bp flips the colour)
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
    sub ax, di                      ; what is left to the right edge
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

    ; the F with a shadow one pixel down and right, or a plain plate on tiny cans
    cmp word [fp_fh], 6
    jl fpp_plate
    mov di, 1
    mov si, [p_fs]
    call fp_glyph
    xor di, di
    mov si, [fp_c1]
    call fp_glyph
    jmp fpp_f_done
fpp_plate:
    mov ax, [fp_bh]
    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_lh], ax                 ; plate height
    mov ax, [fp_w]
    sub ax, 4
    mov bx, 2
    call tc_atleast
    mov cx, ax                      ; plate width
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

    ; spout and handle stand on the top face (the crate has none)
    cmp word [p_kind], 0
    je fpp_has_neck
    jmp fpp_no_neck
fpp_has_neck:
    cmp word [fp_w], 10
    jl fpp_no_spout
    mov ax, [fp_sx]                 ; stem
    mov bx, [fp_yt]
    add bx, [fp_cap]
    mov cx, [fp_sw]
    mov dx, [fp_neck]
    inc dx
    sub dx, [fp_cap]
    mov si, [p_sh]
    call tc_fill
    mov ax, [fp_sx]                 ; cap
    sub ax, [fp_over]
    mov bx, [fp_yt]
    mov cx, [fp_sw]
    add cx, [fp_over]
    add cx, [fp_over]
    mov dx, [fp_cap]
    mov si, [p_cap]
    call tc_fill
    mov ax, [fp_sx]                 ; dark side of the cap
    add ax, [fp_sw]
    dec ax
    add ax, [fp_over]
    mov bx, [fp_yt]
    mov cx, 1
    mov dx, [fp_cap]
    mov si, [p_capsh]
    call tc_fill
fpp_no_spout:

    mov ax, [fp_hx]                 ; handle, bar on top and a post on each side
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
    cmp word [fp_hw], 5             ; a lighter strip inside the loop on the bigger ones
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

    ; little white sparkle on the front corner, a few frames out of every 64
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
    mov ax, bp                      ; horizontal arm
    sub ax, di
    mov bx, [fp_by]
    add bx, 2
    mov cx, di
    add cx, di
    inc cx
    mov dx, 1
    call tc_fill
    mov ax, bp                      ; vertical arm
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
; fp_glyph: draws the F, di = how far it is pushed down and right (1 for the shadow), si = colour
; ---
fp_glyph:
    mov ax, [fp_fx]
    add ax, di
    mov bx, [fp_fy]
    add bx, di
    mov cx, [fp_s]
    mov dx, [fp_fh]
    call tc_fill                    ; stem
    mov cx, [fp_fw]
    mov dx, [fp_s]
    call tc_fill                    ; top bar
    mov dx, [fp_fh]
    sub dx, [fp_s]
    shr dx, 1
    add bx, dx                      ; middle bar sits halfway down
    mov cx, [fp_fw]
    dec cx
    mov dx, [fp_s]
    shr dx, 1
    sub cx, dx                      ; a bit shorter than the top bar
    mov dx, [fp_s]
    call tc_fill
    ret

; ---
; draw_fuel_flash: small green FULL near the top for a moment after a can is picked up
; call it with the other hud drawing, after the hood
; ---
draw_fuel_flash:
    cmp byte [fp_flash], 0
    je dff_done
    pusha
    mov si, fp_full_txt
    mov ax, 148
    mov bx, 24
    mov dx, 0x0A
    call draw_tiny_outlined
    popa
dff_done:
    ret

; ---
; data
; ---
fuel_cost   dw FP_COST_0        ; speed needed to burn 1 percent, read by update_hud_state
fp_active   db 0                ; 1 while a can is on the road
fp_lane     db 1
fp_z        dw 0
fp_wait     dw FP_WAIT_FIRST    ; road left before the next can shows up
fp_idx      db 0                ; where we are in the gap and lane tables
fp_streak   db 0                ; cans picked up in a row, 0 to 3
fp_flash    db 0                ; frames left of the FULL text
fp_blink    db 0

; the cans spread over all three lanes, gaps change so it never feels like a metronome
; at 78 km/h a gap of 10000 is about 7 seconds
fp_lane_tab db 2, 0, 1, 1, 0, 2
fp_gap_tab  dw 8000, 11000, 9000, 13000, 7500, 12000
fp_cost_tab dw FP_COST_0, FP_COST_1, FP_COST_2, FP_COST_3

fp_full_txt db "FULL", 0

; the look, 16 words each: outline, shade, body, light, top face, side face,
; F, F flashing, F shadow, glow, glow flashing, cap, cap shade, kind (0 can, 1 crate), hazard band, spare
fp_types:
    dw 0x10, 0x12, 0x14, 0x18, 0x1E, 0x11, 0x2C, 0x0F, 0x10, 0x74, 0x2C, 0x2C, 0x74, 0, 0, 0   ; black can
fp_type db 0                    ; only one look, the black jerry can

; colours of the look that is being drawn, filled by fp_load_pal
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

; working values for the can that is being drawn
fp_t    dw 0
fp_yb   dw 0
fp_yt   dw 0
fp_w    dw 0
fp_xm   dw 0
fp_xl   dw 0
fp_neck dw 0
fp_by   dw 0
fp_bh   dw 0
fp_oy   dw 0                    ; rows of top face
fp_sd   dw 0                    ; columns of side face
fp_dr   dw 0                    ; which side shows, 1 right, -1 left, 0 none
fp_ox   dw 0
fp_aox  dw 0
fp_hs   dw 0
fp_lo   dw 0
fp_hw   dw 0                    ; handle
fp_hx   dw 0
fp_sw   dw 0                    ; spout
fp_sx   dw 0
fp_over dw 0
fp_cap  dw 0
fp_fh   dw 0                    ; the F
fp_fw   dw 0
fp_fx   dw 0
fp_fy   dw 0
fp_s    dw 0
fp_lh   dw 0                    ; scratch for the plate and the hazard band
fp_c1   dw 0                    ; flashing colours
fp_c2   dw 0
