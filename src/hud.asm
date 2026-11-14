; hud.asm - mere 4 elements
; positions follow Figure 1, NASM 0.98.39 friendly (no dot labels)

; ---
; Element 2: distance, score and the "Time" label
; plain white text gets lost on the pale sky, so every word is drawn with a
; 1 px black outline (draw_outlined), like old arcade games
; words are drawn one by one so the gaps stay small
; (a real space in the 8x8 font is a full 8 px, too wide)
; ---
draw_dist_score:
    push ax
    push bx
    push dx
    push si

    ; DIST 420 / 1000 m, white
    mov bx, 2
    mov dl, 0x0F

    mov si, dsc_dist_a
    mov ax, 12
    call draw_outlined

    mov si, dsc_dist_b
    mov ax, 48
    call draw_outlined

    mov si, dsc_dist_c
    mov ax, 76
    call draw_outlined

    mov si, dsc_dist_d
    mov ax, 88
    call draw_outlined

    mov si, dsc_dist_e
    mov ax, 124
    call draw_outlined

    ; "Time" label, sits just above Zaid's time bar
    mov si, dsc_time_txt
    mov ax, 2
    mov bx, 11
    mov dl, 0x0F
    call draw_outlined

    ; SCORE 4793, yellow, same line as Time
    mov bx, 11
    mov dl, 0x0E

    mov si, dsc_score_a
    mov ax, 40
    call draw_outlined

    mov si, dsc_score_b
    mov ax, 84
    call draw_outlined

    pop si
    pop dx
    pop bx
    pop ax
    ret

; ---
; Element 6: speedometer box
; rounded panel on rows 178 to 199, small thin 7 segment digits on the
; left (dim unlit segments behind them), km/h on the right, and a little
; led strip at the bottom that shows the speed level
; ---
draw_speed_box:
    push ax
    push bx
    push cx
    push dx
    push si

    ; border (light gray), then black inside
    mov ax, 97
    mov bx, 178
    mov cx, 60
    mov dx, 22
    mov si, 0x07
    call rounded_rect
    mov ax, 98
    mov bx, 179
    mov cx, 58
    mov dx, 20
    mov si, 0x00
    call rounded_rect

    ; digits, 10 px apart
    mov si, spd_digits_txt
    mov ax, 101
spd_dloop:
    mov dl, [si]
    cmp dl, 0
    je spd_ddone
    sub dl, '0'
    mov bx, 181
    push dx
    mov word [bd_col], 0x14 ; unlit segments, very dim
    mov dl, 8
    call draw_big_digit
    pop dx
    mov word [bd_col], 0x0E ; lit segments, yellow
    call draw_big_digit
    add ax, 10
    inc si
    jmp spd_dloop
spd_ddone:

    ; km/h next to the digits, bottom lined up with them
    mov si, spd_unit_txt
    mov ax, 131
    mov bx, 187
    mov dx, 0x0F
    call draw_tiny_str

    ; led strip, 12 cells, 8 of them lit
    mov word [lc_w], 3
    mov word [lc_h], 3
    mov si, spd_cell_cols
    mov ax, 104
    mov bx, 194
    mov cx, 12
    mov dx, 8
    call draw_cells

    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; Element 7: fuel gauge (half full)
; same rounded panel look as the speed box, X 168 to 239, rows 178 to 199
; tiny FUEL label on top, then E, 10 led cells (red to green) and F
; ---
draw_fuel_bar:
    push ax
    push bx
    push cx
    push dx
    push si

    ; border (light gray), then black inside
    mov ax, 168
    mov bx, 178
    mov cx, 72
    mov dx, 22
    mov si, 0x07
    call rounded_rect
    mov ax, 169
    mov bx, 179
    mov cx, 70
    mov dx, 20
    mov si, 0x00
    call rounded_rect

    ; "FUEL" label
    mov si, fuel_label_txt
    mov ax, 193
    mov bx, 182
    mov dx, 0x0F
    call draw_tiny_str

    ; cells, 5 of 10 lit
    mov word [lc_w], 3
    mov word [lc_h], 6
    mov si, fuel_cell_cols
    mov ax, 185
    mov bx, 190
    mov cx, 10
    mov dx, 5
    call draw_cells

    ; "E" and "F" on both sides of the cells
    mov dx, 0x07
    mov bx, 191
    mov si, fuel_e_txt
    mov ax, 175
    call draw_tiny_str
    mov si, fuel_f_txt
    mov ax, 230
    call draw_tiny_str

    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; Element 8: steering wheel, cut off by the right and bottom edges
; centre (299, 179), rim radius about 30 to 42, hub radius about 13
; copied from the reference photo: dark rim with a light arc on its upper
; left, a left spoke with two little button pads, a bottom spoke and a round
; button in the middle of the hub. every edge is hard so nothing looks blurry
; no right spoke, it ran into Zaid's black side pillar
; ---
draw_steering_wheel:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    ; spokes go down first, the rim and the hub get drawn over their ends
    ; left spoke
    mov ax, 262
    mov bx, 175
    mov cx, 29
    mov dx, 8
    mov si, 0x14
    call fill_rect
    ; bottom spoke
    mov ax, 294
    mov bx, 186
    mov cx, 11
    mov dx, 14
    mov si, 0x14
    call fill_rect

    mov bp, -43             ; bp = dy
whl_row:
    mov di, -43             ; di = dx
whl_col:
    mov ax, di
    imul di                 ; dx * dx
    mov cx, ax
    mov ax, bp
    imul bp                 ; dy * dy
    add ax, cx              ; ax = d

    mov si, 0x00            ; black unless said otherwise
    cmp ax, 12
    jbe whl_btn             ; little button in the middle of the hub
    cmp ax, 25
    jbe whl_plot            ; black ring round the button
    cmp ax, 169
    jbe whl_hub             ; hub body
    cmp ax, 210
    jbe whl_plot            ; hub outline, black
    cmp ax, 900
    jb whl_next             ; empty space between hub and rim
    cmp ax, 1740
    ja whl_next             ; outside the rim
    cmp ax, 1260
    jb whl_plot             ; plain black rim
    cmp ax, 1482
    ja whl_plot
    jmp whl_arc             ; this stretch of the rim might get the light arc
whl_btn:
    mov si, 0x07
    jmp whl_plot
whl_hub:
    mov si, 0x08

whl_plot:
    mov ax, di
    add ax, 299             ; x
    cmp ax, 320
    jae whl_next            ; off screen (negative too)
    mov bx, bp
    add bx, 179             ; y
    cmp bx, 200
    jae whl_next
    call put_pixel

whl_next:
    inc di
    cmp di, 20
    jle whl_col
    inc bp
    cmp bp, 20
    jle whl_row

    ; two little button pads on the left spoke
    mov ax, 275
    mov bx, 177
    mov cx, 3
    mov dx, 4
    mov si, 0x08
    call fill_rect
    mov ax, 280
    mov bx, 177
    mov cx, 3
    mov dx, 4
    mov si, 0x08
    call fill_rect

    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; the light arc on the upper left of the rim (belongs to draw_steering_wheel)
; comes in with ax = d, di = dx, bp = dy, si = 0 and always goes back to whl_plot
; only pixels with dx and dy both negative count, and the slope |dy| / |dx|
; has to be between about 7/8 and 4, so it sits between 10 and 12 o'clock
; ---
whl_arc:
    cmp di, 0
    jge whl_arc_no
    cmp bp, 0
    jge whl_arc_no
    mov cx, di
    neg cx                  ; cx = |dx|
    mov bx, bp
    neg bx                  ; bx = |dy|
    shl cx, 1
    shl cx, 1               ; cx = 4 * |dx|
    cmp bx, cx
    ja whl_arc_no           ; too steep, that is up near the top
    shr cx, 1
    shr cx, 1               ; cx = |dx| again
    shl bx, 1
    shl bx, 1
    shl bx, 1               ; bx = 8 * |dy|
    add bx, cx              ; 8 * |dy| + |dx|
    shl cx, 1
    shl cx, 1
    shl cx, 1               ; cx = 8 * |dx|
    cmp bx, cx
    jb whl_arc_no           ; too flat, that is down by the left side
    cmp ax, 1332
    jb whl_arc_dim
    cmp ax, 1406
    jbe whl_arc_lit
whl_arc_dim:
    mov si, 0x08            ; soft gray on the two outer pixel rows
    jmp whl_plot
whl_arc_lit:
    mov si, 0x07            ; bright centre line
    jmp whl_plot
whl_arc_no:
    jmp whl_plot

; ---
; aa_blend: darken a palette colour by some quarters
; AL = colour index, CL = how many quarters of black (1 to 3)
; returns AL = index of the darkened colour
; the first time a (colour, quarters) pair shows up, it reads the colour from the
; dac, darkens it and writes it into the next free entry (0x80 up to 0xDF)
; later pairs reuse the same entry through aa_map
; ---
aa_blend:
    push bx
    push cx
    push dx
    push si

    mov bl, al              ; bl = background colour
    cmp al, 0
    je aa_done              ; black stays black

    mov dh, cl
    dec dh
    mov dl, bl
    mov si, dx              ; si = (quarters - 1) * 256 + colour
    mov al, [aa_map + si]
    cmp al, 0
    jne aa_done             ; already made

    mov al, [aa_next]
    cmp al, 0xE0
    jae aa_full
    inc byte [aa_next]
    mov [aa_map + si], al
    mov bh, al              ; bh = the new index

    mov ch, 4
    sub ch, cl              ; ch = how much of the colour is kept, in quarters
    mov dx, 0x03C7          ; dac read index port
    mov al, bl
    out dx, al
    mov dx, 0x03C9
    mov si, aa_rgb
    mov cl, 3
aa_read:
    in al, dx
    mul ch
    shr ax, 1
    shr ax, 1
    mov [si], al
    inc si
    dec cl
    jnz aa_read

    mov dx, 0x03C8          ; dac write index port
    mov al, bh
    out dx, al
    inc dx
    mov si, aa_rgb
    mov cl, 3
aa_write:
    mov al, [si]
    out dx, al
    inc si
    dec cl
    jnz aa_write
    mov al, bh
    jmp aa_done

aa_full:
    xor al, al              ; no free entries left, just use black

aa_done:
    pop si
    pop dx
    pop cx
    pop bx
    ret

; ---
; rounded_rect: filled rect with the corners cut a bit
; AX = x, BX = y, CX = width, DX = height, SI = colour
; stacks 3 rects, each one a bit wider than the last
; ---
rounded_rect:
    push ax
    push bx
    push cx
    push dx
    push si

    mov [rr_x], ax
    mov [rr_y], bx
    mov [rr_w], cx
    mov [rr_h], dx
    mov [rr_c], si

    ; inset 2, full height
    mov ax, [rr_x]
    add ax, 2
    mov bx, [rr_y]
    mov cx, [rr_w]
    sub cx, 4
    mov dx, [rr_h]
    mov si, [rr_c]
    call fill_rect

    ; inset 1, one row in
    mov ax, [rr_x]
    inc ax
    mov bx, [rr_y]
    inc bx
    mov cx, [rr_w]
    sub cx, 2
    mov dx, [rr_h]
    sub dx, 2
    mov si, [rr_c]
    call fill_rect

    ; full width, two rows in
    mov ax, [rr_x]
    mov bx, [rr_y]
    add bx, 2
    mov cx, [rr_w]
    mov dx, [rr_h]
    sub dx, 4
    mov si, [rr_c]
    call fill_rect

    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; draw_big_digit: one 7 segment digit, 7 x 11 px, 1 px strokes, colour in bd_col
; AX = x, BX = y, DL = digit 0 to 9
; segment bits: a=1 b=2 c=4 d=8 e=16 f=32 g=64
; ---
draw_big_digit:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    mov [bd_x], ax
    mov [bd_y], bx
    mov byte [bd_cnt], 7

    xor dh, dh
    mov si, dx
    mov al, [bd_masks + si]
    xor ah, ah
    mov bp, ax              ; bp = which segments are on
    mov di, bd_segs

bd_loop:
    test bp, 1
    jz bd_skip
    xor ah, ah
    mov al, [di]
    add ax, [bd_x]          ; seg x
    xor bh, bh
    mov bl, [di + 1]
    add bx, [bd_y]          ; seg y
    xor ch, ch
    mov cl, [di + 2]        ; seg width
    xor dh, dh
    mov dl, [di + 3]        ; seg height
    mov si, [bd_col]
    call fill_rect
bd_skip:
    add di, 4
    shr bp, 1
    dec byte [bd_cnt]
    jnz bd_loop

    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; draw_tiny_glyph: 5 rows, up to 5 columns, 1 px per dot
; DI = glyph data (5 bytes, leftmost dot is bit 7)
; AX = x, BX = y, DX = colour
; ---
draw_tiny_glyph:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov si, dx              ; put_pixel wants the colour in si
    mov ch, 5
tg_row:
    mov dl, [di]
    mov cl, 5
    push ax                 ; remember where the row starts
tg_col:
    shl dl, 1
    jnc tg_skip
    call put_pixel
tg_skip:
    inc ax
    dec cl
    jnz tg_col
    pop ax
    inc bx
    inc di
    dec ch
    jnz tg_row

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; draw_tiny_str: string of tiny letters, 6 px per letter
; SI = zero terminated string (only letters from tg_keys)
; AX = x, BX = y, DX = colour
; ---
draw_tiny_str:
    push ax
    push cx
    push si
    push di

tstr_next:
    mov cl, [si]
    cmp cl, 0
    je tstr_done
    mov di, tg_keys
tstr_find:
    cmp cl, [di]
    je tstr_found
    inc di
    jmp tstr_find
tstr_found:
    sub di, tg_keys         ; index of the letter
    mov cx, di
    shl di, 1
    shl di, 1
    add di, cx              ; index * 5
    add di, tg_font
    call draw_tiny_glyph
    add ax, 6
    inc si
    jmp tstr_next

tstr_done:
    pop di
    pop si
    pop cx
    pop ax
    ret

; ---
; draw_cells: a row of led cells, 1 px apart
; AX = x, BX = y, CX = how many cells, DX = how many are lit
; SI = one colour byte per cell, lc_w and lc_h = cell size
; unlit cells are dim gray
; ---
draw_cells:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    mov [lc_n], cx
    mov bp, dx              ; bp counts the lit cells down
    mov di, si              ; di walks the colour table
lc_loop:
    mov si, 0x13            ; dim by default
    cmp bp, 0
    je lc_draw
    dec bp
    mov cl, [di]
    xor ch, ch
    mov si, cx              ; lit colour from the table
lc_draw:
    mov cx, [lc_w]
    mov dx, [lc_h]
    call fill_rect
    add ax, [lc_w]
    inc ax
    inc di
    dec word [lc_n]
    jnz lc_loop

    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; draw_outlined: draw_string with a black outline around it
; same inputs as draw_string: SI = string, AX = x, BX = y, DL = colour
; first the string goes down black at the 8 neighbouring spots,
; then the real colour goes on top
; ---
draw_outlined:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov [ol_x], ax
    mov [ol_y], bx
    mov [ol_c], dl
    mov [ol_s], si          ; reload si before each call, just to be safe
    mov di, ol_offs
    mov cx, 8
ol_loop:
    mov al, [di + 1]
    cbw
    add ax, [ol_y]
    mov bx, ax
    mov al, [di]
    cbw
    add ax, [ol_x]
    mov dl, 0x00
    mov si, [ol_s]
    call draw_string
    add di, 2
    loop ol_loop

    mov ax, [ol_x]
    mov bx, [ol_y]
    mov dl, [ol_c]
    mov si, [ol_s]
    call draw_string

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; data
; ---
dsc_time_txt   db "Time", 0
dsc_dist_a     db "DIST", 0
dsc_dist_b     db "420", 0
dsc_dist_c     db "/", 0
dsc_dist_d     db "1000", 0
dsc_dist_e     db "m", 0
dsc_score_a    db "SCORE", 0
dsc_score_b    db "4793", 0

spd_digits_txt db "078", 0
spd_unit_txt   db "km/h", 0

fuel_label_txt db "FUEL", 0
fuel_e_txt     db "E", 0
fuel_f_txt     db "F", 0

rr_x dw 0
rr_y dw 0
rr_w dw 0
rr_h dw 0
rr_c dw 0

bd_x   dw 0
bd_y   dw 0
bd_cnt db 0
bd_col dw 0x0E
lc_w   dw 0
lc_h   dw 0
lc_n   dw 0

whl_lvl db 0
aa_next db 0x80
aa_rgb  db 0, 0, 0
aa_map  times 768 db 0

ol_x   dw 0
ol_y   dw 0
ol_c   db 0
ol_s   dw 0
ol_offs db -1, -1, 0, -1, 1, -1, -1, 0, 1, 0, -1, 1, 0, 1, 1, 1

; led colours: green, then yellow, then red for the speed strip
spd_cell_cols  db 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0E, 0x0E, 0x0E, 0x0C, 0x0C, 0x0C
; fuel cells: red when nearly empty, yellow, then green
fuel_cell_cols db 0x0C, 0x0C, 0x0E, 0x0E, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A

; segments a to g: x offset, y offset, width, height
bd_segs db 1, 0, 5, 1
        db 6, 1, 1, 4
        db 6, 6, 1, 4
        db 1, 10, 5, 1
        db 0, 6, 1, 4
        db 0, 1, 1, 4
        db 1, 5, 5, 1

; which segments are lit for 0 to 9
bd_masks db 63, 6, 91, 79, 102, 109, 125, 7, 127, 111

; tiny letters, 5 rows each, same order as tg_keys
tg_keys db "kmh/FUEL", 0
tg_font db 10010000b, 10100000b, 11000000b, 10100000b, 10010000b   ; k
        db 00000000b, 11010000b, 10101000b, 10101000b, 10101000b   ; m
        db 10000000b, 10000000b, 11100000b, 10010000b, 10010000b   ; h
        db 00001000b, 00010000b, 00100000b, 01000000b, 10000000b   ; /
        db 11100000b, 10000000b, 11000000b, 10000000b, 10000000b   ; F
        db 10010000b, 10010000b, 10010000b, 10010000b, 01100000b   ; U
        db 11100000b, 10000000b, 11000000b, 10000000b, 11100000b   ; E
        db 10000000b, 10000000b, 10000000b, 10000000b, 11100000b   ; L