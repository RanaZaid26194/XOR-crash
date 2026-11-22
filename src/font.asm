; font.asm - 8x8 font table and draw_string
; glyphs use an 8x8 cell with a spare bottom row
; I, T and Y use single-pixel stems
; NASM 0.98.39 friendly: no dot labels, binary literals use trailing b

; draws a zero terminated string straight into video memory
; ds:si = text, ax = x, bx = y, dl = colour
draw_string:
    push ax
    push bx
    push cx
    push si
    push di
    push es

    cld
    mov cl, 8
    mov di, bx
    shl bx, cl              ; y * 256
    mov cl, 6
    shl di, cl              ; y * 64
    add di, bx
    add di, ax              ; di = y * 320 + x

    mov es, [cs:back_seg]       ; the back buffer, present copies it to the screen

ds_next:
    lodsb
    cmp al, 0
    je ds_done
    call fnt_glyph
    add di, 8               ; next cell
    jmp ds_next

ds_done:
    pop es
    pop di
    pop si
    pop cx
    pop bx
    pop ax
    ret

; draws one character at es:di, colour in dl
; al = ascii code, anything outside the table is just skipped
fnt_glyph:
    push ax
    push bx
    push cx
    push di

    sub al, 32
    jc fg_skip              ; below space
    cmp al, 91
    jae fg_skip             ; past 'z' after subtracting 32

    xor ah, ah
    mov cl, 3
    shl ax, cl              ; 8 bytes per glyph
    add ax, font_table
    mov bx, ax
    mov ch, 8               ; 8 rows

fg_row:
    mov al, [bx]
    inc bx
    push di
    mov cl, 8

fg_col:
    shl al, 1               ; leftmost bit drops into carry
    jnc fg_blank
    mov [es:di], dl

fg_blank:
    inc di
    dec cl
    jnz fg_col

    pop di
    add di, 320             ; down one row
    dec ch
    jnz fg_row

fg_skip:
    pop di
    pop cx
    pop bx
    pop ax
    ret

; ---------------------------------------------------------------
; font table: ascii 32 (space) up to 122 (z), 8 bytes per character
; each character is 8 rows, written as two db lines of 4 rows each
; 1 = pixel on, the leftmost bit is the leftmost pixel
; need another character later? fill in its rows, order matters
; ---------------------------------------------------------------
font_table:

    ; space
    db 00000000b, 00000000b, 00000000b, 00000000b
    db 00000000b, 00000000b, 00000000b, 00000000b

    ; ascii 33 to 46 not used, left blank
    times 112 db 0

    ; character /
    db 00000010b, 00000010b, 00000100b, 00001000b
    db 00010000b, 00100000b, 01000000b, 00000000b

    ; character 0
    db 00111100b, 01000010b, 01000110b, 01001010b
    db 01100010b, 01000010b, 00111100b, 00000000b

    ; character 1 - single-pixel stem
    db 00010000b, 00110000b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; character 2
    db 00111100b, 01000010b, 00000010b, 00001100b
    db 00010000b, 00100000b, 01111110b, 00000000b

    ; character 3
    db 00111100b, 01000010b, 00000010b, 00011100b
    db 00000010b, 01000010b, 00111100b, 00000000b

    ; character 4
    db 00001100b, 00010100b, 00100100b, 01000100b
    db 01111110b, 00000100b, 00000100b, 00000000b

    ; character 5
    db 01111110b, 01000000b, 01111100b, 00000010b
    db 00000010b, 01000010b, 00111100b, 00000000b

    ; character 6
    db 00111100b, 01000000b, 01000000b, 01111100b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; character 7
    db 01111110b, 00000010b, 00000100b, 00001000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; character 8
    db 00111100b, 01000010b, 01000010b, 00111100b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; character 9
    db 00111100b, 01000010b, 01000010b, 00111110b
    db 00000010b, 00000010b, 00111100b, 00000000b

    ; ascii 58 to 64 not used, left blank
    times 56 db 0

    ; character A
    db 00111100b, 01000010b, 01000010b, 01111110b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; character B
    db 01111100b, 01000010b, 01000010b, 01111100b
    db 01000010b, 01000010b, 01111100b, 00000000b

    ; character C
    db 00111100b, 01000010b, 01000000b, 01000000b
    db 01000000b, 01000010b, 00111100b, 00000000b

    ; character D
    db 01111100b, 01000010b, 01000010b, 01000010b
    db 01000010b, 01000010b, 01111100b, 00000000b

    ; character E
    db 01111110b, 01000000b, 01000000b, 01111100b
    db 01000000b, 01000000b, 01111110b, 00000000b

    ; character F
    db 01111110b, 01000000b, 01000000b, 01111100b
    db 01000000b, 01000000b, 01000000b, 00000000b

    ; character G
    db 00111100b, 01000010b, 01000000b, 01001110b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; character H
    db 01000010b, 01000010b, 01000010b, 01111110b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; character I - single-pixel stem
    db 00111000b, 00010000b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00111000b, 00000000b

    ; character J
    db 00011110b, 00000100b, 00000100b, 00000100b
    db 00000100b, 01000100b, 00111000b, 00000000b

    ; character K
    db 01000010b, 01000100b, 01001000b, 01110000b
    db 01001000b, 01000100b, 01000010b, 00000000b

    ; character L
    db 01000000b, 01000000b, 01000000b, 01000000b
    db 01000000b, 01000000b, 01111110b, 00000000b

    ; character M
    db 01000010b, 01100110b, 01011010b, 01011010b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; character N
    db 01000010b, 01100010b, 01010010b, 01001010b
    db 01000110b, 01000010b, 01000010b, 00000000b

    ; character O
    db 00111100b, 01000010b, 01000010b, 01000010b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; character P
    db 01111100b, 01000010b, 01000010b, 01111100b
    db 01000000b, 01000000b, 01000000b, 00000000b

    ; character Q
    db 00111100b, 01000010b, 01000010b, 01000010b
    db 01001010b, 01000100b, 00111010b, 00000000b

    ; character R
    db 01111100b, 01000010b, 01000010b, 01111100b
    db 01001000b, 01000100b, 01000010b, 00000000b

    ; character S
    db 00111100b, 01000010b, 01000000b, 00111100b
    db 00000010b, 01000010b, 00111100b, 00000000b

    ; character T - single-pixel stem
    db 01111110b, 00010000b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; character U
    db 01000010b, 01000010b, 01000010b, 01000010b
    db 01000010b, 01000010b, 00111100b, 00000000b

    ; character V
    db 01000010b, 01000010b, 01000010b, 01000010b
    db 00100100b, 00100100b, 00011000b, 00000000b

    ; character W
    db 01000010b, 01000010b, 01000010b, 01011010b
    db 01011010b, 01100110b, 01000010b, 00000000b

    ; character X
    db 01000010b, 00100100b, 00011000b, 00011000b
    db 00011000b, 00100100b, 01000010b, 00000000b

    ; character Y - single-pixel stem
    db 01000010b, 00100100b, 00010000b, 00010000b
    db 00010000b, 00010000b, 00010000b, 00000000b

    ; character Z
    db 01111110b, 00000010b, 00000100b, 00001000b
    db 00010000b, 00100000b, 01111110b, 00000000b

    ; ascii 91 to 100 not used, left blank
    times 80 db 0

    ; character e
    db 00000000b, 00000000b, 00111100b, 01000010b
    db 01111110b, 01000000b, 00111100b, 00000000b

    ; ascii 102 to 103 not used, left blank
    times 16 db 0

    ; character h
    db 01000000b, 01000000b, 01011100b, 01100010b
    db 01000010b, 01000010b, 01000010b, 00000000b

    ; character i - single-pixel stem
    db 00000000b, 00010000b, 00000000b, 00110000b
    db 00010000b, 00010000b, 00111000b, 00000000b

    ; ascii 106 not used, left blank
    times 8 db 0

    ; character k
    db 01000000b, 01000000b, 01000100b, 01001000b
    db 01110000b, 01001000b, 01000100b, 00000000b

    ; ascii 108 not used, left blank
    times 8 db 0

    ; character m
    db 00000000b, 00000000b, 01101000b, 01010100b
    db 01010100b, 01010100b, 01010100b, 00000000b

    ; ascii 110 to 122 not used, left blank
    times 104 db 0

; ---------------------------------------------------------------
; mini font for the hud (draw_tiny_str in hud.asm reads this)
; 5 rows per letter, up to 5 columns, leftmost dot is bit 7
; same order as tg_keys, so a new letter needs its key added there
; and its 5 rows added in the same spot below
; T, i and e were added at the end for the small "Time" label
; ---------------------------------------------------------------
tg_keys db "kmh/FUELTie", 0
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