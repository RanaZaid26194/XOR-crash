; input.asm - keyboard handling (Ahsan)
; poll_keyboard is called once per frame from the main game loop
; returns with carry set if esc was pressed, carry clear otherwise
; uses player_speed, player_lane, game_state and collision_flag from main.asm

; set when the player holds down at speed 0, cleared as soon as up is pressed
; in parking it also tells update_parking_motion to drive backwards
reverse_flag    db 0

; parking controls (Phase 3, part 2)
; PARK_SPEED_CAP is the top speed in parking, forward and reverse (highway forward keeps 120)
; REV_MAX_HW is the top reverse speed in highway
; player_speed is always the size of the speed, reverse_flag tells the direction
PARK_SPEED_CAP  equ 20
REV_MAX_HW      equ 40

; pedal state for the hud: 1 while the key is physically held down
; the bios buffer only tells about presses, so the real key down / key up codes are
; read straight from the keyboard port (0x60): make code = pressed, break code = released
; up arrow 0x48 / 0xC8, space 0x39 / 0xB9
pedal_acc       db 0
pedal_brk       db 0

; how far each pedal is pushed in right now, 0 (up) to PED_DEPTH (all the way down)
; it glides there a bit every frame (ped_animate), hud.asm draws the pedals from these
; PED_DEPTH is how deep a pedal goes in pixels, bigger = deeper (4 to 6 looks right)
PED_DEPTH       equ 5
pedal_acc_pos   db 0
pedal_brk_pos   db 0

; steering wheel for the hud, same idea as the pedals: real key down / key up from port 0x60
; left arrow 0x4B / 0xCB, right arrow 0x4D / 0xCD
; whl_key  = which arrow is held right now (0 none, 1 left, 2 right)
; whl_turn = what the wheel shows (0 straight, 1 left, 2 right), hud.asm reads this one
; a lane change is only a quick tap, so the wheel stays turned for WHL_HOLD more frames
; after the key is let go, or you would barely see it move (0 = straight right away)
WHL_HOLD        equ 10
whl_key         db 0
whl_turn        db 0
whl_hold        db 0

; ---
; scan_pedals: once per frame, updates pedal_acc, pedal_brk and whl_key
; the port always holds the last key event, so a state only changes when its own
; make or break code is the last thing that happened
; nothing is shown as pressed once the round is over
; then park_controls and ped_animate run
; ---
scan_pedals:
    push ax

    cmp byte [game_state], 0
    jne scp_clear

    in al, 0x60
    cmp al, 0x48
    jne scp_not_up
    mov byte [pedal_acc], 1
    jmp scp_done
scp_not_up:
    cmp al, 0xC8
    jne scp_not_up_rel
    mov byte [pedal_acc], 0
    jmp scp_done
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
    cmp byte [whl_key], 1       ; only let go if it was this one that was held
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
; whl_update: once per frame, turns whl_key into whl_turn
; while an arrow is held the wheel follows it, after that it waits WHL_HOLD frames
; and then goes back to straight
; ---
whl_update:
    push ax
    mov al, [whl_key]
    cmp al, 0
    je wu_free
    mov [whl_turn], al
    mov byte [whl_hold], WHL_HOLD
    jmp wu_done
wu_free:
    cmp byte [whl_hold], 0
    je wu_straight
    dec byte [whl_hold]         ; still showing the last turn
    jmp wu_done
wu_straight:
    mov byte [whl_turn], 0
wu_done:
    pop ax
    ret

; ---
; park_controls: once per frame, parking only (game_mode = 2)
; steer_dir follows the held arrow (-1 left, +1 right, 0 none)
; steer_dir is zero in every other mode and when the round is over
; (reverse is done by the Down key in poll_keyboard, same as Up for forward)
; ---
park_controls:
    push ax
    mov byte [steer_dir], 0
    cmp byte [game_mode], 2
    jne pkc_done
    cmp byte [game_state], 0
    jne pkc_done

    mov al, [whl_key]           ; sideways steering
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
; ped_animate: once per frame, moves pedal_acc_pos and pedal_brk_pos one step
; towards PED_DEPTH (key held) or 0 (key released)
; ---
ped_animate:
    push ax
    push cx
    push di

    xor al, al                  ; target for the accelerator
    cmp byte [pedal_acc], 0
    je pa_acc
    mov al, PED_DEPTH
pa_acc:
    mov di, pedal_acc_pos
    call ped_ease

    xor al, al                  ; target for the brake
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
; ped_ease: AL = target, DI = the position byte to move
; pressing goes down fast and slows near the bottom (half of what is left, rounded up),
; releasing comes back up one pixel a frame, so it looks like the pedal springs back
; ---
ped_ease:
    mov ah, [di]
    cmp ah, al
    je pe_done
    jb pe_press
    dec ah                      ; releasing, one pixel up
    jmp pe_store
pe_press:
    mov cl, al
    sub cl, ah                  ; what is left to go
    inc cl
    shr cl, 1                   ; half of it, rounded up (at least 1)
    add ah, cl
pe_store:
    mov [di], ah
pe_done:
    ret

; ---
; non-blocking keyboard polling
; empties the whole bios buffer every frame, so holding a key never lags behind
; once the round is over (victory, game over or parked) the keys are still taken out of the
; buffer, but only esc does anything (carry set, the main loop returns to the menu)
; in parking, Left / Right steer sideways through park_controls (held state), not lanes
; ---
poll_keyboard:
    call scan_pedals            ; pedal pressed look for the hud
    push ax
poll_key_next:
    mov ah, 0x01                ; anything waiting in the buffer?
    int 0x16
    jnz poll_key_avail
    jmp poll_key_done
poll_key_avail:
    mov ah, 0x00                ; take the key out
    int 0x16

    cmp al, 27                  ; esc always works
    jne pke_not_esc
    jmp poll_key_esc
pke_not_esc:

    cmp byte [game_state], 0    ; round is over, throw the key away (only esc works)
    jne poll_key_next

    cmp ah, 0x48                ; up arrow: accelerate
    je key_up_accel
    cmp al, 0x20                ; space: brake
    je key_space_brake
    cmp ah, 0x50                ; down arrow: reverse
    je key_down_reverse
    cmp ah, 0x4B                ; left arrow: lane left
    jne pke_not_left
    jmp key_left_lane
pke_not_left:
    cmp ah, 0x4D                ; right arrow: lane right
    jne poll_key_next
    jmp key_right_lane

key_up_accel:
    cmp byte [reverse_flag], 0
    je kua_forward
    mov ax, [player_speed]      ; reversing: up slows the reverse down
    sub ax, 5
    jg key_set_speed
    xor ax, ax                  ; stopped, next up goes forward
    mov byte [reverse_flag], 0
    jmp key_set_speed
kua_forward:
    mov ax, [player_speed]
    add ax, 5
    cmp byte [game_mode], 2
    jne key_cap_hw
    cmp ax, PARK_SPEED_CAP
    jle key_set_speed
    mov ax, PARK_SPEED_CAP      ; parking cap
    jmp key_set_speed
key_cap_hw:
    cmp ax, 120
    jle key_set_speed
    mov ax, 120                 ; highway cap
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
    cmp byte [collision_flag], 0 ; not in the middle of a crash
    jne poll_key_next
    cmp byte [reverse_flag], 0
    jne kdr_back                ; already reversing, go faster
    cmp word [player_speed], 0
    jne kdr_slow                ; moving forward, down slows it
    mov byte [reverse_flag], 1  ; standing still, start reversing
kdr_back:
    mov ax, [player_speed]
    add ax, 5
    cmp byte [game_mode], 2
    jne kdr_cap_hw
    cmp ax, PARK_SPEED_CAP
    jle kdr_set
    mov ax, PARK_SPEED_CAP      ; parking cap
    jmp kdr_set
kdr_cap_hw:
    cmp ax, REV_MAX_HW
    jle kdr_set
    mov ax, REV_MAX_HW          ; highway reverse cap
    jmp kdr_set
kdr_slow:
    mov ax, [player_speed]
    sub ax, 5
    jge kdr_set
    xor ax, ax                  ; floor at 0
kdr_set:
    mov [player_speed], ax
    jmp poll_key_next

key_left_lane:
    cmp byte [game_mode], 2     ; parking steers sideways, no lanes
    je poll_key_next
    cmp byte [player_lane], 0
    jle poll_key_next           ; already in the left lane
    dec byte [player_lane]
    jmp poll_key_next

key_right_lane:
    cmp byte [game_mode], 2
    je poll_key_next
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

; ---
; poll_menu_keys: called every frame while the menu is on screen (game_mode = 0)
; 1 = highway, 2 = parking, both start a fresh level through reset_level (main.asm)
; every other key is thrown away, esc comes back with carry set so the caller can exit
; the buffer is emptied fully so a key pressed in the menu never leaks into the level
; ---
poll_menu_keys:
    push ax
pmk_next:
    mov ah, 0x01                ; anything waiting?
    int 0x16
    jz pmk_done                 ; buffer is empty
    mov ah, 0x00                ; take it out
    int 0x16

    cmp al, 27                  ; esc
    je pmk_esc
    cmp al, '1'
    je pmk_highway
    cmp al, '2'
    je pmk_parking
    jmp pmk_next                ; anything else, ignore

pmk_highway:
    mov byte [game_mode], 1
    jmp pmk_start
pmk_parking:
    mov byte [game_mode], 2
pmk_start:
    call mn_leave               ; give the world variables back
    call reset_level            ; fresh world and fresh hud
    call pmk_flush              ; drop whatever is left in the buffer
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

; throws away every key still sitting in the bios buffer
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