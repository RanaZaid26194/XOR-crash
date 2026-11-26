; menu.asm - start menu screen
; Draws the menu and its moving road background.
; Menu keys are handled in input.asm.
;
; The menu shows the road, game title and two level options.
;
; Save the road values while the menu demo is running.
; Restore them when the player starts a level.

MN_SPEED    equ 48              ; speed of demo traffic in the menu

draw_menu:
    pusha
    push es

    cmp byte [mn_on], 0         ; save game values only on the first menu frame
    jne dm_have_copy
    call mn_enter
    mov byte [mn_on], 1
dm_have_copy:

    mov ax, 0x0040              ; read BIOS timer for menu animations
    mov es, ax
    mov ax, [es:0x006C]
    mov [mn_tick], ax

    ; Run the road simulation behind the menu.
    mov word [player_speed], MN_SPEED
    mov byte [player_lane], 1
    call update_road_scroll
    call update_traffic
    call update_road_scenery
    call update_player_lane
    call draw_road_lanes
    call draw_road_scenery
    call draw_traffic

    ; Draw dashboard over the lower part of the road.
    call mn_dash

    call mn_title
    call mn_stripe
    call mn_tagline
    call mn_cards
    call mn_prompt

    pop es
    popa
    ret

; ---
; Save the values used by the menu demo.
; Restore them before starting a level.
; ---
mn_enter:
    pusha
    push es
    push ds
    pop es                      ; destination for string copy operations
    cld
    mov ax, [player_speed]
    mov [mn_s_speed], ax
    mov al, [player_lane]
    mov [mn_s_lane], al
    mov ax, [road_scroll_accum]
    mov [mn_s_acc], ax
    mov ax, [road_scroll_phase]
    mov [mn_s_phase], ax

    ; Save all three traffic cars using string instructions.
    mov si, traffic_car_z
    mov di, mn_s_z
    mov cx, 3
    rep movsw
    mov si, traffic_car_lane
    mov di, mn_s_lane3
    mov cx, 3
    rep movsb
    mov si, traffic_car_pat
    mov di, mn_s_pat
    mov cx, 3
    rep movsb

    mov word [scenery_z], 38000
    mov byte [scenery_side], 1
    mov byte [scenery_type], 0
    pop es
    popa
    ret

mn_leave:
    pusha
    push es
    push ds
    pop es
    cld
    cmp byte [mn_on], 0
    je mlv_done

    ; Restore the original game values before gameplay starts.
    mov ax, [mn_s_speed]
    mov [player_speed], ax
    mov al, [mn_s_lane]
    mov [player_lane], al
    mov ax, [mn_s_acc]
    mov [road_scroll_accum], ax
    mov ax, [mn_s_phase]
    mov [road_scroll_phase], ax

    ; Restore the traffic car arrays.
    mov si, mn_s_z
    mov di, traffic_car_z
    mov cx, 3
    rep movsw
    mov si, mn_s_lane3
    mov di, traffic_car_lane
    mov cx, 3
    rep movsb
    mov si, mn_s_pat
    mov di, traffic_car_pat
    mov cx, 3
    rep movsb

    mov byte [mn_on], 0
mlv_done:
    pop es
    popa
    ret

; ---
; Bottom dashboard strip.
; ---
mn_dash:
    pusha
    xor ax, ax
    mov bx, 150
    mov cx, 320
    mov dx, 50
    mov si, 0x08                ; dark grey background
    call fill_rect
    mov bx, 150
    mov dx, 2
    mov si, 0x07                ; thin top border
    call fill_rect
    popa
    ret

; ---
; Draw the title with a small shadow effect.
; ---
mn_title:
    pusha
    mov bp, 3                   ; draw three layers for the shadow
mt_block:
    mov si, mn_t_xor
    mov ax, 24
    add ax, bp
    mov bx, 12
    add bx, bp
    mov cx, 4
    mov di, mn_col_black
    call mn_big_str
    mov si, mn_t_crash
    mov ax, 136
    add ax, bp
    mov bx, 12
    add bx, bp
    mov cx, 4
    mov di, mn_col_black
    call mn_big_str
    dec bp
    jnz mt_block

    ; Draw the final title on top of its shadow.
    mov si, mn_t_xor
    mov ax, 24
    mov bx, 12
    mov cx, 4
    mov di, mn_col_red
    call mn_big_str
    mov si, mn_t_crash
    mov ax, 136
    mov bx, 12
    mov cx, 4
    mov di, mn_col_yellow
    call mn_big_str
    popa
    ret

; ---
; Yellow road-work stripe below the title.
; ---
mn_stripe:
    pusha
    mov ax, 16
    mov bx, 52
    mov cx, 288
    mov dx, 8
    xor si, si
    call fill_rect

    xor bp, bp                  ; current row of the stripe
mst_row:
    xor di, di                  ; current diagonal bar
mst_bar:
    mov ax, di
    shl ax, 4
    add ax, 16
    add ax, bp                  ; shift each row to create a slant
    mov bx, bp
    add bx, 52
    mov cx, 8
    mov dx, 1
    mov si, 0x0E
    call fill_rect
    inc di
    cmp di, 18
    jb mst_bar
    inc bp
    cmp bp, 8
    jb mst_row
    popa
    ret

mn_tagline:
    pusha
    mov si, mn_tag_txt
    mov ax, 72
    mov bx, 66
    mov dl, 0x0F
    call draw_outlined
    mov si, mn_esc_txt
    mov ax, 224
    mov bx, 1
    mov dl, 0x0E
    call draw_outlined
    popa
    ret

; ---
; Draws large text using the normal font.
; ---
mn_big_str:
    pusha
    mov [mn_x], ax
    mov [mn_y], bx
    mov [mn_sc], cx
    mov [mn_cols], di
mbs_next:
    lodsb                       ; load next character from the string
    cmp al, 0
    je mbs_done
    call mn_big_glyph
    mov ax, [mn_sc]
    shl ax, 3                   ; move to the next character position
    add [mn_x], ax
    jmp mbs_next
mbs_done:
    popa
    ret

; Draw one character.
mn_big_glyph:
    pusha
    sub al, 32                  ; convert ASCII to font table index
    jc mbg_done
    cmp al, 91
    jae mbg_done
    xor ah, ah
    shl ax, 3                   ; each character uses 8 font bytes
    add ax, font_table
    mov [mn_gp], ax
    mov word [mn_r], 0
mbg_row:
    mov si, [mn_gp]
    add si, [mn_r]
    mov dl, [si]                ; bitmap of the current character row
    mov si, [mn_cols]
    add si, [mn_r]
    xor ah, ah
    mov al, [si]
    mov [mn_c], ax              ; select colour for this row
    xor di, di                  ; pixel column
mbg_col:
    cmp di, 8
    jae mbg_next
    shl dl, 1                   ; check the next font pixel
    jc mbg_start
    inc di
    jmp mbg_col
mbg_start:
    mov [mn_s], di              ; remember the start of a lit pixel run
    inc di
mbg_len:
    cmp di, 8
    jae mbg_fill
    shl dl, 1
    jnc mbg_fill_z
    inc di
    jmp mbg_len
mbg_fill_z:
    call mbg_draw               ; draw the completed pixel run
    inc di
    jmp mbg_col
mbg_fill:
    call mbg_draw               ; draw a run reaching the row's end
    jmp mbg_col
mbg_next:
    inc word [mn_r]
    cmp word [mn_r], 8
    jb mbg_row
mbg_done:
    popa
    ret

; Draw the lit part of the current character row.
mbg_draw:
    push ax
    push bx
    push cx
    push dx
    push si
    mov bx, [mn_sc]
    mov ax, [mn_s]
    mul bx
    add ax, [mn_x]
    mov [mn_dx], ax             ; calculate starting X position
    mov ax, di
    sub ax, [mn_s]
    mul bx
    mov cx, ax                  ; calculate width of the pixel run
    mov ax, [mn_r]
    mul bx
    add ax, [mn_y]
    mov bx, ax                  ; calculate current row's Y position
    mov ax, [mn_dx]
    mov dx, [mn_sc]             ; scaled pixel height
    mov si, [mn_c]
    call fill_rect
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; Draw the two level boxes and their blinking borders.
mn_cards:
    pusha
    mov ax, [mn_tick]
    shr ax, 3
    and ax, 1                   ; alternate border colour using timer
    mov si, 0x0E                ; yellow
    mov di, 0x0A                ; green
    jz mc_set
    xchg si, di
mc_set:
    mov ax, 10
    mov bp, mn_card_hw
    call mn_card
    mov si, di
    mov ax, 164
    mov bp, mn_card_pk
    call mn_card
    popa
    ret

; AX = box position, SI = border colour, BP = box data.
mn_card:
    pusha
    mov [mn_cx], ax
    mov [mn_bc], si
    mov [mn_rec], bp

    mov bx, 154
    mov cx, 146
    mov dx, 40
    call rounded_rect           ; draw outer border
    mov ax, [mn_cx]
    add ax, 2
    mov bx, 156
    mov cx, 142
    mov dx, 36
    xor si, si
    call rounded_rect           ; draw inner background

    mov ax, [mn_cx]
    add ax, 8
    mov bx, 162
    mov cx, 24
    mov dx, 24
    mov si, [mn_bc]
    call rounded_rect           ; draw level number badge

    mov bp, [mn_rec]
    mov si, [bp]                ; get the level number
    mov ax, [mn_cx]
    add ax, 12
    mov bx, 167
    mov cx, 2
    mov di, mn_col_black
    call mn_big_str

    mov bp, [mn_rec]
    mov si, [bp + 2]            ; get level name
    mov ax, [mn_cx]
    add ax, 40
    mov bx, 164
    mov dl, 0x0F
    call draw_string

    mov si, [bp + 4]            ; get level number text
    mov ax, [mn_cx]
    add ax, 40
    mov bx, 175
    mov dl, 0x07
    call draw_string

    ; Highway lights animate, while parking keeps two lights on.
    mov word [mn_lit], 2
    cmp word [bp + 6], 0
    jne mc_cells
    mov ax, [mn_tick]
    shr ax, 1
    xor dx, dx
    mov cx, 9
    div cx
    mov [mn_lit], dx            ; timer selects 0 to 8 active cells
mc_cells:
    xor di, di                  ; current light cell
mc_cell_loop:
    mov ax, di
    mov cx, 11
    mul cx
    add ax, [mn_cx]
    add ax, 40                  ; calculate light cell X position
    mov bx, 187
    mov cx, 8
    mov dx, 4
    mov si, 0x13                ; inactive light
    cmp di, [mn_lit]
    jae mc_cell_draw
    mov si, 0x0A                ; green
    cmp di, 4
    jb mc_cell_draw
    mov si, 0x0E                ; yellow
    cmp di, 6
    jb mc_cell_draw
    mov si, 0x0C                ; red
mc_cell_draw:
    call fill_rect
    inc di
    cmp di, 8
    jb mc_cell_loop

    popa
    ret

; ---
; Blinking start prompt.
; ---
mn_prompt:
    pusha
    mov ax, 100
    mov bx, 134
    mov cx, 120
    mov dx, 14
    xor si, si
    call rounded_rect
    mov ax, [mn_tick]
    shr ax, 3
    and ax, 1                   ; toggle prompt colour
    mov dl, 0x0E
    jz mpr_blink
    mov dl, 0x0F
mpr_blink:
    mov si, mn_play_txt
    mov ax, 112
    mov bx, 138
    call draw_string
    popa
    ret

; ---
; Menu text and drawing data.
; ---
mn_t_xor     db "XOR", 0
mn_t_crash   db "CRASH", 0
mn_tag_txt   db "DRIVE FAST  PARK SMART", 0
mn_play_txt  db "PRESS 1 OR 2", 0
mn_esc_txt   db " ", 0

mn_card_hw   dw mn_d1, mn_hw_txt, mn_lv1, 0
mn_card_pk   dw mn_d2, mn_pk_txt, mn_lv2, 1
mn_d1        db "1", 0
mn_d2        db "2", 0
mn_hw_txt    db "HIGHWAY", 0
mn_pk_txt    db "PARKING", 0
mn_lv1       db "LEVEL 1", 0
mn_lv2       db "LEVEL 2", 0

; Colours used for each font row.
mn_col_red    db 0x0C, 0x0C, 0x0C, 0x28, 0x28, 0x28, 0x28, 0x28
mn_col_yellow db 0x0E, 0x0E, 0x0E, 0x2C, 0x2C, 0x2C, 0x2C, 0x2C
mn_col_black  db 0, 0, 0, 0, 0, 0, 0, 0

mn_on        db 0

; Saved road values.
mn_s_speed   dw 0
mn_s_lane    db 0
mn_s_acc     dw 0
mn_s_phase   dw 0
mn_s_z       dw 0, 0, 0
mn_s_lane3   db 0, 0, 0
mn_s_pat     db 0, 0, 0

; Temporary variables.
mn_tick  dw 0
mn_x     dw 0
mn_y     dw 0
mn_sc    dw 0
mn_cols  dw 0
mn_gp    dw 0
mn_r     dw 0
mn_c     dw 0
mn_s     dw 0
mn_dx    dw 0
mn_cx    dw 0
mn_bc    dw 0
mn_rec   dw 0
mn_lit   dw 0