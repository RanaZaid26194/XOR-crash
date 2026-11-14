[org 0x0100]
    jmp start

; ---
; phase 1 screen element placeholders
; ---

; 1. time bar at the top left
draw_time_bar:
    ret

; 3. road surface and white lane dividers
draw_road_lanes:
    ret

; 4. traffic cars on the road
draw_traffic:
    ret

; 5. car bonnet and dashboard
draw_bonnet:
    ret

; ---
; main program entry
; ---

start:
    ; switch video to 320x200 vga mode 13h
    mov ax, 0x0013
    int 0x10

    ; call our phase 1 screen elements
    ; world first, then the hud on top so nothing gets painted over
    call draw_road_lanes
    call draw_traffic
    call draw_bonnet
    call draw_time_bar
    call draw_dist_score
    call draw_speed_box
    call draw_fuel_bar
    call draw_steering_wheel

    ; wait until a key is pressed
    mov ah, 0x00
    int 0x16

    ; switch back to 80x25 standard text mode
    mov ax, 0x0003
    int 0x10

    ; exit program cleanly back to dos
    mov ax, 0x4c00
    int 0x21

; ---
; shared files, kept after the exit code so they never run by accident
; ---
%include "src/gfx.asm"
%include "src/font.asm"
%include "src/hud.asm"