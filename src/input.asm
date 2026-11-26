
; input.asm - keyboard handling (Ahsan)
; poll_keyboard is called once per frame from the main game loop
; returns with carry set if esc was pressed, clear otherwise

; Reverse direction flag
reverse_flag    db 0

; Speed limits
PARK_SPEED_CAP  equ 30
REV_MAX_HW      equ 40

; HUD pedal states (1 = pressed, 0 = released)
pedal_acc       db 0
pedal_brk       db 0

; Pedal animation positions
PED_DEPTH       equ 5
pedal_acc_pos   db 0
pedal_brk_pos   db 0

; Steering wheel HUD state
WHL_HOLD        equ 10
whl_key         db 0
whl_turn        db 0
whl_hold        db 0

; ---
; scan_pedals: reads key press/release scan codes for HUD
; then updates steering, parking controls and pedal animation
; ---
scan_pedals:
    push ax

    cmp byte [game_state], 0
    jne scp_clear

    ; Read the latest keyboard scan code from port 60h
    in al, 0x60

    ; Accelerator press/release
    cmp al, 0x48
    jne scp_not_up
    mov byte [pedal_acc], 1
    jmp scp_done

scp_not_up:
    cmp al, 0xC8
    jne scp_not_up_rel
    mov byte [pedal_acc], 0
    jmp scp_done

    ; Brake press/release
scp_not_up_rel:
    cmp al, 0x39
    jne scp_not_space
    mov byte [pedal_brk], 1
    jmp scp_done

scp_not_space:
    cmp al, 0xB9
    jne scp_not_brk_rel
    mov byte [pedal_brk], 0
    jmp scp_done

    ; Steering arrow press/release
scp_not_brk_rel:
    cmp al, 0x4B
    jne scp_not_left
    mov byte [whl_key], 1
    jmp scp_done

scp_not_left:
    cmp al, 0x4D
    jne scp_not_right
    mov byte [whl_key], 2
    jmp scp_done

scp_not_right:
    cmp al, 0xCB
    jne scp_not_left_rel
    cmp byte [whl_key], 1
    jne scp_done
    mov byte [whl_key], 0
    jmp scp_done

scp_not_left_rel:
    cmp al, 0xCD
    jne scp_done
    cmp byte [whl_key], 2
    jne scp_done
    mov byte [whl_key], 0
    jmp scp_done

scp_clear:
    ; Clear all pressed states when the round is over
    mov byte [pedal_acc], 0
    mov byte [pedal_brk], 0
    mov byte [whl_key], 0
    mov byte [whl_hold], 0

scp_done:
    call whl_update
    call park_controls
    call ped_animate
    pop ax
    ret

; ---
; whl_update: keeps the steering wheel turned briefly after key release
; ---
whl_update:
    push ax
    mov al, [whl_key]
    cmp al, 0
    je wu_free

    ; Follow the currently held steering key
    mov [whl_turn], al
    mov byte [whl_hold], WHL_HOLD
    jmp wu_done

wu_free:
    cmp byte [whl_hold], 0
    je wu_straight
    dec byte [whl_hold]
    jmp wu_done

wu_straight:
    mov byte [whl_turn], 0

wu_done:
    pop ax
    ret

; ---
; park_controls: converts held left/right keys into parking steering
; steer_dir = -1 left, +1 right, 0 none
; ---
park_controls:
    push ax
    mov byte [steer_dir], 0

    cmp byte [game_mode], 2
    jne pkc_done
    cmp byte [game_state], 0
    jne pkc_done

    mov al, [whl_key]
    cmp al, 1
    jne pkc_not_left
    mov byte [steer_dir], -1
    jmp pkc_done

pkc_not_left:
    cmp al, 2
    jne pkc_done
    mov byte [steer_dir], 1

pkc_done:
    pop ax
    ret

; ---
; ped_animate: smoothly moves pedals towards pressed or released position
; ---
ped_animate:
    push ax
    push cx
    push di

    ; Set accelerator target
    xor al, al
    cmp byte [pedal_acc], 0
    je pa_acc
    mov al, PED_DEPTH

pa_acc:
    mov di, pedal_acc_pos
    call ped_ease

    ; Set brake target
    xor al, al
    cmp byte [pedal_brk], 0
    je pa_brk
    mov al, PED_DEPTH

pa_brk:
    mov di, pedal_brk_pos
    call ped_ease

    pop di
    pop cx
    pop ax
    ret

; ---
; ped_ease: moves a pedal position towards its target
; pressing moves down faster; releasing moves up one pixel per frame
; AL = target, DI = pedal position
; ---
ped_ease:
    mov ah, [di]
    cmp ah, al
    je pe_done
    jb pe_press

    dec ah
    jmp pe_store

pe_press:
    mov cl, al
    sub cl, ah
    inc cl
    shr cl, 1
    add ah, cl

pe_store:
    mov [di], ah

pe_done:
    ret

; ---
; poll_keyboard: non-blocking keyboard input
; clears the BIOS buffer every frame; only ESC works after the round ends
; ---
poll_keyboard:
    call scan_pedals
    push ax

poll_key_next:
    ; Check whether a key is waiting in the BIOS buffer
    mov ah, 0x01
    int 0x16
    jnz poll_key_avail
    jmp poll_key_done

poll_key_avail:
    ; Read and remove the key from the buffer
    mov ah, 0x00
    int 0x16

    cmp al, 27
    jne pke_not_esc
    jmp poll_key_esc

pke_not_esc:
    cmp byte [game_state], 0
    jne poll_key_next

    ; Check the pressed key
    cmp ah, 0x48
    je key_up_accel
    cmp al, 0x20
    je key_space_brake
    cmp ah, 0x50
    je key_down_reverse
    cmp ah, 0x4B
    jne pke_not_left
    jmp key_left_lane

pke_not_left:
    cmp ah, 0x4D
    jne poll_key_next
    jmp key_right_lane

key_up_accel:
    ; If reversing, Up slows down reverse; at zero it switches to forward
    cmp byte [reverse_flag], 0
    je kua_forward

    mov ax, [player_speed]
    sub ax, 5
    jg key_set_speed
    xor ax, ax
    mov byte [reverse_flag], 0
    jmp key_set_speed

kua_forward:
    ; Increase forward speed with a mode-specific speed limit
    mov ax, [player_speed]
    add ax, 5
    cmp byte [game_mode], 2
    jne key_cap_hw

    cmp ax, PARK_SPEED_CAP
    jle key_set_speed
    mov ax, PARK_SPEED_CAP
    jmp key_set_speed

key_cap_hw:
    cmp ax, 120
    jle key_set_speed
    mov ax, 120

key_set_speed:
    mov [player_speed], ax
    jmp poll_key_next

key_space_brake:
    ; Brake reduces speed but never allows it below zero
    mov ax, [player_speed]
    sub ax, 8
    jge key_set_brake
    xor ax, ax

key_set_brake:
    mov [player_speed], ax
    jmp poll_key_next

key_down_reverse:
    ; Reverse is only allowed in parking and outside a collision
    cmp byte [collision_flag], 0
    jne poll_key_next
    cmp byte [game_mode], 2
    jne poll_key_next

    cmp byte [reverse_flag], 0
    jne kdr_back

    cmp word [player_speed], 0
    jne kdr_slow
    mov byte [reverse_flag], 1

kdr_back:
    ; Increase reverse speed up to the parking speed limit
    mov ax, [player_speed]
    add ax, 5
    cmp ax, PARK_SPEED_CAP
    jle kdr_set
    mov ax, PARK_SPEED_CAP
    jmp kdr_set

kdr_slow:
    ; If moving forward, Down slows the car first
    mov ax, [player_speed]
    sub ax, 5
    jge kdr_set
    xor ax, ax

kdr_set:
    mov [player_speed], ax
    jmp poll_key_next

key_left_lane:
    ; Parking uses sideways steering instead of lane changes
    cmp byte [game_mode], 2
    je poll_key_next
    cmp byte [player_lane], 0
    jle poll_key_next
    dec byte [player_lane]
    jmp poll_key_next

key_right_lane:
    cmp byte [game_mode], 2
    je poll_key_next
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
; poll_menu_keys: reads menu input
; 1 = highway, 2 = parking, ESC = exit
; ---
poll_menu_keys:
    push ax

pmk_next:
    mov ah, 0x01
    int 0x16
    jz pmk_done

    mov ah, 0x00
    int 0x16

    cmp al, 27
    je pmk_esc
    cmp al, '1'
    je pmk_highway
    cmp al, '2'
    je pmk_parking
    jmp pmk_next

pmk_highway:
    mov byte [game_mode], 1
    jmp pmk_start

pmk_parking:
    mov byte [game_mode], 2

pmk_start:
    ; Restore world values and prepare a fresh level
    call mn_leave
    call reset_level
    call pmk_flush
    pop ax
    clc
    ret

pmk_esc:
    pop ax
    stc
    ret

pmk_done:
    pop ax
    clc
    ret

; Remove any remaining keys from the BIOS buffer
pmk_flush:
    push ax

pmf_loop:
    mov ah, 0x01
    int 0x16
    jz pmf_done

    mov ah, 0x00
    int 0x16
    jmp pmf_loop

pmf_done:
    pop ax
    ret
