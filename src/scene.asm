; scene.asm - world scene and cockpit frame routines (Zaid)

; ---
; 0. custom palette colors, call this ONCE after setting mode 13h
; (changing the video mode resets the palette so it has to come after that)
; fills indices 0xE0 to 0xF5 (22 colors) with the curb blends and the haze gradient
; ---
init_palette:
    push ax
    push cx
    push dx
    push si

    mov dx, 0x03C8              ; dac write index port
    mov al, 0xE0                ; first index we are overwriting
    out dx, al
    inc dx                      ; 0x03C9 is the data port
    mov si, pal_data
    mov cx, 66                  ; 22 colors * 3 bytes (r, g, b)
pal_loop:
    mov al, [cs:si]
    out dx, al
    inc si
    loop pal_loop

    pop si
    pop dx
    pop cx
    pop ax
    ret

; ---
; 1. road surface, horizon haze, and white lane dividers
; ---
draw_road_lanes:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    ; es points to vga video memory
    mov ax, 0xA000
    mov es, ax
    cld

    ; 1. sky: rows 0 to 67 in plain sky blue (color 0x4D)
    xor di, di
    mov ax, 0x4D4D
    mov cx, 10880               ; 68 * 320 / 2 words
    rep stosw

    ; 2. haze: rows 68 to 79, one palette color per row (0xEA to 0xF5)
    ; di carries on from where the sky fill stopped so no need to reset it
    mov al, 0xEA
haze_row_loop:
    mov ah, al
    mov cx, 160                 ; one row = 320 / 2 words
    rep stosw
    inc al
    cmp al, 0xF6
    jb haze_row_loop

    ; 3. grass: rows 80 to 199 in green (color 0x02)
    mov ax, 0x0202
    mov cx, 19200               ; 120 * 320 / 2 words
    rep stosw

    ; 4. road trapezoid with smooth curbs
    ; exact left edge of the road is x = 120 - 5 * dy / 6, so in sixths of a pixel
    ; that is (720 - 5 * dy) / 6. q = whole pixel part, dx = leftover sixths (0 to 5)
    ; the curb is a 1px white line covering [edge, edge + 1], so
    ;   pixel q     = (6 - dx) / 6 white on top of grass
    ;   pixel q + 1 = dx / 6 white on top of asphalt
    ; right side is the mirror image: 319 - q and 318 - q
    mov bx, 25600               ; bx = y * 320, starts at row 80
    mov si, 120                 ; si = q at the horizon
    xor dx, dx                  ; dx = leftover sixths at the horizon

road_row_loop:
    ; asphalt from q + 1 up to 318 - q (the two curb pixels get redrawn after)
    mov di, bx
    add di, si
    inc di
    mov cx, 318
    sub cx, si
    sub cx, si                  ; cx = 318 - 2q pixels
    mov al, 0x19
    rep stosb                   ; di ends up on pixel 319 - q, the right outer curb

    ; outer curb pixels, white fading into grass
    mov bp, wg_tab
    add bp, 6
    sub bp, dx
    mov al, [cs:bp]
    mov [es:di], al             ; right outer
    mov di, bx
    add di, si
    mov [es:di], al             ; left outer

    ; inner curb pixels, white fading into asphalt
    mov bp, wk_tab
    add bp, dx
    mov al, [cs:bp]
    mov [es:di+1], al           ; left inner
    mov di, bx
    add di, 318
    sub di, si
    mov [es:di], al             ; right inner

    add bx, 320
    sub dx, 5                   ; edge moves 5/6 pixel outward every row
    jge road_no_step
    add dx, 6
    dec si                      ; crossed a pixel edge
road_no_step:
    cmp bx, 64000
    jb road_row_loop

    ; 5. dashed white lane dividers, anti aliased
    ; the line is 2px wide so there is always one pixel that is pure white (the core)
    ; road center is x = 160 (in pixel edges), the left line center is 160 - e with
    ; e = (240 + 5 * dy) / 18, so the line covers [u, u + 2] with u = 159 - e
    ;   u = (2622 - 5 * dy) / 18, p = floor(u), r = remainder (0 to 17)
    ; left pixels:  p = (18 - r) / 18, p + 1 = full white, p + 2 = r / 18
    ; right pixels: 319 - p, 318 - p, 317 - p with the same weights (mirror)
    ; the two outer pixels only get drawn when they are at least ~40 percent covered
    ; and then they are near white, so the paint never gets a gray shadow
    ; di = left pixel address (y * 320 + p), bx = right one (y * 320 + 319 - p)
    mov si, dash_table
    mov ax, 80                  ; ax = current y
    mov di, 25745               ; 80 * 320 + 145  (p = 145 at the horizon)
    mov bx, 25774               ; 80 * 320 + 319 - 145
    mov dx, 12                  ; r at the horizon (2622 - 145 * 18)

lane_row_loop:
    ; slide to the dash window that is not already behind us
dash_skip_loop:
    cmp al, [cs:si+1]           ; y vs end y of this window
    jbe dash_window_found
    add si, 2
    jmp dash_skip_loop

dash_window_found:
    cmp al, [cs:si]             ; before the start of the window = gap row
    jb lane_next_row

    ; outer pixels get (18 - r) / 18 of the white
    mov bp, 18
    sub bp, dx
    add bp, cover_tab
    mov cl, [cs:bp]
    mov [es:di], cl             ; left outer pixel
    mov [es:bx], cl             ; right outer pixel

    ; the middle pixel is always pure white
    mov byte [es:di+1], 0x0F
    mov byte [es:bx-1], 0x0F

    ; inner pixels get r / 18, nothing to draw if r is 0
    mov bp, dx
    add bp, cover_tab
    mov cl, [cs:bp]
    cmp cl, 0
    je lane_next_row
    mov [es:di+2], cl           ; left inner pixel
    mov [es:bx-2], cl           ; right inner pixel

lane_next_row:
    add di, 320
    add bx, 320
    sub dx, 5                   ; line drifts 5/18 pixel outward every row
    jge lane_no_step
    add dx, 18
    dec di                      ; crossed a pixel edge, left line moves one left
    inc bx                      ; and the right line one right
lane_no_step:
    inc ax
    cmp ax, 200
    jb lane_row_loop

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; perspective dashes from horizon (y=80) down to bottom (y=199)
; format: start_y, end_y pairs, ended by 255, 255
dash_table:
    db 81, 84
    db 88, 91
    db 95, 102
    db 110, 120
    db 128, 145
    db 157, 184
    db 193, 199
    db 255, 255

; palette index for a divider pixel that is k / 18 covered by white (k = 0 to 18)
; road gray is 0x19, white is 0x0F, the ones between come from the default gray ramp
; k = 0 is never drawn so it just holds 0
cover_tab:
    db 0x00, 0x19, 0x1A, 0x1A, 0x1B, 0x1B, 0x1B, 0x1C, 0x1C, 0x1D
    db 0x1D, 0x1D, 0x1D, 0x1E, 0x1E, 0x1E, 0x1F, 0x1F, 0x0F

; curb colors, index j = j / 6 white
; wg_tab is white over grass, wk_tab is white over asphalt
; 0xE0 to 0xE4 are the green blends, 0xE5 to 0xE9 the gray blends (see pal_data)
wg_tab:
    db 0x02, 0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0x0F
wk_tab:
    db 0x19, 0xE5, 0xE6, 0xE7, 0xE8, 0xE9, 0x0F

; vga dac values are 6 bit (0 to 63), grass is (0, 42, 0), asphalt is (32, 32, 32)
; sky is (31, 55, 63) and the haze fades from that into a pale (52, 60, 63) at the horizon
pal_data:
    db 11, 46, 11               ; 0xE0 grass + 1/6 white
    db 21, 49, 21               ; 0xE1 2/6
    db 32, 53, 32               ; 0xE2 3/6
    db 42, 56, 42               ; 0xE3 4/6
    db 53, 60, 53               ; 0xE4 5/6
    db 37, 37, 37               ; 0xE5 asphalt + 1/6 white
    db 42, 42, 42               ; 0xE6 2/6
    db 48, 48, 48               ; 0xE7 3/6
    db 53, 53, 53               ; 0xE8 4/6
    db 58, 58, 58               ; 0xE9 5/6
    db 32, 55, 63               ; 0xEA row 68
    db 32, 55, 63               ; 0xEB row 69
    db 34, 56, 63               ; 0xEC row 70
    db 35, 56, 63               ; 0xED row 71
    db 37, 56, 63               ; 0xEE row 72
    db 38, 57, 63               ; 0xEF row 73
    db 40, 57, 63               ; 0xF0 row 74
    db 42, 58, 63               ; 0xF1 row 75
    db 45, 58, 63               ; 0xF2 row 76
    db 47, 59, 63               ; 0xF3 row 77
    db 49, 59, 63               ; 0xF4 row 78
    db 52, 60, 63               ; 0xF5 row 79

; ---
; 2. traffic obstacle cars
; ---
draw_traffic:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es

    ; TODO: draw 2-3 static cars at fixed lane coordinates

    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; 3. car bonnet and dashboard cowl
; ---
draw_bonnet:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es

    ; TODO: draw orange bonnet and dark dashboard cowl

    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; 4. vertical time bar on the left edge
; ---
draw_time_bar:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es

    ; TODO: draw vertical time bar frame and fill

    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
