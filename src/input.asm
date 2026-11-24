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
PARK_SPEED_CAP  equ 30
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
    ; Save the register value so this routine can restore it before returning.
    push ax

    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_state], 0
    ; Jump when the compared values are not equal.
    jne scp_clear

    ; Read the keyboard controller scan code from port 60h to detect key press/release.
    in al, 0x60
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0x48
    ; Jump when the compared values are not equal.
    jne scp_not_up
    ; Update the pressed state or animated position of the HUD pedal.
    mov byte [pedal_acc], 1
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_up:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0xC8
    ; Jump when the compared values are not equal.
    jne scp_not_up_rel
    ; Update the pressed state or animated position of the HUD pedal.
    mov byte [pedal_acc], 0
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_up_rel:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0x39
    ; Jump when the compared values are not equal.
    jne scp_not_space
    ; Update the pressed state or animated position of the HUD pedal.
    mov byte [pedal_brk], 1
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_space:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0xB9
    ; Jump when the compared values are not equal.
    jne scp_not_brk_rel
    ; Update the pressed state or animated position of the HUD pedal.
    mov byte [pedal_brk], 0
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_brk_rel:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0x4B
    ; Jump when the compared values are not equal.
    jne scp_not_left
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_key], 1
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_left:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0x4D
    ; Jump when the compared values are not equal.
    jne scp_not_right
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_key], 2
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_right:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0xCB
    ; Jump when the compared values are not equal.
    jne scp_not_left_rel
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [whl_key], 1       ; only let go if it was this one that was held
    ; Jump when the compared values are not equal.
    jne scp_done
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_key], 0
    ; Continue execution at the selected label.
    jmp scp_done
scp_not_left_rel:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0xCD
    ; Jump when the compared values are not equal.
    jne scp_done
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [whl_key], 2
    ; Jump when the compared values are not equal.
    jne scp_done
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_key], 0
    ; Continue execution at the selected label.
    jmp scp_done

scp_clear:
    ; Update the pressed state or animated position of the HUD pedal.
    mov byte [pedal_acc], 0
    ; Update the pressed state or animated position of the HUD pedal.
    mov byte [pedal_brk], 0
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_key], 0
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_hold], 0

scp_done:
    ; Run the helper routine, then continue at the next instruction.
    call whl_update
    ; Run the helper routine, then continue at the next instruction.
    call park_controls
    ; Run the helper routine, then continue at the next instruction.
    call ped_animate
    ; Restore the register value saved earlier.
    pop ax
    ; Return to the instruction after the caller’s CALL.
    ret

; ---
; whl_update: once per frame, turns whl_key into whl_turn
; while an arrow is held the wheel follows it, after that it waits WHL_HOLD frames
; and then goes back to straight
; ---
whl_update:
    ; Save the register value so this routine can restore it before returning.
    push ax
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov al, [whl_key]
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0
    ; Jump when the compared values are equal.
    je wu_free
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov [whl_turn], al
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_hold], WHL_HOLD
    ; Continue execution at the selected label.
    jmp wu_done
wu_free:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [whl_hold], 0
    ; Jump when the compared values are equal.
    je wu_straight
    ; Decrease the value by one.
    dec byte [whl_hold]         ; still showing the last turn
    ; Continue execution at the selected label.
    jmp wu_done
wu_straight:
    ; Update the steering-wheel key/animation state shown by the HUD.
    mov byte [whl_turn], 0
wu_done:
    ; Restore the register value saved earlier.
    pop ax
    ; Return to the instruction after the caller’s CALL.
    ret

; ---
; park_controls: once per frame, parking only (game_mode = 2)
; steer_dir follows the held arrow (-1 left, +1 right, 0 none)
; steer_dir is zero in every other mode and when the round is over
; (reverse is done by the Down key in poll_keyboard, same as Up for forward)
; ---
park_controls:
    ; Save the register value so this routine can restore it before returning.
    push ax
    ; Copy the source value into the destination.
    mov byte [steer_dir], 0
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_mode], 2
    ; Jump when the compared values are not equal.
    jne pkc_done
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_state], 0
    ; Jump when the compared values are not equal.
    jne pkc_done

    ; Update the steering-wheel key/animation state shown by the HUD.
    mov al, [whl_key]           ; sideways steering
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 1
    ; Jump when the compared values are not equal.
    jne pkc_not_left
    ; Copy the source value into the destination.
    mov byte [steer_dir], -1
    ; Continue execution at the selected label.
    jmp pkc_done
pkc_not_left:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 2
    ; Jump when the compared values are not equal.
    jne pkc_done
    ; Copy the source value into the destination.
    mov byte [steer_dir], 1

pkc_done:
    ; Restore the register value saved earlier.
    pop ax
    ; Return to the instruction after the caller’s CALL.
    ret

; ---
; ped_animate: once per frame, moves pedal_acc_pos and pedal_brk_pos one step
; towards PED_DEPTH (key held) or 0 (key released)
; ---
ped_animate:
    ; Save the register value so this routine can restore it before returning.
    push ax
    ; Save the register value so this routine can restore it before returning.
    push cx
    ; Save the register value so this routine can restore it before returning.
    push di

    ; XOR the operands; XOR a register with itself is a quick way to set it to zero.
    xor al, al                  ; target for the accelerator
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [pedal_acc], 0
    ; Jump when the compared values are equal.
    je pa_acc
    ; Copy the source value into the destination.
    mov al, PED_DEPTH
pa_acc:
    ; Update the pressed state or animated position of the HUD pedal.
    mov di, pedal_acc_pos
    ; Run the helper routine, then continue at the next instruction.
    call ped_ease

    ; XOR the operands; XOR a register with itself is a quick way to set it to zero.
    xor al, al                  ; target for the brake
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [pedal_brk], 0
    ; Jump when the compared values are equal.
    je pa_brk
    ; Copy the source value into the destination.
    mov al, PED_DEPTH
pa_brk:
    ; Update the pressed state or animated position of the HUD pedal.
    mov di, pedal_brk_pos
    ; Run the helper routine, then continue at the next instruction.
    call ped_ease

    ; Restore the register value saved earlier.
    pop di
    ; Restore the register value saved earlier.
    pop cx
    ; Restore the register value saved earlier.
    pop ax
    ; Return to the instruction after the caller’s CALL.
    ret

; ---
; ped_ease: AL = target, DI = the position byte to move
; pressing goes down fast and slows near the bottom (half of what is left, rounded up),
; releasing comes back up one pixel a frame, so it looks like the pedal springs back
; ---
ped_ease:
    ; Copy the source value into the destination.
    mov ah, [di]
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ah, al
    ; Jump when the compared values are equal.
    je pe_done
    ; Jump when the unsigned destination is below the source.
    jb pe_press
    ; Decrease the value by one.
    dec ah                      ; releasing, one pixel up
    ; Continue execution at the selected label.
    jmp pe_store
pe_press:
    ; Copy the source value into the destination.
    mov cl, al
    ; Subtract the source value from the destination.
    sub cl, ah                  ; what is left to go
    ; Increase the value by one.
    inc cl
    ; Shift right to divide the value by two.
    shr cl, 1                   ; half of it, rounded up (at least 1)
    ; Add the source value to the destination.
    add ah, cl
pe_store:
    ; Copy the source value into the destination.
    mov [di], ah
pe_done:
    ; Return to the instruction after the caller’s CALL.
    ret

; ---
; non-blocking keyboard polling
; empties the whole bios buffer every frame, so holding a key never lags behind
; once the round is over (victory, game over or parked) the keys are still taken out of the
; buffer, but only esc does anything (carry set, the main loop returns to the menu)
; in parking, Left / Right steer sideways through park_controls (held state), not lanes
; ---
poll_keyboard:
    ; Run the helper routine, then continue at the next instruction.
    call scan_pedals            ; pedal pressed look for the hud
    ; Save the register value so this routine can restore it before returning.
    push ax
poll_key_next:
    ; Copy the source value into the destination.
    mov ah, 0x01                ; anything waiting in the buffer?
    ; Use BIOS keyboard service 16h; AH selects check-key or read-key operation.
    int 0x16
    ; Jump when the zero flag is clear.
    jnz poll_key_avail
    ; Continue execution at the selected label.
    jmp poll_key_done
poll_key_avail:
    ; Copy the source value into the destination.
    mov ah, 0x00                ; take the key out
    ; Use BIOS keyboard service 16h; AH selects check-key or read-key operation.
    int 0x16

    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 27                  ; esc always works
    ; Jump when the compared values are not equal.
    jne pke_not_esc
    ; Continue execution at the selected label.
    jmp poll_key_esc
pke_not_esc:

    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_state], 0    ; round is over, throw the key away (only esc works)
    ; Jump when the compared values are not equal.
    jne poll_key_next

    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ah, 0x48                ; up arrow: accelerate
    ; Jump when the compared values are equal.
    je key_up_accel
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 0x20                ; space: brake
    ; Jump when the compared values are equal.
    je key_space_brake
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ah, 0x50                ; down arrow: reverse
    ; Jump when the compared values are equal.
    je key_down_reverse
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ah, 0x4B                ; left arrow: lane left
    ; Jump when the compared values are not equal.
    jne pke_not_left
    ; Continue execution at the selected label.
    jmp key_left_lane
pke_not_left:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ah, 0x4D                ; right arrow: lane right
    ; Jump when the compared values are not equal.
    jne poll_key_next
    ; Continue execution at the selected label.
    jmp key_right_lane

key_up_accel:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [reverse_flag], 0
    ; Jump when the compared values are equal.
    je kua_forward
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov ax, [player_speed]      ; reversing: up slows the reverse down
    ; Subtract the source value from the destination.
    sub ax, 5
    ; Jump when the signed result is greater than zero.
    jg key_set_speed
    ; XOR the operands; XOR a register with itself is a quick way to set it to zero.
    xor ax, ax                  ; stopped, next up goes forward
    ; Copy the source value into the destination.
    mov byte [reverse_flag], 0
    ; Continue execution at the selected label.
    jmp key_set_speed
kua_forward:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov ax, [player_speed]
    ; Add the source value to the destination.
    add ax, 5
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_mode], 2
    ; Jump when the compared values are not equal.
    jne key_cap_hw
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ax, PARK_SPEED_CAP
    ; Jump when the signed result is less than or equal to zero.
    jle key_set_speed
    ; Copy the source value into the destination.
    mov ax, PARK_SPEED_CAP      ; parking cap
    ; Continue execution at the selected label.
    jmp key_set_speed
key_cap_hw:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ax, 120
    ; Jump when the signed result is less than or equal to zero.
    jle key_set_speed
    ; Copy the source value into the destination.
    mov ax, 120                 ; highway cap
key_set_speed:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov [player_speed], ax
    ; Continue execution at the selected label.
    jmp poll_key_next

key_space_brake:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov ax, [player_speed]
    ; Subtract the source value from the destination.
    sub ax, 8
    ; Jump when the signed result is greater than or equal to zero.
    jge key_set_brake
    ; XOR the operands; XOR a register with itself is a quick way to set it to zero.
    xor ax, ax                  ; floor at 0
key_set_brake:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov [player_speed], ax
    ; Continue execution at the selected label.
    jmp poll_key_next

key_down_reverse:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [collision_flag], 0 ; not in the middle of a crash
    ; Jump when the compared values are not equal.
    jne poll_key_next
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_mode], 2     ; only parking mode allows the back button / reverse!
    ; Jump when the compared values are not equal.
    jne poll_key_next
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [reverse_flag], 0
    ; Jump when the compared values are not equal.
    jne kdr_back                ; already reversing, go faster
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp word [player_speed], 0
    ; Jump when the compared values are not equal.
    jne kdr_slow                ; moving forward, down slows it
    ; Copy the source value into the destination.
    mov byte [reverse_flag], 1  ; standing still, start reversing
kdr_back:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov ax, [player_speed]
    ; Add the source value to the destination.
    add ax, 5
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp ax, PARK_SPEED_CAP
    ; Jump when the signed result is less than or equal to zero.
    jle kdr_set
    ; Copy the source value into the destination.
    mov ax, PARK_SPEED_CAP      ; parking cap
    ; Continue execution at the selected label.
    jmp kdr_set
kdr_slow:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov ax, [player_speed]
    ; Subtract the source value from the destination.
    sub ax, 5
    ; Jump when the signed result is greater than or equal to zero.
    jge kdr_set
    ; XOR the operands; XOR a register with itself is a quick way to set it to zero.
    xor ax, ax                  ; floor at 0
kdr_set:
    ; Read or update the player speed used by acceleration, braking and reverse.
    mov [player_speed], ax
    ; Continue execution at the selected label.
    jmp poll_key_next

key_left_lane:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_mode], 2     ; parking steers sideways, no lanes
    ; Jump when the compared values are equal.
    je poll_key_next
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [player_lane], 0
    ; Jump when the signed result is less than or equal to zero.
    jle poll_key_next           ; already in the left lane
    ; Decrease the value by one.
    dec byte [player_lane]
    ; Continue execution at the selected label.
    jmp poll_key_next

key_right_lane:
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [game_mode], 2
    ; Jump when the compared values are equal.
    je poll_key_next
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp byte [player_lane], 2
    ; Jump when the signed result is greater than or equal to zero.
    jge poll_key_next           ; already in the right lane
    ; Increase the value by one.
    inc byte [player_lane]
    ; Continue execution at the selected label.
    jmp poll_key_next

poll_key_esc:
    ; Restore the register value saved earlier.
    pop ax
    ; Set the carry flag to report that Escape was pressed.
    stc
    ; Return to the instruction after the caller’s CALL.
    ret

poll_key_done:
    ; Restore the register value saved earlier.
    pop ax
    ; Clear the carry flag to report that Escape was not pressed.
    clc
    ; Return to the instruction after the caller’s CALL.
    ret

; ---
; poll_menu_keys: called every frame while the menu is on screen (game_mode = 0)
; 1 = highway, 2 = parking, both start a fresh level through reset_level (main.asm)
; every other key is thrown away, esc comes back with carry set so the caller can exit
; the buffer is emptied fully so a key pressed in the menu never leaks into the level
; ---
poll_menu_keys:
    ; Save the register value so this routine can restore it before returning.
    push ax
pmk_next:
    ; Copy the source value into the destination.
    mov ah, 0x01                ; anything waiting?
    ; Use BIOS keyboard service 16h; AH selects check-key or read-key operation.
    int 0x16
    ; Jump when the zero flag is set.
    jz pmk_done                 ; buffer is empty
    ; Copy the source value into the destination.
    mov ah, 0x00                ; take it out
    ; Use BIOS keyboard service 16h; AH selects check-key or read-key operation.
    int 0x16

    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, 27                  ; esc
    ; Jump when the compared values are equal.
    je pmk_esc
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, '1'
    ; Jump when the compared values are equal.
    je pmk_highway
    ; Compare the values and set CPU flags for the following conditional jump.
    cmp al, '2'
    ; Jump when the compared values are equal.
    je pmk_parking
    ; Continue execution at the selected label.
    jmp pmk_next                ; anything else, ignore

pmk_highway:
    ; Copy the source value into the destination.
    mov byte [game_mode], 1
    ; Continue execution at the selected label.
    jmp pmk_start
pmk_parking:
    ; Copy the source value into the destination.
    mov byte [game_mode], 2
pmk_start:
    ; Run the helper routine, then continue at the next instruction.
    call mn_leave               ; give the world variables back
    ; Run the helper routine, then continue at the next instruction.
    call reset_level            ; fresh world and fresh hud
    ; Run the helper routine, then continue at the next instruction.
    call pmk_flush              ; drop whatever is left in the buffer
    ; Restore the register value saved earlier.
    pop ax
    ; Clear the carry flag to report that Escape was not pressed.
    clc
    ; Return to the instruction after the caller’s CALL.
    ret

pmk_esc:
    ; Restore the register value saved earlier.
    pop ax
    ; Set the carry flag to report that Escape was pressed.
    stc
    ; Return to the instruction after the caller’s CALL.
    ret

pmk_done:
    ; Restore the register value saved earlier.
    pop ax
    ; Clear the carry flag to report that Escape was not pressed.
    clc
    ; Return to the instruction after the caller’s CALL.
    ret

; throws away every key still sitting in the bios buffer
pmk_flush:
    ; Save the register value so this routine can restore it before returning.
    push ax
pmf_loop:
    ; Copy the source value into the destination.
    mov ah, 0x01
    ; Use BIOS keyboard service 16h; AH selects check-key or read-key operation.
    int 0x16
    ; Jump when the zero flag is set.
    jz pmf_done
    ; Copy the source value into the destination.
    mov ah, 0x00
    ; Use BIOS keyboard service 16h; AH selects check-key or read-key operation.
    int 0x16
    ; Continue execution at the selected label.
    jmp pmf_loop
pmf_done:
    ; Restore the register value saved earlier.
    pop ax
    ; Return to the instruction after the caller’s CALL.
    ret
