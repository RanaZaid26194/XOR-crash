; pickup.asm - fuel cans on the road (Ahsan)
; a red jerry can with a yellow F comes down the road, drive into it and the tank is full again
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
    jne ufp_done                    ; round is over, the road stands still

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
; sizes of the can from t (same idea as the cars)
; bottom row = 32 + t, width = 7 t / 36 (about a third of a lane), height = width * 5 / 4
; the top fifth is the cap and the handle, the rest is the body
; ---
fp_geometry:
    mov ax, [fp_t]
    add ax, 32
    mov [fp_yb], ax

    mov ax, [fp_t]
    mulc 7
    divc 36
    mov bx, 4
    call tc_atleast                 ; never thinner than 4 px
    mov [fp_w], ax

    mov cx, ax
    shr cx, 1
    shr cx, 1
    add ax, cx
    mov [fp_h], ax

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
    mov [fp_xl], bx

    mov ax, [fp_yb]
    sub ax, [fp_h]
    mov [fp_yt], ax

    mov ax, [fp_h]
    divc 5
    mov bx, 2
    call tc_atleast
    mov [fp_neck], ax               ; cap and handle height

    add ax, [fp_yt]
    mov [fp_by], ax                 ; first row of the body
    mov ax, [fp_h]
    sub ax, [fp_neck]
    mov [fp_bh], ax

    mov ax, [fp_w]                  ; cap and handle width, w / 4 but at least 2
    shr ax, 1
    shr ax, 1
    mov bx, 2
    call tc_atleast
    mov [fp_cw], ax

    mov ax, [fp_bh]                 ; yellow band across the middle of the body
    divc 3
    mov bx, 1
    call tc_atleast
    mov [fp_lh], ax
    mov ax, [fp_bh]
    divc 3
    add ax, [fp_by]
    mov [fp_ly], ax
    ret

; ---
; the can itself, everything goes through tc_fill (it clips and skips empty sizes)
; ---
fp_paint:
    ; shadow on the road
    mov ax, [fp_xl]
    dec ax
    mov bx, [fp_yb]
    dec bx
    mov cx, [fp_w]
    add cx, 2
    mov dx, 2
    mov si, 0x15
    call tc_fill

    ; body
    mov ax, [fp_xl]
    mov bx, [fp_by]
    mov cx, [fp_w]
    mov dx, [fp_bh]
    mov si, 0x28
    call tc_fill

    ; light on the left side
    mov ax, [fp_xl]
    inc ax
    mov bx, [fp_by]
    inc bx
    mov cx, 1
    mov dx, [fp_bh]
    sub dx, 2
    mov si, 0x40
    call tc_fill

    ; shade on the right side
    mov ax, [fp_xl]
    add ax, [fp_w]
    dec ax
    mov bx, [fp_by]
    mov cx, 1
    mov dx, [fp_bh]
    mov si, 0x04
    call tc_fill

    ; yellow band, flips to white every few frames so it catches the eye
    mov si, 0x0E
    test byte [fp_blink], 8
    jz dfp_band_col
    mov si, 0x0F
dfp_band_col:
    mov ax, [fp_xl]
    inc ax
    mov bx, [fp_ly]
    mov cx, [fp_w]
    sub cx, 3
    mov dx, [fp_lh]
    call tc_fill

    ; black F on the band, only when the can is close enough to have room for it
    cmp word [fp_lh], 7
    jl dfp_f_done
    mov ax, [fp_lh]
    sub ax, 2
    mov [fp_fh], ax
    mulc 3
    divc 5
    mov bx, 3
    call tc_atleast
    mov [fp_fw], ax
    shr ax, 1
    mov bx, [fp_xm]
    sub bx, ax
    mov [fp_fx], bx

    mov ax, [fp_fx]                 ; stem
    mov bx, [fp_ly]
    inc bx
    mov cx, 1
    mov dx, [fp_fh]
    mov si, 0x00
    call tc_fill

    mov ax, [fp_fx]                 ; top bar
    mov bx, [fp_ly]
    inc bx
    mov cx, [fp_fw]
    mov dx, 1
    mov si, 0x00
    call tc_fill

    mov ax, [fp_fh]                 ; middle bar, a bit shorter than the top one
    shr ax, 1
    mov bx, [fp_ly]
    inc bx
    add bx, ax
    mov ax, [fp_fx]
    mov cx, [fp_fw]
    dec cx
    mov dx, 1
    mov si, 0x00
    call tc_fill
dfp_f_done:

    ; white cap on the top left
    mov ax, [fp_w]
    divc 6
    add ax, [fp_xl]
    inc ax
    mov bx, [fp_yt]
    mov cx, [fp_cw]
    mov dx, [fp_neck]
    inc dx
    mov si, 0x0F
    call tc_fill

    ; black handle on the top right
    mov ax, [fp_xl]
    add ax, [fp_w]
    sub ax, [fp_cw]
    sub ax, 2
    mov bx, [fp_yt]
    mov cx, [fp_cw]
    mov dx, [fp_neck]
    mov si, 0x00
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

; working values for the can that is being drawn
fp_t    dw 0
fp_yb   dw 0
fp_yt   dw 0
fp_w    dw 0
fp_h    dw 0
fp_xm   dw 0
fp_xl   dw 0
fp_neck dw 0
fp_by   dw 0
fp_bh   dw 0
fp_cw   dw 0
fp_lh   dw 0
fp_ly   dw 0
fp_fh   dw 0
fp_fw   dw 0
fp_fx   dw 0