; font.asm - 8x8 font table and draw_string
; Each character uses an 8x8 pixel cell. The last row is normally blank
; to keep a small gap between text lines.
; I, T and Y use narrow, single-pixel stems where appropriate.
; NASM 0.98.39 friendly: no dot labels; binary literals use trailing b.

; ---
; draw_string: draw a zero-terminated string directly into the back buffer.
; Input:
;   DS:SI = address of the text
;   AX    = starting X coordinate in pixels
;   BX    = starting Y coordinate in pixels
;   DL    = text colour
; The back buffer is displayed later by the present routine.
; ---
draw_string:
    push ax
    push bx
    push cx
    push si
    push di
    push es

    cld                         ; String instructions move forward through memory.

    ; Calculate the starting pixel offset: y * 320 + x.
    ; 320 = 256 + 64, so shifts avoid a multiplication instruction.
    mov cl, 8
    mov di, bx
    shl bx, cl                  ; BX = y * 256
    mov cl, 6
    shl di, cl                  ; DI = y * 64
    add di, bx                  ; DI = y * 320
    add di, ax                  ; DI = y * 320 + x

    mov es, [cs:back_seg]       ; ES points to the off-screen drawing buffer.

ds_next:
    lodsb                       ; Read the next character from DS:SI.
    cmp al, 0
    je ds_done                  ; Zero marks the end of the string.
    call fnt_glyph              ; Draw this character at ES:DI.
    add di, 8                   ; Move right by one 8-pixel character cell.
    jmp ds_next

ds_done:
    pop es
    pop di
    pop si
    pop cx
    pop bx
    pop ax
    ret

; ---
; fnt_glyph: draw one 8x8 character at ES:DI.
; Input:
;   AL = ASCII character code
;   DL = pixel colour
; Characters outside the supported range are skipped.
; Each font byte represents one row; its most significant bit is the left pixel.
; ---
fnt_glyph:
    push ax
    push bx
    push cx
    push di

    sub al, 32                  ; Font table starts at ASCII 32 (space).
    jc fg_skip                  ; Ignore characters below ASCII 32.
    cmp al, 91
    jae fg_skip                 ; Ignore characters beyond the table range.

    xor ah, ah
    mov cl, 3
    shl ax, cl                  ; Each glyph occupies 8 bytes (8 rows).
    add ax, font_table
    mov bx, ax                  ; BX points to the first row of this glyph.
    mov ch, 8                   ; Every glyph is exactly 8 pixels high.

fg_row:
    mov al, [bx]                ; Get the bit pattern for the current row.
    inc bx
    push di
    mov cl, 8                   ; Process all 8 pixels in this row.

fg_col:
    shl al, 1                   ; Leftmost pixel moves into the carry flag.
    jnc fg_blank
    mov [es:di], dl             ; Set the pixel only when its font bit is 1.

fg_blank:
    inc di                      ; Move to the next pixel.
    dec cl
    jnz fg_col

    pop di                      ; Restore the start of this row.
    add di, 320                 ; Move down one screen row (320 pixels).
    dec ch
    jnz fg_row

fg_skip:
    pop di
    pop cx
    pop bx
    pop ax
    ret

; ---
; Main font table: ASCII 32 (space) through 122 (z).
; Every character uses 8 bytes, one byte per horizontal row.
; A set bit (1) means draw a pixel; a clear bit (0) leaves it unchanged.
; Blank ranges are reserved for characters that are not currently needed.
; ---
font_table:

    ; Space (ASCII 32): all pixels are blank.
    db 00000000b, 00000000b, 00000000b, 00000000b
    db 00000000b, 00000000b, 00000000b, 00000000b

    ; ASCII 33 to 46 are not used, so reserve 14 blank glyphs.
    times 112 db 0

    ; Character /
    db 00000010b, 00000010b, 00000100b, 00001000b
    db 00010000b, 00100000b, 01000000b, 00000000b

    ; Character 0
    db 00111100b, 01000010b, 01000110b, 01001010b
    db 01100010b, 01000010b, 00111100b, 00000000b

    ; Character 1 - narrow single-pixel stem.
    db 00010000b, 00110000b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; Character 2
    db 00111100b, 01000010b, 00000010b, 00001100b
    db 00010000b, 00100000b, 01111110b, 00000000b

    ; Character 3
    db 00111100b, 01000010b, 00000010b, 00011100b
    db 00000010b, 01000010b, 00111100b, 00000000b

    ; Character 4
    db 00001100b, 00010100b, 00100100b, 01000100b
    db 01111110b, 00000100b, 00000100b, 00000000b

    ; Character 5
    db 01111110b, 01000000b, 01111100b, 00000010b
    db 00000010b, 01000010b, 00111100b, 00000000b

    ; Character 6
    db 00111100b, 01000000b, 01000000b, 01111100b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; Character 7
    db 01111110b, 00000010b, 00000100b, 00001000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; Character 8
    db 00111100b, 01000010b, 01000010b, 00111100b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; Character 9
    db 00111100b, 01000010b, 01000010b, 00111110b
    db 00000010b, 00000010b, 00111100b, 00000000b

    ; ASCII 58 to 64 are not used; reserve 7 blank glyphs.
    times 56 db 0

    ; Character A
    db 00111100b, 01000010b, 01000010b, 01111110b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; Character B
    db 01111100b, 01000010b, 01000010b, 01111100b
    db 01000010b, 01000010b, 01111100b, 00000000b

    ; Character C
    db 00111100b, 01000010b, 01000000b, 01000000b
    db 01000000b, 01000010b, 00111100b, 00000000b

    ; Character D
    db 01111100b, 01000010b, 01000010b, 01000010b
    db 01000010b, 01000010b, 01111100b, 00000000b

    ; Character E
    db 01111110b, 01000000b, 01000000b, 01111100b
    db 01000000b, 01000000b, 01111110b, 00000000b

    ; Character F
    db 01111110b, 01000000b, 01000000b, 01111100b
    db 01000000b, 01000000b, 01000000b, 00000000b

    ; Character G
    db 00111100b, 01000010b, 01000000b, 01001110b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; Character H
    db 01000010b, 01000010b, 01000010b, 01111110b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; Character I - narrow single-pixel stem.
    db 00111000b, 00010000b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00111000b, 00000000b

    ; Character J
    db 00011110b, 00000100b, 00000100b, 00000100b
    db 00000100b, 01000100b, 00111000b, 00000000b

    ; Character K
    db 01000010b, 01000100b, 01001000b, 01110000b
    db 01001000b, 01000100b, 01000010b, 00000000b

    ; Character L
    db 01000000b, 01000000b, 01000000b, 01000000b
    db 01000000b, 01000000b, 01111110b, 00000000b

    ; Character M
    db 01000010b, 01100110b, 01011010b, 01011010b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; Character N
    db 01000010b, 01100010b, 01010010b, 01001010b
    db 01000110b, 01000010b, 01000010b, 00000000b

    ; Character O
    db 00111100b, 01000010b, 01000010b, 01000010b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; Character P
    db 01111100b, 01000010b, 01000010b, 01111100b
    db 01000000b, 01000000b, 01000000b, 00000000b

    ; Character Q
    db 00111100b, 01000010b, 01000010b, 01000010b
    db 01001010b, 01000100b, 00111010b, 00000000b

    ; Character R
    db 01111100b, 01000010b, 01000010b, 01111100b
    db 01001000b, 01000100b, 01000010b, 00000000b

    ; Character S
    db 00111100b, 01000010b, 01000000b, 00111100b
    db 00000010b, 01000010b, 00111100b, 00000000b

    ; Character T - narrow single-pixel stem.
    db 01111110b, 00010000b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; Character U
    db 01000010b, 01000010b, 01000010b, 01000010b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; Character V
    db 01000010b, 01000010b, 01000010b, 01000010b
    db 00100100b, 00100100b, 00011000b, 00000000b

    ; Character W
    db 01000010b, 01000010b, 01000010b, 01011010b
    db 01011010b, 01100110b, 01000010b, 00000000b

    ; Character X
    db 01000010b, 00100100b, 00011000b, 00011000b
    db 00011000b, 00100100b, 01000010b, 00000000b

    ; Character Y - narrow single-pixel stem.
    db 01000010b, 00100100b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; Character Z
    db 01111110b, 00000010b, 00000100b, 00001000b
    db 00010000b, 00100000b, 01111110b, 00000000b

    ; ASCII 91 to 100 are not used; reserve 10 blank glyphs.
    times 80 db 0

    ; Character e
    db 00000000b, 00000000b, 00111100b, 01000010b
    db 01111110b, 01000000b, 00111100b, 00000000b

    ; ASCII 102 to 103 are not used; reserve 2 blank glyphs.
    times 16 db 0

    ; Character h
    db 01000000b, 01000000b, 01011100b, 01100010b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; Character i - narrow single-pixel stem.
    db 00000000b, 00010000b, 00000000b, 00110000b
    db 00010000b, 00010000b, 00111000b, 00000000b

    ; ASCII 106 is not used; reserve one blank glyph.
    times 8 db 0

    ; Character k
    db 01000000b, 01000000b, 01000100b, 01001000b
    db 01110000b, 01001000b, 01000100b, 00000000b

    ; ASCII 108 is not used; reserve one blank glyph.
    times 8 db 0

    ; Character m
    db 00000000b, 00000000b, 01101000b, 01010100b
    db 01010100b, 01010100b, 01010100b, 00000000b

    ; ASCII 110 to 122 are not used; reserve 13 blank glyphs.
    times 104 db 0

; ---
; Mini font for the HUD.
; draw_tiny_str in hud.asm searches tg_keys to find a character, then reads
; its matching five row bytes from tg_font.
; Each character is up to 5 pixels wide and exactly 5 rows high.
; When adding a character, add its key and five matching bytes in the same order.
; ---
tg_keys db "kmh/FUELTie", 0

; Five row bit patterns for each key above, in matching order.
tg_font db 10010000b, 10100000b, 11000000b, 10100000b, 10010000b   ; k
        db 00000000b, 11010000b, 10101000b, 10101000b, 10101000b   ; m
        db 10000000b, 10000000b, 11100000b, 10010000b, 10010000b   ; h
        db 00001000b, 00010000b, 00100000b, 01000000b, 10000000b   ; /
        db 11100000b, 10000000b, 11000000b, 10000000b, 10000000b   ; F
        db 10010000b, 10010000b, 10010000b, 10010000b, 01100000b   ; U
        db 11100000b, 10000000b, 11000000b, 10000000b, 11100000b   ; E
        db 10000000b, 10000000b, 10000000b, 10000000b, 11100000b   ; L
        db 11111000b, 00100000b, 00100000b, 00100000b, 00100000b   ; T
        db 00100000b, 00000000b, 01100000b, 00100000b, 01110000b   ; i
        db 00000000b, 01100000b, 11110000b, 10000000b, 01110000b   ; e
