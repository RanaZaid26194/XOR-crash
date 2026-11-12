cpu 8086
org 100h

start:
    ; switch video to 320x200 vga mode 13h
    mov ax, 0013h
    int 10h

    ; call our phase 1 screen elements
    call draw_time_bar
    call draw_dist_score
    call draw_road_lanes
    call draw_traffic
    call draw_bonnet
    call draw_speed_box
    call draw_fuel_bar
    call draw_steering_wheel

    ; wait until a key is pressed
    mov ah, 00h
    int 16h

    ; switch back to 80x25 standard text mode
    mov ax, 0003h
    int 10h

    ; exit program cleanly back to dos
    mov ax, 4c00h
    int 21h

; ==========================================
; phase 1 screen element placeholders
; ==========================================

; 1. time bar at the top left
draw_time_bar:
    ret

; 2. distance and score display
draw_dist_score:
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

; 6. speed box showing current speed
draw_speed_box:
    ret

; 7. fuel gauge bar
draw_fuel_bar:
    ret

; 8. steering wheel on the right
draw_steering_wheel:
    ret