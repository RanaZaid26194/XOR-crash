;.\tools\nasm.exe -f bin src\test_hud.asm -o build\test_hud.com

[org 0x0100]
    jmp start

start:
    ; switch video to 320x200 vga mode 13h
    mov ax, 0x0013
    int 0x10

    ; set custom palette colors (curb blends & horizon haze)
    call init_palette

    ; call our phase 1 screen elements
    ; world first, then the hud on top so nothing gets painted over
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

    ; wait for key press
    mov ah, 0x00
    int 0x16

    ; switch back to 80x25 standard text mode
    mov ax, 0x0003
    int 0x10

    ; exit
    mov ax, 0x4c00
    int 0x21

; ---
; shared files, kept after the exit code so they never run by accident
; ---
%include "src/gfx.asm"
%include "src/font.asm"
%include "src/scene.asm"
%include "src/hud.asm"