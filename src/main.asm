[org 0x0100]
    jmp start

; ---
; shared game state variables (Phase 2)
; accessible by main.asm, scene.asm, hud.asm
; ---
player_speed        dw 78       ; forward speed in km/h (starts at 78 matching Phase 1 speed box)
player_lane         db 1        ; current lane: 0 = left, 1 = center, 2 = right
player_x_offset     dw 0        ; visual camera shift for lane view
road_scroll_phase   dw 0        ; lane dash scrolling phase (0..15)
road_scroll_accum   dw 0        ; sub-frame speed accumulator
distance_m          dw 0        ; distance covered in meters (0..1000)
player_score        dw 0        ; current player score
fuel_level          dw 100      ; remaining fuel percentage (0..100)
time_remaining      dw 100      ; remaining time percentage (0..100)
game_state          db 0        ; 0 = driving, 1 = victory, 2 = game over
collision_flag      db 0        ; 1 = collision active

start:
    ; switch video to 320x200 vga mode 13h
    mov ax, 0x0013
    int 0x10

    ; set custom palette colors (curb blends & horizon haze)
    call init_palette
    call init_road_depth        ; one time depth table for the lane dashes

game_loop:
    ; 1. synchronize with vga vertical retrace to prevent flicker and cap frame rate
    call wait_vsync

    ; 2. non-blocking keyboard input
    call poll_keyboard
    jc game_exit                ; carry set means esc was pressed

    ; 3. update 3d world simulation
    call update_road_scroll
    call update_traffic
    call update_player_lane
    call check_collision

    ; 4. render frame (world first, then hud on top)
    call draw_road_lanes
    call draw_traffic
    call draw_bonnet
    call draw_time_bar
    call draw_dist_score
    call draw_speed_box
    call draw_fuel_bar
    call draw_pedals
    call draw_indicators
    call draw_steering_wheel

    jmp game_loop

game_exit:
    ; switch back to 80x25 standard text mode
    mov ax, 0x0003
    int 0x10

    ; exit to dos
    mov ax, 0x4c00
    int 0x21

; ---
; frame synchronization: wait for vertical blank
; prevents screen tearing and regulates game loop
; ---
wait_vsync:
    push dx
    push ax
    mov dx, 0x03DA
vsync_wait_end:
    in al, dx
    test al, 0x08
    jnz vsync_wait_end
vsync_wait_start:
    in al, dx
    test al, 0x08
    jz vsync_wait_start
    pop ax
    pop dx
    ret

; ---
; non-blocking keyboard polling
; reads every key waiting in the bios buffer, not just one, so holding a key never lags behind
; returns with carry set if esc was pressed, carry clear otherwise
; ---
poll_keyboard:
    push ax
poll_key_next:
    mov ah, 0x01                ; any key waiting?
    int 0x16
    jz poll_key_done            ; zf set = buffer empty
    mov ah, 0x00                ; take it out of the buffer
    int 0x16

    cmp al, 27                  ; esc
    je poll_key_esc

    cmp ah, 0x48                ; up arrow: accelerate
    je key_up_accel
    cmp ah, 0x50                ; down arrow: brake
    je key_down_brake
    cmp al, 0x20                ; space: brake
    je key_down_brake
    cmp ah, 0x4B                ; left arrow: lane left
    je key_left_lane
    cmp ah, 0x4D                ; right arrow: lane right
    je key_right_lane
    jmp poll_key_next

key_up_accel:
    mov ax, [player_speed]
    add ax, 4
    cmp ax, 120
    jle key_set_speed
    mov ax, 120
key_set_speed:
    mov [player_speed], ax
    jmp poll_key_next

key_down_brake:
    mov ax, [player_speed]
    sub ax, 6
    jge key_set_brake
    xor ax, ax
key_set_brake:
    mov [player_speed], ax
    jmp poll_key_next

key_left_lane:
    cmp byte [player_lane], 0
    jle poll_key_next
    dec byte [player_lane]
    jmp poll_key_next

key_right_lane:
    cmp byte [player_lane], 2
    jge poll_key_next
    inc byte [player_lane]
    jmp poll_key_next

poll_key_esc:
    pop ax
    stc
    ret

poll_key_done:
    pop ax
    clc
    ret

; ---
; shared files, kept after the exit code so they never run by accident
; ---
%include "src/gfx.asm"
%include "src/font.asm"
%include "src/scene.asm"
%include "src/hud.asm"
