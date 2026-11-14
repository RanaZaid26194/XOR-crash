; hud.asm - mere 4 elements
; positions follow Figure 1, NASM 0.98.39 friendly (no dot labels)

; ---
; Element 2: distance, score and the "Time" label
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
    call draw_string

    mov si, dsc_dist_b
    mov ax, 47
    call draw_string

    mov si, dsc_dist_c
    mov ax, 74
    call draw_string

    mov si, dsc_dist_d
    mov ax, 85
    call draw_string

    mov si, dsc_dist_e
    mov ax, 120
    call draw_string

    ; "Time" label, sits just above Zaid's time bar
    mov si, dsc_time_txt
    mov ax, 2
    mov bx, 11
    mov dl, 0x0F
    call draw_string

    ; SCORE 4793, yellow, same line as Time
    mov bx, 11
    mov dl, 0x0E

    mov si, dsc_score_a
    mov ax, 40
    call draw_string

    mov si, dsc_score_b
    mov ax, 83
    call draw_string

    pop si
    pop dx
    pop bx
    pop ax
    ret

; ---
; Element 6: speedometer box
; rounded gray border, black inside
; 7 segment digits, 2 px strokes
; tiny km/h under them
; ---
draw_speed_box:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    ; border (light gray)
    mov ax, 97
    mov bx, 173
    mov cx, 60
    mov dx, 25
    mov si, 0x07
    call rounded_rect

    ; inside (black)
    mov ax, 98
    mov bx, 174
    mov cx, 58
    mov dx, 23
    mov si, 0x00
    call rounded_rect

    ; digits, 12 px apart
    mov si, spd_digits_txt
    mov ax, 111
spd_dloop:
    mov dl, [si]
    cmp dl, 0
    je spd_ddone
    sub dl, '0'
    mov bx, 176
    call draw_big_digit
    add ax, 12
    inc si
    jmp spd_dloop
spd_ddone:

    ; km/h, 5 px tall, white
    mov bx, 191
    mov dx, 0x0F

    mov di, tg_k
    mov ax, 117
    call draw_tiny_glyph

    mov di, tg_m
    mov ax, 122
    call draw_tiny_glyph

    mov di, tg_slash
    mov ax, 128
    call draw_tiny_glyph

    mov di, tg_h
    mov ax, 134
    call draw_tiny_glyph

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; Element 7: fuel gauge bar (half full)
; ---
draw_fuel_bar:
    push ax
    push bx
    push cx
    push dx
    push si

    ; "FUEL" label
    mov si, fuel_label_txt
    mov ax, 173
    mov bx, 171
    mov dl, 0x0F
    call draw_string

    ; frame (light gray)
    mov ax, 173
    mov bx, 180
    mov cx, 62
    mov dx, 10
    mov si, 0x07
    call fill_rect

    ; inside (black)
    mov ax, 174
    mov bx, 181
    mov cx, 60
    mov dx, 8
    mov si, 0x00
    call fill_rect

    ; fuel level, about half (green)
    mov ax, 174
    mov bx, 181
    mov cx, 30
    mov dx, 8
    mov si, 0x02
    call fill_rect

    ; "E" marker
    mov si, fuel_e_txt
    mov ax, 173
    mov bx, 192
    mov dl, 0x07
    call draw_string

    ; "F" marker
    mov si, fuel_f_txt
    mov ax, 228
    mov bx, 192
    mov dl, 0x07
    call draw_string

    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; Element 8: steering wheel, cut off by the right and bottom edges
; centre (299, 179), rim about radius 36 to 42, hub about radius 11
; d = dx*dx + dy*dy, and the limits are r*r +/- r so the circle
; edge rounds properly instead of looking chewed up
; order: spokes first, then the loop draws rim and hub on top
; ---
draw_steering_wheel:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    ; left spoke, tucked under the hub
    mov ax, 263
    mov bx, 177
    mov cx, 28
    mov dx, 5
    mov si, 0x00
    call fill_rect

    ; right spoke, runs off the screen edge
    mov ax, 308
    mov bx, 177
    mov cx, 12
    mov dx, 5
    mov si, 0x00
    call fill_rect

    mov bp, -42             ; bp = dy
whl_row:
    mov di, -42             ; di = dx
whl_col:
    mov ax, di
    imul di                 ; dx * dx
    mov cx, ax
    mov ax, bp
    imul bp                 ; dy * dy
    add ax, cx              ; ax = d

    cmp ax, 132
    jbe whl_hub             ; inside the hub
    cmp ax, 1260
    jb whl_next             ; between hub and rim
    cmp ax, 1806
    ja whl_next             ; outside the rim
    mov si, 0x00            ; rim colour, near black like the figure
    jmp whl_plot
whl_hub:
    mov si, 0x08            ; hub colour, dark gray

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

    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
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
; draw_big_digit: one 7 segment digit, 9 x 14 px, yellow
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
    mov si, 0x0E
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

; segments a to g: x offset, y offset, width, height
bd_segs db 1, 0, 7, 2
        db 7, 1, 2, 6
        db 7, 7, 2, 6
        db 1, 12, 7, 2
        db 0, 7, 2, 6
        db 0, 1, 2, 6
        db 1, 6, 7, 2

; which segments are lit for 0 to 9
bd_masks db 63, 6, 91, 79, 102, 109, 125, 7, 127, 111

; tiny letters for km/h
tg_k     db 10010000b, 10100000b, 11000000b, 10100000b, 10010000b
tg_m     db 00000000b, 11010000b, 10101000b, 10101000b, 10101000b
tg_slash db 00001000b, 00010000b, 00100000b, 01000000b, 10000000b
tg_h     db 10000000b, 10000000b, 11100000b, 10010000b, 10010000b