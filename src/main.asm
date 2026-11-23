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
    call init_backbuffer        ; hidden frame buffer, see gfx.asm

    ; switch video to 320x200 vga mode 13h
    mov ax, 0x0013
    int 0x10

    ; set custom palette colors (curb blends & horizon haze)
    call init_palette
    call init_road_depth        ; one time depth table for the lane dashes

    jmp game_loop               ; jump over the TEMP block below, it is data and a routine, not startup code

; ---
; TEMP: only here so I can test the menu before Zaid pushes his part
; delete this whole block (game_mode, reset_level, and the menu check at the top of the
; loop) when his main.asm with the real mode switch comes in
; ---
game_mode           db 0        ; 0 = menu, 1 = highway, 2 = parking

reset_level:
    mov word [player_speed], 78
    mov byte [player_lane], 1
    mov byte [collision_flag], 0
    call reset_hud_state
    ret

game_loop:
    cmp byte [game_mode], 0     ; TEMP menu check
    jne gl_play
    call draw_menu
    call poll_menu_keys
    jc game_exit                ; esc in the menu leaves the game
    call present
    jmp game_loop
gl_play:

    ; 1. non-blocking keyboard input
    call poll_keyboard
    jc game_exit                ; carry set means esc was pressed

    ; 2. update 3d world simulation
    call update_road_scroll
    call update_traffic
    call update_player_lane
    call check_collision
    call update_hud_state       ; fuel and time drain
    call update_fuel_pickup     ; fuel can on the road, refills the tank

    ; 3. render frame into the back buffer (world first, then hud on top)
    call draw_road_lanes
    call draw_fuel_pickup       ; before the cars so they cover it, the hood covers its bottom
    call draw_traffic
    call draw_bonnet
    call draw_time_bar
    call draw_time_fill         ; real time bar, paints over the fixed one
    call draw_dist_score
    call draw_speed_box
    call draw_fuel_bar
    call draw_pedals
    call draw_indicators
    call draw_steering_wheel
    call draw_banner            ; end of round box, on top of everything
    call draw_fuel_flash        ; FULL text after a pickup, last so nothing covers it

    ; 4. show the finished frame: waits for the vertical retrace, then copies the buffer
    ; to the screen in one go, so the screen never shows a half drawn frame
    call present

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
; shared files, kept after the exit code so they never run by accident
; ---
%include "src/input.asm"
%include "src/gfx.asm"
%include "src/font.asm"
%include "src/scene.asm"
%include "src/pickup.asm"
%include "src/hud.asm"
%include "src/menu.asm"