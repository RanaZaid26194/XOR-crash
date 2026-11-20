; scene.asm - world scene and cockpit frame routines (Zaid)

; ---
; dash settings
; the hood covers rows 152 to 175 and the dash starts at row 178, so only 176 and 177 are open
; ---
DASH_FIRST_ROW  equ 81          ; the dash x start values in draw_road_lanes are for this row
%ifndef DASH_LAST_ROW
DASH_LAST_ROW   equ 177
%endif
DASH_LEN        equ 2560        ; paint length out of one 4096 long period (62.5 percent)
SCROLL_GAIN     equ 12          ; period units per speed unit per frame, 120 km/h = 1440

; one depth sample: paint if (z + road slide) inside one period is under DASH_LEN
%macro dash_sample 1
    mov ax, [cs:si + %1]
    add ax, [cs:road_scroll_accum]
    and ax, 0x0FFF
    cmp ax, DASH_LEN
    adc cl, 0                   ; carry set means under DASH_LEN, so this slice is paint
%endmacro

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

    ; 5. dashed white lane dividers, anti aliased in x and in y
    ; x side is the same maths as before: a 2px wide line, the core pixel is pure white
    ; road center is x = 160 (in pixel edges), the left line center is 160 - e with
    ; e = (240 + 5 * dy) / 18, so the line covers [u, u + 2] with u = 159 - e
    ;   u = (2622 - 5 * dy) / 18, p = floor(u), r = remainder (0 to 17)
    ; left pixels:  p = (18 - r) / 18, p + 1 = full white, p + 2 = r / 18
    ; right pixels: 319 - p, 318 - p, 317 - p with the same weights (mirror)
    ;
    ; y side used to be 16 hand made dash tables, now every row just asks "am i inside a dash"
    ; the lane lines meet at row 32 (e hits 0 there) so that is the real vanishing row and
    ; depth of a row is z = K / (y - 32). init_road_depth fills road_z_tab with 4 depths per
    ; row (quarter row slices), road_scroll_accum slides all of them along the road and
    ; anything under DASH_LEN inside one 4096 period is paint
    ; the number of slices that are paint (0 to 4) scales the x coverage, so a dash end fades
    ; in and out a quarter row at a time instead of popping a whole row
    ; only rows DASH_FIRST_ROW to DASH_LAST_ROW get dashes, under that the hood covers them
    ; di = left pixel address (y * 320 + p), bx = right one (y * 320 + 319 - p), si walks the table
    mov si, road_z_tab
    mov di, DASH_FIRST_ROW * 320 + 145      ; p = 145 at row 81
    mov bx, DASH_FIRST_ROW * 320 + 174      ; 319 - 145
    mov dx, 7                   ; r at row 81 (2617 - 145 * 18)

lane_row_loop:
    ; count how many of the 4 slices of this row land on paint
    xor cx, cx
    dash_sample 0
    dash_sample 2
    dash_sample 4
    dash_sample 6
    or cl, cl
    jz lane_next_row            ; pure gap row, nothing to draw

    ; outer pixels get (18 - r) / 18 of the white, scaled by cl / 4
    mov ax, 18
    sub ax, dx
    mul cl                      ; al * cl, dx is not touched by the 8 bit mul
    shr ax, 1
    shr ax, 1
    mov bp, ax
    mov al, [cs:bp + cover_tab]
    mov [es:di], al             ; left outer pixel
    mov [es:bx], al             ; right outer pixel

    ; the middle pixel is full white only when all 4 slices are paint
    mov bp, cx
    mov al, [cs:bp + mid_tab]
    mov [es:di + 1], al
    mov [es:bx - 1], al

    ; inner pixels get r / 18, same scaling
    mov ax, dx
    mul cl
    shr ax, 1
    shr ax, 1
    mov bp, ax
    mov al, [cs:bp + cover_tab]
    mov [es:di + 2], al         ; left inner pixel
    mov [es:bx - 2], al         ; right inner pixel

lane_next_row:
    add di, 320
    add bx, 320
    sub dx, 5                   ; line drifts 5/18 pixel outward every row
    jge lane_no_step
    add dx, 18
    dec di                      ; crossed a pixel edge, left line moves one left
    inc bx                      ; and the right line one right
lane_no_step:
    add si, 8                   ; next row of 4 depth words
    cmp si, road_z_end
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

; ---
; fill road_z_tab, call this ONCE at startup (needs a real div so it is not in the frame loop)
; slice k of row y sits at y + (2k + 1) / 8, so z = K / (y + (2k + 1) / 8 - 32)
; = 8 * K / (8 * (y - 32) + 2k + 1). 8 * K = 16000000 = 0x00F42400 and the biggest result
; is 16000000 / 393 = 40712 so the quotient always fits in 16 bits
; the divisor goes up by exactly 2 for every slice, also across row borders
; ---
init_road_depth:
    push ax
    push bx
    push cx
    push dx
    push di

    mov di, road_z_tab
    mov bx, (DASH_FIRST_ROW - 32) * 8 + 1
    mov cx, (DASH_LAST_ROW - DASH_FIRST_ROW + 1) * 4
ird_loop:
    mov dx, 0x00F4
    mov ax, 0x2400
    div bx
    mov [cs:di], ax
    add di, 2
    add bx, 2
    loop ird_loop

    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ---
; slide the road by player_speed, once per frame
; road_scroll_accum is the position inside one 4096 long dash period
; road_scroll_phase (0 to 15) is kept as accum / 256 so the shared state stays valid
; ---
update_road_scroll:
    push ax
    push bx
    push dx

    mov ax, [cs:player_speed]
    mov bx, SCROLL_GAIN
    mul bx                      ; speed is at most 120 so dx is always 0
    add ax, [cs:road_scroll_accum]
    and ax, 0x0FFF              ; wrap at one dash period
    mov [cs:road_scroll_accum], ax

    mov al, ah                  ; accum / 256 without a multi bit shift
    xor ah, ah
    mov [cs:road_scroll_phase], ax

    pop dx
    pop bx
    pop ax
    ret

; paint coverage of the middle pixel for n of 4 slices (n = 0 to 4), indexes into cover_tab
; at 18 * n / 4 = 0, 4, 9, 13, 18
mid_tab:
    db 0x19, 0x1B, 0x1D, 0x1E, 0x0F

; 4 depth words per row for rows DASH_FIRST_ROW to DASH_LAST_ROW, filled by init_road_depth
road_z_tab:
    times (DASH_LAST_ROW - DASH_FIRST_ROW + 1) * 4 dw 0
road_z_end:

; palette index for a divider pixel that is k / 18 covered by white (k = 0 to 18)
; road gray is 0x19, white is 0x0F, the ones between come from the default gray ramp
; k = 0 holds plain asphalt so drawing it is harmless
cover_tab:
    db 0x19, 0x19, 0x1A, 0x1A, 0x1B, 0x1B, 0x1B, 0x1C, 0x1C, 0x1D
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
    push bp
    push es

    mov bp, traffic_rect_table
traffic_loop:
    mov ax, [cs:bp]
    cmp ax, 0xFFFF
    je traffic_done
    mov bx, [cs:bp+2]
    mov cx, [cs:bp+4]
    mov dx, [cs:bp+6]
    mov si, [cs:bp+8]
    call fill_rect
    add bp, 10
    jmp traffic_loop

traffic_done:
    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; static traffic car rects (x, y, w, h, color)
; format: 5 words per rect, ended by 0xFFFF
; rects are painted in order (painter's algorithm), so later lines sit on top of earlier ones
; every color is from the default vga palette (no new dac entries needed):
;   0x00 black   0x14 dark gray   0x15 shadow gray   0x17 faint shadow   0x1B/0x1D chrome
;   0x0F white   0x4D sky (glass reflection)   0x0C pink-white (light hot spot)
;   red 0x28 / 0x40 highlight / 0x04 shade / 0x70 dark    amber 0x2A
;   blue 0x20 / 0x09 highlight / 0x01 shade    yellow 0x2C / 0x44 highlight / 0x2B shade / 0x06 dark
traffic_rect_table:
    ; --- car 1: distant blue sedan (center lane, x=152..167, y=86..96) ---
    dw 151, 96, 18, 1, 0x15         ; soft ground shadow (wide, dark gray)
    dw 153, 96, 14, 1, 0x00         ; ground shadow core
    dw 152, 94, 2, 2, 0x00          ; rear tire (left)
    dw 166, 94, 2, 2, 0x00          ; rear tire (right)
    dw 154, 95, 12, 1, 0x00         ; underbody gap
    dw 152, 91, 16, 3, 0x20         ; lower body
    dw 153, 90, 14, 1, 0x09         ; trunk lid highlight
    dw 154, 94, 12, 1, 0x14         ; dark bumper
    dw 154, 89, 12, 1, 0x20         ; cabin shell, row 3
    dw 155, 88, 10, 1, 0x20         ; cabin shell, row 2
    dw 156, 87, 8, 1, 0x20          ; cabin shell, row 1
    dw 157, 86, 6, 1, 0x09          ; roof (lit from above)
    dw 155, 89, 10, 1, 0x14         ; tinted rear window, row 3
    dw 156, 88, 8, 1, 0x14          ; tinted rear window, row 2
    dw 157, 87, 6, 1, 0x14          ; tinted rear window, row 1
    dw 158, 87, 2, 1, 0x4D          ; sky reflection on glass, diagonal 1/3
    dw 157, 88, 2, 1, 0x4D          ; sky reflection on glass, diagonal 2/3
    dw 156, 89, 2, 1, 0x4D          ; sky reflection on glass, diagonal 3/3
    dw 152, 91, 3, 2, 0x28          ; taillight (left)
    dw 165, 91, 3, 2, 0x28          ; taillight (right)
    dw 154, 91, 1, 1, 0x0C          ; taillight hot spot (left)
    dw 165, 91, 1, 1, 0x0C          ; taillight hot spot (right)
    dw 157, 91, 6, 3, 0x14          ; license plate recess
    dw 158, 92, 4, 1, 0x0F          ; license plate
    dw 158, 93, 4, 1, 0x1B          ; license plate, lower edge

    ; --- car 2: mid-range red coupe (left lane, x=100..125, y=105..123) ---
    dw 98, 122, 30, 1, 0x15         ; soft ground shadow
    dw 100, 122, 26, 1, 0x00        ; ground shadow core
    dw 102, 123, 22, 1, 0x17        ; faint shadow falloff
    dw 100, 116, 5, 6, 0x00         ; rear tire (left)
    dw 121, 116, 5, 6, 0x00         ; rear tire (right)
    dw 103, 117, 1, 5, 0x14         ; tire sidewall highlight (left)
    dw 122, 117, 1, 5, 0x14         ; tire sidewall highlight (right)
    dw 105, 120, 16, 2, 0x00        ; underbody gap
    dw 107, 120, 2, 1, 0x1B         ; exhaust tip (left)
    dw 117, 120, 2, 1, 0x1B         ; exhaust tip (right)
    dw 108, 105, 10, 1, 0x40        ; roof (glossy highlight)
    dw 106, 106, 14, 1, 0x28        ; cabin row 1
    dw 105, 107, 16, 1, 0x28        ; cabin row 2
    dw 104, 108, 18, 1, 0x28        ; cabin row 3
    dw 103, 109, 20, 2, 0x28        ; cabin rows 4-5
    dw 102, 111, 22, 1, 0x28        ; cabin base / C-pillar flare
    dw 108, 106, 10, 1, 0x14        ; rear glass row 1
    dw 107, 107, 12, 1, 0x14        ; rear glass row 2
    dw 106, 108, 14, 1, 0x14        ; rear glass row 3
    dw 105, 109, 16, 2, 0x14        ; rear glass rows 4-5
    dw 104, 111, 18, 1, 0x14        ; rear glass base
    dw 109, 107, 2, 1, 0x4D         ; sky reflection, diagonal 1/3
    dw 108, 108, 2, 1, 0x4D         ; sky reflection, diagonal 2/3
    dw 107, 109, 2, 1, 0x4D         ; sky reflection, diagonal 3/3
    dw 110, 111, 6, 1, 0x28         ; high-mount brake light
    dw 112, 111, 2, 1, 0x0C         ; brake light hot spot
    dw 100, 110, 3, 2, 0x04         ; side mirror (left)
    dw 123, 110, 3, 2, 0x04         ; side mirror (right)
    dw 101, 112, 24, 1, 0x70        ; ducktail spoiler
    dw 101, 113, 24, 1, 0x40        ; trunk lid highlight
    dw 100, 114, 26, 4, 0x28        ; rear body panel
    dw 101, 118, 24, 1, 0x04        ; lower body shade
    dw 103, 118, 20, 1, 0x1B        ; bumper chrome edge
    dw 103, 119, 20, 1, 0x14        ; rear bumper
    dw 101, 114, 7, 3, 0x70         ; taillight housing (left)
    dw 118, 114, 7, 3, 0x70         ; taillight housing (right)
    dw 101, 115, 2, 2, 0x2A         ; amber turn signal (left)
    dw 123, 115, 2, 2, 0x2A         ; amber turn signal (right)
    dw 103, 115, 4, 2, 0x28         ; red brake light (left)
    dw 119, 115, 4, 2, 0x28         ; red brake light (right)
    dw 104, 115, 2, 1, 0x0C         ; brake light hot spot (left)
    dw 120, 115, 2, 1, 0x0C         ; brake light hot spot (right)
    dw 109, 114, 8, 4, 0x14         ; license plate recess
    dw 110, 115, 6, 3, 0x0F         ; license plate
    dw 111, 116, 1, 1, 0x14         ; plate character
    dw 113, 116, 1, 1, 0x14         ; plate character
    dw 115, 116, 1, 1, 0x14         ; plate character

    ; --- car 3: foreground yellow suv (right lane, x=198..233, y=121..145) ---
    dw 195, 144, 42, 1, 0x15        ; soft ground shadow
    dw 198, 144, 36, 1, 0x00        ; ground shadow core
    dw 201, 145, 30, 1, 0x17        ; faint shadow falloff
    dw 198, 136, 6, 8, 0x00         ; rear tire (wide stance) (left)
    dw 228, 136, 6, 8, 0x00         ; rear tire (wide stance) (right)
    dw 201, 137, 1, 7, 0x14         ; tire sidewall highlight (left)
    dw 230, 137, 1, 7, 0x14         ; tire sidewall highlight (right)
    dw 204, 141, 24, 3, 0x00        ; underbody gap
    dw 203, 121, 26, 1, 0x18        ; roof rack crossbar
    dw 203, 121, 2, 1, 0x14         ; rack foot (left)
    dw 227, 121, 2, 1, 0x14         ; rack foot (right)
    dw 202, 122, 28, 1, 0x44        ; roof edge highlight
    dw 201, 123, 30, 7, 0x2C        ; cabin / D-pillars
    dw 201, 123, 1, 7, 0x2B         ; D-pillar shade (left)
    dw 230, 123, 1, 7, 0x2B         ; D-pillar shade (right)
    dw 205, 123, 22, 1, 0x14        ; rear window row 1
    dw 204, 124, 24, 6, 0x14        ; rear window
    dw 210, 123, 12, 1, 0x28        ; high-mount brake light
    dw 214, 123, 4, 1, 0x0C         ; brake light hot spot
    dw 209, 124, 3, 1, 0x4D         ; sky reflection, band A row 1
    dw 207, 125, 3, 1, 0x4D         ; sky reflection, band A row 2
    dw 205, 126, 3, 1, 0x4D         ; sky reflection, band A row 3
    dw 215, 124, 1, 1, 0x4D         ; sky reflection, band B row 1
    dw 213, 125, 1, 1, 0x4D         ; sky reflection, band B row 2
    dw 211, 126, 1, 1, 0x4D         ; sky reflection, band B row 3
    dw 214, 128, 8, 1, 0x00         ; rear wiper blade
    dw 213, 129, 1, 1, 0x00         ; wiper pivot
    dw 197, 126, 4, 3, 0x14         ; side mirror (left)
    dw 231, 126, 4, 3, 0x14         ; side mirror (right)
    dw 197, 126, 4, 1, 0x1B         ; mirror highlight (left)
    dw 231, 126, 4, 1, 0x1B         ; mirror highlight (right)
    dw 199, 130, 34, 1, 0x44        ; tailgate shoulder highlight
    dw 198, 131, 36, 7, 0x2C        ; tailgate panel
    dw 198, 131, 2, 7, 0x2B         ; tailgate edge shade (left)
    dw 232, 131, 2, 7, 0x2B         ; tailgate edge shade (right)
    dw 204, 138, 24, 1, 0x2B        ; lower tailgate shade
    dw 211, 131, 10, 1, 0x06        ; tailgate handle
    dw 203, 139, 26, 1, 0x1B        ; bumper chrome edge
    dw 203, 140, 26, 1, 0x14        ; rear bumper
    dw 205, 141, 22, 1, 0x15        ; bumper underside
    dw 221, 142, 4, 1, 0x1D         ; exhaust tip
    dw 221, 143, 4, 1, 0x15         ; exhaust tip shade
    dw 199, 131, 5, 7, 0x70         ; taillight housing (left)
    dw 228, 131, 5, 7, 0x70         ; taillight housing (right)
    dw 200, 132, 3, 3, 0x28         ; red brake light (left)
    dw 229, 132, 3, 3, 0x28         ; red brake light (right)
    dw 201, 133, 1, 1, 0x0C         ; brake light hot spot (left)
    dw 230, 133, 1, 1, 0x0C         ; brake light hot spot (right)
    dw 200, 135, 3, 2, 0x2A         ; amber turn signal (left)
    dw 229, 135, 3, 2, 0x2A         ; amber turn signal (right)
    dw 209, 133, 14, 6, 0x14        ; license plate recess
    dw 211, 134, 10, 4, 0x0F        ; license plate
    dw 211, 137, 10, 1, 0x1B        ; license plate lower edge
    dw 212, 135, 1, 2, 0x14         ; plate character
    dw 214, 135, 1, 2, 0x14         ; plate character
    dw 216, 135, 1, 2, 0x14         ; plate character
    dw 218, 135, 1, 2, 0x14         ; plate character

    dw 0xFFFF                   ; end marker

; ---
; 3. car bonnet and dashboard cowl
; ---
; this one owns 10 dac slots of its own (0xF6 to 0xFF) and loads them at the top of
; draw_bonnet, so nobody else has to call a palette routine for the hood
;   0xF6 to 0xFD is an orange ramp from dark to light (call them l0 to l7)
;   0xFE and 0xFF are pale bluish glass tints for the sky reflections on the dash
; the dashboard grays come from the default vga ramp (0x11 to 0x1F), nothing new needed
draw_bonnet:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push bp
    push es

    mov ax, 0xA000
    mov es, ax
    cld

    ; 0. load the hood palette
    mov dx, 0x03C8
    mov al, 0xF6                ; first slot we own
    out dx, al
    inc dx
    mov si, bonnet_pal
    mov cx, 30                  ; 10 colors * 3 bytes
bonnet_pal_loop:
    mov al, [cs:si]
    out dx, al
    inc si
    loop bonnet_pal_loop

    ; 1. hood: rows 152 to 175, centered on x = 160
    ; half width hw = 65 + 2 * dy, so the edges flare outwards like the road does
    ; every row is painted as a stack of bands, outer edge first on the left side and then
    ; mirrored on the right. going from the outer edge towards the middle:
    ;   1px contour, 2px dark roll off, 4px roll off, the flat body, a 1px groove,
    ;   a 1px lit rim, then the raised center dome and the crease at x = 159 / 160
    ; the dome half width c1 = 14 + dy / 2 so it flares at the same rate as the hood
    ; body length = hw minus c1 minus 8, that makes every row add up to exactly hw per side
    ; hood_shade_tab nudges the whole ramp up or down per row (bright at the nose, dark at the base)
    xor bp, bp                  ; bp = dy, 0 to 23

bonnet_row_loop:
    mov ax, bp
    add ax, 152
    mov cx, 320
    mul cx                      ; dx:ax = y * 320
    mov di, ax

    mov bx, bp
    shl bx, 1
    add bx, 65                  ; bx = hw
    add di, 160
    sub di, bx                  ; di = left end of the hood on this row

    mov ax, bp
    shr ax, 1
    add ax, 14
    mov si, ax                  ; si = c1

    mov dx, bx
    sub dx, si
    sub dx, 8                   ; dx = length of the flat body

    mov bx, bp
    add bx, hood_shade_tab
    mov bl, [cs:bx]
    add bl, 0xF6                ; bl = ramp origin for this row (l0 plus the shade nudge)

    ; left half, outer edge towards the middle
    mov al, 0xF6                ; contour never changes shade
    stosb
    mov cx, 2
    mov al, bl
    add al, 1
    rep stosb
    mov cx, 4
    mov al, bl
    add al, 2
    rep stosb
    mov cx, dx
    mov al, bl
    add al, 3                   ; flat body, the main orange
    rep stosb
    mov al, bl
    add al, 1                   ; groove around the dome
    stosb
    mov al, bl
    add al, 5                   ; lit rim of the dome
    stosb
    mov cx, si
    sub cx, 2
    mov al, bl
    add al, 4                   ; dome top
    rep stosb
    mov al, 0xFC                ; crease highlight, x = 159
    stosb

    ; right half, middle towards the outer edge
    mov al, bl
    add al, 1                   ; crease shadow, x = 160
    stosb
    mov cx, si
    sub cx, 2
    mov al, bl
    add al, 4
    rep stosb
    mov al, bl
    add al, 5
    stosb
    mov al, bl
    add al, 1
    stosb
    mov cx, dx
    mov al, bl
    add al, 3
    rep stosb
    mov cx, 4
    mov al, bl
    add al, 2
    rep stosb
    mov cx, 2
    mov al, bl
    add al, 1
    rep stosb
    mov al, 0xF6
    stosb

    inc bp
    cmp bp, 24
    jae bonnet_hood_done        ; loop body is too long for a short jump back
    jmp bonnet_row_loop
bonnet_hood_done:

    ; 2. dashboard body: rows 178 to 199, one gray per row from cowl_shade_tab
    ; (this used to clobber ax before di was copied, which is where the stray black ticks came from)
    mov bp, 178
cowl_row_loop:
    mov ax, 320
    mul bp
    mov di, ax
    add di, 8
    mov bx, bp
    sub bx, 178
    add bx, cowl_shade_tab
    mov al, [cs:bx]
    mov cx, 304
    rep stosb
    inc bp
    cmp bp, 200
    jb cowl_row_loop

    ; 3. all the small stuff from the rect table (same idea as the traffic cars)
    mov bp, bonnet_rect_table
bonnet_rect_loop:
    mov ax, [cs:bp]
    cmp ax, 0xFFFF
    je bonnet_rect_done
    mov bx, [cs:bp+2]
    mov cx, [cs:bp+4]
    mov dx, [cs:bp+6]
    mov si, [cs:bp+8]
    call fill_rect
    add bp, 10
    jmp bonnet_rect_loop
bonnet_rect_done:

    ; 4. defroster slats, thin light lines every 4px on top of the black recesses
    ; fill_rect might leave es somewhere else so set it again to be safe
    mov ax, 0xA000
    mov es, ax
    cld
    mov al, 0x17
    mov di, 184 * 320 + 26      ; left grille, first slat
    mov cx, 28
    call bonnet_slats
    mov di, 184 * 320 + 185     ; right grille is the mirror image
    mov cx, 28
    call bonnet_slats

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; draws cx vertical slats, 4 rows tall and 4px apart, starting at di (color in al)
bonnet_slats:
    mov [es:di], al
    mov [es:di+320], al
    mov [es:di+640], al
    mov [es:di+960], al
    add di, 4
    loop bonnet_slats
    ret

; added to 0xF6 for every hood row (dy 0 to 23), signed, so the nose catches more sky
; and the base near the windshield sits in shadow
hood_shade_tab:
    db 1, 2, 2, 1, 1, 1, 1, 0
    db 0, 0, 0, 0, 0, 0, 0, 0
    db -1, -1, -1, -1, -1, -1, -1, -1

; gray per dashboard row 178 to 199, lighter at the top where the glass lights it
cowl_shade_tab:
    db 0x18, 0x17, 0x17, 0x16, 0x16                 ; 178 to 182
    db 0x15, 0x15, 0x15, 0x15, 0x15, 0x15, 0x15     ; 183 to 189
    db 0x14, 0x14, 0x14, 0x14, 0x14                 ; 190 to 194
    db 0x13, 0x13, 0x13, 0x12, 0x12                 ; 195 to 199

; dac values (6 bit), slots 0xF6 to 0xFF
; the base orange l3 is a hair brighter than the old 0x2A so the hood still reads the same
bonnet_pal:
    db 36, 11, 0                ; 0xF6 l0 contour
    db 47, 17, 0                ; 0xF7 l1
    db 57, 25, 0                ; 0xF8 l2
    db 63, 33, 0                ; 0xF9 l3 main orange
    db 63, 41, 3                ; 0xFA l4
    db 63, 50, 12               ; 0xFB l5
    db 63, 57, 26               ; 0xFC l6
    db 63, 62, 44               ; 0xFD l7 hot spot
    db 26, 34, 42               ; 0xFE glass tint
    db 34, 43, 52               ; 0xFF glass tint, lighter

; hood and dash details (x, y, w, h, color), 5 words per rect, ended by 0xFFFF
; painted in order so later lines sit on top of earlier ones
bonnet_rect_table:
    ; --- hood nose ---
    dw 95, 152, 130, 1, 0xF6        ; front lip, dark line against the road
    dw 100, 153, 120, 1, 0xFC       ; leading edge catching the sky

    ; --- hood vents on the dome, left then right ---
    dw 147, 160, 9, 5, 0x00         ; recess
    dw 148, 161, 7, 1, 0xF8         ; slat
    dw 148, 163, 7, 1, 0xF8         ; slat
    dw 147, 165, 9, 1, 0xFB         ; lower lip lit from above
    dw 164, 160, 9, 5, 0x00
    dw 165, 161, 7, 1, 0xF8
    dw 165, 163, 7, 1, 0xF8
    dw 164, 165, 9, 1, 0xFB

    ; --- sky reflection on the hood, runs parallel to the hood edge (2px per row) ---
    dw 122, 155, 6, 1, 0xFC         ; wide streak
    dw 120, 156, 6, 1, 0xFC
    dw 118, 157, 6, 1, 0xFC
    dw 116, 158, 6, 1, 0xFC
    dw 114, 159, 6, 1, 0xFC
    dw 112, 160, 6, 1, 0xFC
    dw 110, 161, 6, 1, 0xFC
    dw 130, 155, 2, 1, 0xFD         ; thin hot streak next to it
    dw 128, 156, 2, 1, 0xFD
    dw 126, 157, 2, 1, 0xFD
    dw 124, 158, 2, 1, 0xFD
    dw 122, 159, 2, 1, 0xFD
    dw 205, 156, 3, 1, 0xFC         ; small one on the right
    dw 207, 157, 3, 1, 0xFC
    dw 209, 158, 3, 1, 0xFC
    dw 211, 159, 3, 1, 0xFC

    ; --- windshield base: wipers parked on the hood and the rubber seal ---
    dw 90, 172, 41, 1, 0x00         ; left wiper blade, parked flat
    dw 86, 171, 3, 3, 0x18          ; left pivot
    dw 189, 172, 41, 1, 0x00        ; right wiper blade, mirror image
    dw 231, 171, 3, 3, 0x18         ; right pivot
    dw 51, 174, 218, 1, 0x14        ; rubber seal
    dw 49, 175, 222, 1, 0x00        ; seal shadow, last hood row

    ; --- cowl top trim and the dark groove under it ---
    dw 8, 176, 304, 1, 0x19         ; chrome strip
    dw 24, 176, 272, 1, 0x1B        ; brighter in the middle where the light hits it
    dw 90, 176, 140, 1, 0x1D
    dw 130, 176, 60, 1, 0x1E        ; small glint, not full white so it doesn't look like a bar
    dw 8, 177, 304, 1, 0x00         ; groove

    ; --- side pillars, black with a soft inner edge (rows 176 to 199) ---
    dw 0, 176, 6, 24, 0x00
    dw 6, 176, 1, 24, 0x11
    dw 7, 176, 1, 24, 0x13
    dw 312, 176, 1, 24, 0x13
    dw 313, 176, 1, 24, 0x11
    dw 314, 176, 6, 24, 0x00

    ; --- windshield reflections on the dash top, slanting left as they go down ---
    dw 72, 178, 5, 1, 0xFE
    dw 70, 179, 5, 1, 0xFE
    dw 68, 180, 5, 1, 0xFE
    dw 66, 181, 5, 1, 0xFE
    dw 64, 182, 5, 1, 0xFE
    dw 84, 178, 2, 1, 0xFF
    dw 82, 179, 2, 1, 0xFF
    dw 80, 180, 2, 1, 0xFF
    dw 78, 181, 2, 1, 0xFF
    dw 76, 182, 2, 1, 0xFF
    dw 232, 178, 5, 1, 0xFE
    dw 230, 179, 5, 1, 0xFE
    dw 228, 180, 5, 1, 0xFE
    dw 226, 181, 5, 1, 0xFE
    dw 224, 182, 5, 1, 0xFE
    dw 244, 178, 2, 1, 0xFF
    dw 242, 179, 2, 1, 0xFF
    dw 240, 180, 2, 1, 0xFF
    dw 238, 181, 2, 1, 0xFF
    dw 236, 182, 2, 1, 0xFF

    ; --- defroster grilles, left then right (slats get added after, see draw_bonnet) ---
    dw 24, 183, 112, 6, 0x00        ; recess
    dw 24, 189, 112, 1, 0x18        ; lower lip
    dw 184, 183, 112, 6, 0x00
    dw 184, 189, 112, 1, 0x18

    ; --- seam between the upper pad and the lower fascia ---
    dw 8, 193, 304, 1, 0x11         ; dark line
    dw 8, 194, 304, 1, 0x16         ; light edge right below it

    dw 0xFFFF                       ; end marker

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
    push bp
    push es

    ; 1. outer black frame border (x=8..13, y=20..138, 6x119)
    mov ax, 8
    mov bx, 20
    mov cx, 6
    mov dx, 119
    mov si, 0x00
    call fill_rect

    ; 2. inner empty cavity background (x=9..12, y=21..137, 4x117)
    mov ax, 9
    mov bx, 21
    mov cx, 4
    mov dx, 117
    mov si, 0x14
    call fill_rect

    ; 3. solid red fill (bottom 60%, 70 rows high from y=68 to 137)
    mov ax, 9
    mov bx, 68
    mov cx, 4
    mov dx, 70
    mov si, 0x28
    call fill_rect

    ; 4. left column highlight (glossy shine)
    mov ax, 9
    mov bx, 68
    mov cx, 1
    mov dx, 70
    mov si, 0x40
    call fill_rect

    ; 5. right column shade (dark red)
    mov ax, 12
    mov bx, 68
    mov cx, 1
    mov dx, 70
    mov si, 0x04
    call fill_rect

    ; 6. top meniscus / cap highlight (pure white glint)
    mov ax, 9
    mov bx, 68
    mov cx, 4
    mov dx, 1
    mov si, 0x0F
    call fill_rect

    pop es
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
