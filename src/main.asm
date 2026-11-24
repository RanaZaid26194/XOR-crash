[org 0x0100]
    jmp start

; ---
; shared game state variables (Phase 2 & Phase 3)
; accessible across main.asm, scene.asm, hud.asm, menu.asm, input.asm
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
game_state          db 0        ; 0 = driving/play, 1 = victory, 2 = game over, 3 = parked
collision_flag      db 0        ; 1 = collision active
START_LIVES         equ 5
player_lives        db START_LIVES  ; lives left, every crash takes one, 0 = game over

; --- New Shared Game State Variables (Phase 3) ---
game_mode           db 0        ; 0 = Menu, 1 = Highway, 2 = Parking
park_x              dw 0        ; sideways position of the car in the lot (camera units)
park_z              dw 0        ; how far the car has driven into the lot
; reverse_flag is defined in input.asm
steer_dir           db 0        ; sideways steering in parking: -1 = left, 0 = none, +1 = right
park_hit            db 0        ; 1 = touching a parked car or cone
park_in_bay         db 0        ; 1 = whole car is inside the P bay
sensor_dist         dw 0        ; distance to the nearest object (0 = touching)

start:
    call init_backbuffer        ; hidden frame buffer, see gfx.asm

    ; switch video to 320x200 vga mode 13h
    mov ax, 0x0013
    int 0x10

    ; set custom palette colors (curb blends & horizon haze)
    call init_palette
    call init_road_depth        ; one time depth table for the lane dashes

game_loop:
    ; -------------------------------------------------------------
    ; Game Mode Dispatcher:
    ; Mode 0 = Start Menu
    ; Mode 1 = Highway Level (Phase 2)
    ; Mode 2 = Parking Level (Phase 3)
    ; All modes present their frame through the back buffer.
    ; -------------------------------------------------------------
    cmp byte [game_mode], 0
    jne gl_not_menu
    jmp mode_menu
gl_not_menu:
    cmp byte [game_mode], 2
    jne mode_highway
    jmp mode_parking

; =================================================================
; MODE 1: HIGHWAY LEVEL
; =================================================================
mode_highway:
    ; 1. non-blocking keyboard input
    call poll_keyboard
    jnc hw_no_esc
    jmp return_to_menu           ; esc inside level returns to start menu
hw_no_esc:

    ; 2. update 3d world simulation
    call update_road_scroll
    call update_traffic
    call update_road_scenery
    call update_player_lane
    call check_collision
    call update_hud_state       ; fuel and time drain
    call update_fuel_pickup     ; fuel can on the road, refills tank

    ; 3. render frame into the back buffer (world first, then hud on top)
    call draw_road_lanes
    call draw_fuel_pickup       ; before cars so they cover it, hood covers bottom
    call draw_road_scenery
    call draw_traffic
    call draw_bonnet
    call draw_time_bar
    call draw_time_fill         ; real time bar, paints over the fixed one
    call draw_dist_score
    call draw_lives
    call draw_speed_box
    call draw_fuel_bar
    call draw_pedals
    call draw_indicators
    call draw_steering_wheel
    call draw_banner            ; end of round box, on top of everything
    call draw_fuel_flash        ; FULL text after a pickup, last so nothing covers it

    ; 4. flip double buffer
    call present
    jmp game_loop

; =================================================================
; MODE 2: PARKING LEVEL
; =================================================================
mode_parking:
    ; 1. non-blocking keyboard input
    call poll_keyboard
    jnc pk_no_esc
    jmp return_to_menu           ; esc inside level returns to start menu
pk_no_esc:

    ; 2. update parking simulation (no fuel pickup in parking lot)
    call update_parking_motion  ; car crawl, reverse, steering
    call check_parking_collision ; obstacle collision, sensor dist, bay check
    call update_hud_state       ; fuel and time drain

    ; 3. render parking frame into back buffer
    call draw_parking_scene     ; parking lot, parked cars, cones, P bay
    call draw_bonnet
    call draw_time_bar
    call draw_time_fill
    call draw_dist_score
    call draw_lives
    call draw_speed_box
    call draw_fuel_bar
    call draw_gear_box
    call draw_pedals
    call draw_indicators
    call draw_steering_wheel
    call draw_parking_sensor
    call draw_parking_banner
    call draw_banner

    ; 4. flip double buffer
    call present
    jmp game_loop

; =================================================================
; MODE 0: START MENU
; =================================================================
mode_menu:
    call draw_menu              ; renders highway demo + XOR CRASH banner & level cards
    call poll_menu_keys         ; checks for '1', '2', or Esc
    jnc mn_no_esc
    jmp game_exit                ; esc in start menu exits to DOS
mn_no_esc:
    call present                ; flip double buffer
    jmp game_loop

; =================================================================
; LEVEL TRANSITION & RESET ROUTINES
; =================================================================
return_to_menu:
    mov byte [game_mode], 0     ; back to the start menu
    call reset_level            ; so the menu backdrop looks like it does at boot, no crash frame or old camera
    call pmk_flush              ; flush buffer so Esc from level never leaks into menu
    jmp game_loop

; called when a level starts (and when we go back to the menu), game_mode must be set already
; this one keeps every register and the flags, poll_menu_keys hands its carry back to the loop
; right after, and the cmp inside reset_world_state would otherwise leave carry set for mode 1
reset_level:
    pushf
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    call reset_world_state      ; Zaid: physics, camera, traffic, parking reset
    call reset_hud_state        ; Ahsan: fuel, time, score, dist, pedals, banner reset
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    popf
    ret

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