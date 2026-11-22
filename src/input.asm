; input.asm - keyboard handling (Ahsan)
; poll_keyboard is called once per frame from the main game loop
; returns with carry set if esc was pressed, carry clear otherwise
; uses player_speed, player_lane, game_state and collision_flag from main.asm

; set when the player holds down at speed 0, cleared as soon as up is pressed
; nothing reads it yet, it is just here so the road code can pick it up later
reverse_flag    db 0

; ---
; non-blocking keyboard polling
; empties the whole bios buffer every frame, so holding a key never lags behind
; once the round is over (victory or game over) the keys are still taken out of the
; buffer, but only esc does anything
; ---
poll_keyboard:
    push ax
poll_key_next:
    mov ah, 0x01                ; anything waiting in the buffer?
    int 0x16
    jz poll_key_done            ; zf set means the buffer is empty
    mov ah, 0x00                ; take the key out
    int 0x16

    cmp al, 27                  ; esc always works
    je poll_key_esc

    cmp byte [game_state], 0    ; round is over, throw the key away
    jne poll_key_next

    cmp ah, 0x48                ; up arrow: accelerate
    je key_up_accel
    cmp al, 0x20                ; space: brake
    je key_space_brake
    cmp ah, 0x50                ; down arrow: reverse
    je key_down_reverse
    cmp ah, 0x4B                ; left arrow: lane left
    je key_left_lane
    cmp ah, 0x4D                ; right arrow: lane right
    je key_right_lane
    jmp poll_key_next

key_up_accel:
    mov byte [reverse_flag], 0  ; going forward again
    mov ax, [player_speed]
    add ax, 5
    cmp ax, 120
    jle key_set_speed
    mov ax, 120                 ; cap at 120
key_set_speed:
    mov [player_speed], ax
    jmp poll_key_next

key_space_brake:
    mov ax, [player_speed]
    sub ax, 8
    jge key_set_brake
    xor ax, ax                  ; floor at 0
key_set_brake:
    mov [player_speed], ax
    jmp poll_key_next

key_down_reverse:
    cmp word [player_speed], 0  ; only when the car is standing still
    jne poll_key_next
    cmp byte [collision_flag], 0 ; not in the middle of a crash
    jne poll_key_next
    mov byte [reverse_flag], 1
    jmp poll_key_next

key_left_lane:
    cmp byte [player_lane], 0
    jle poll_key_next           ; already in the left lane
    dec byte [player_lane]
    jmp poll_key_next

key_right_lane:
    cmp byte [player_lane], 2
    jge poll_key_next           ; already in the right lane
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