; font.asm - 8x8 font table and draw_string
; glyphs use an 8x8 cell with a spare bottom row
; I, T and Y use single-pixel stems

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

    mov ax, 0xA000
    mov es, ax

.next:
    lodsb
    cmp al, 0
    je .done
    call fnt_glyph
    add di, 8               ; next cell
    jmp .next

.done:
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
    jc .skip                ; below space
    cmp al, 91
    jae .skip               ; past 'z' after subtracting 32

    xor ah, ah
    mov cl, 3
    shl ax, cl              ; 8 bytes per glyph
    add ax, font_table
    mov bx, ax
    mov ch, 8               ; 8 rows

.row:
    mov al, [bx]
    inc bx
    push di
    mov cl, 8

.col:
    shl al, 1               ; leftmost bit drops into carry
    jnc .blank
    mov [es:di], dl

.blank:
    inc di
    dec cl
    jnz .col

    pop di
    add di, 320             ; down one row
    dec ch
    jnz .row

.skip:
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
    db 0b00000000, 0b00000000, 0b00000000, 0b00000000
    db 0b00000000, 0b00000000, 0b00000000, 0b00000000

    ; ascii 33 to 46 not used, left blank
    times 112 db 0

    ; character /
    db 0b00000010, 0b00000010, 0b00000100, 0b00001000
    db 0b00010000, 0b00100000, 0b01000000, 0b00000000

    ; character 0
    db 0b00111100, 0b01000010, 0b01000110, 0b01001010
    db 0b01100010, 0b01000010, 0b00111100, 0b00000000

    ; character 1
    db 0b00011000, 0b00111000, 0b00011000, 0b00011000
    db 0b00011000, 0b00011000, 0b00111100, 0b00000000

    ; character 2
    db 0b00111100, 0b01000010, 0b00000010, 0b00001100
    db 0b00010000, 0b00100000, 0b01111110, 0b00000000

    ; character 3
    db 0b00111100, 0b01000010, 0b00000010, 0b00011100
    db 0b00000010, 0b01000010, 0b00111100, 0b00000000

    ; character 4
    db 0b00001100, 0b00010100, 0b00100100, 0b01000100
    db 0b01111110, 0b00000100, 0b00000100, 0b00000000

    ; character 5
    db 0b01111110, 0b01000000, 0b01111100, 0b00000010
    db 0b00000010, 0b01000010, 0b00111100, 0b00000000

    ; character 6
    db 0b00111100, 0b01000000, 0b01000000, 0b01111100
    db 0b01000010, 0b01000010, 0b00111100, 0b00000000

    ; character 7
    db 0b01111110, 0b00000010, 0b00000100, 0b00001000
    db 0b00010000, 0b00010000, 0b00010000, 0b00000000

    ; character 8
    db 0b00111100, 0b01000010, 0b01000010, 0b00111100
    db 0b01000010, 0b01000010, 0b00111100, 0b00000000

    ; character 9
    db 0b00111100, 0b01000010, 0b01000010, 0b00111110
    db 0b00000010, 0b00000010, 0b00111100, 0b00000000

    ; ascii 58 to 64 not used, left blank
    times 56 db 0

    ; character A
    db 0b00111100, 0b01000010, 0b01000010, 0b01111110
    db 0b01000010, 0b01000010, 0b01000010, 0b00000000

    ; character B
    db 0b01111100, 0b01000010, 0b01000010, 0b01111100
    db 0b01000010, 0b01000010, 0b01111100, 0b00000000

    ; character C
    db 0b00111100, 0b01000010, 0b01000000, 0b01000000
    db 0b01000000, 0b01000010, 0b00111100, 0b00000000

    ; character D
    db 0b01111100, 0b01000010, 0b01000010, 0b01000010
    db 0b01000010, 0b01000010, 0b01111100, 0b00000000

    ; character E
    db 0b01111110, 0b01000000, 0b01000000, 0b01111100
    db 0b01000000, 0b01000000, 0b01111110, 0b00000000

    ; character F
    db 0b01111110, 0b01000000, 0b01000000, 0b01111100
    db 0b01000000, 0b01000000, 0b01000000, 0b00000000

    ; character G
    db 0b00111100, 0b01000010, 0b01000000, 0b01001110
    db 0b01000010, 0b01000010, 0b00111100, 0b00000000

    ; character H
    db 0b01000010, 0b01000010, 0b01000010, 0b01111110
    db 0b01000010, 0b01000010, 0b01000010, 0b00000000

    ; character I - single-pixel stem
    db 0b00111000, 0b00010000, 0b00010000, 0b00010000
    db 0b00010000, 0b00010000, 0b00111000, 0b00000000

    ; character J
    db 0b00011110, 0b00000100, 0b00000100, 0b00000100
    db 0b00000100, 0b01000100, 0b00111000, 0b00000000

    ; character K
    db 0b01000010, 0b01000100, 0b01001000, 0b01110000
    db 0b01001000, 0b01000100, 0b01000010, 0b00000000

    ; character L
    db 0b01000000, 0b01000000, 0b01000000, 0b01000000
    db 0b01000000, 0b01000000, 0b01111110, 0b00000000

    ; character M
    db 0b01000010, 0b01100110, 0b01011010, 0b01011010
    db 0b01000010, 0b01000010, 0b01000010, 0b00000000

    ; character N
    db 0b01000010, 0b01100010, 0b01010010, 0b01001010
    db 0b01000110, 0b01000010, 0b01000010, 0b00000000

    ; character O
    db 0b00111100, 0b01000010, 0b01000010, 0b01000010
    db 0b01000010, 0b01000010, 0b00111100, 0b00000000

    ; character P
    db 0b01111100, 0b01000010, 0b01000010, 0b01111100
    db 0b01000000, 0b01000000, 0b01000000, 0b00000000

    ; character Q
    db 0b00111100, 0b01000010, 0b01000010, 0b01000010
    db 0b01001010, 0b01000100, 0b00111010, 0b00000000

    ; character R
    db 0b01111100, 0b01000010, 0b01000010, 0b01111100
    db 0b01001000, 0b01000100, 0b01000010, 0b00000000

    ; character S
    db 0b00111100, 0b01000010, 0b01000000, 0b00111100
    db 0b00000010, 0b01000010, 0b00111100, 0b00000000

    ; character T - single-pixel stem
    db 0b01111110, 0b00010000, 0b00010000, 0b00010000
    db 0b00010000, 0b00010000, 0b00010000, 0b00000000

    ; character U
    db 0b01000010, 0b01000010, 0b01000010, 0b01000010
    db 0b01000010, 0b01000010, 0b00111100, 0b00000000

    ; character V
    db 0b01000010, 0b01000010, 0b01000010, 0b01000010
    db 0b00100100, 0b00100100, 0b00011000, 0b00000000

    ; character W
    db 0b01000010, 0b01000010, 0b01000010, 0b01011010
    db 0b01011010, 0b01100110, 0b01000010, 0b00000000

    ; character X
    db 0b01000010, 0b00100100, 0b00011000, 0b00011000
    db 0b00011000, 0b00100100, 0b01000010, 0b00000000

    ; character Y - single-pixel stem
    db 0b01000010, 0b00100100, 0b00010000, 0b00010000
    db 0b00010000, 0b00010000, 0b00010000, 0b00000000

    ; character Z
    db 0b01111110, 0b00000010, 0b00000100, 0b00001000
    db 0b00010000, 0b00100000, 0b01111110, 0b00000000

    ; ascii 91 to 100 not used, left blank
    times 80 db 0

    ; character e
    db 0b00000000, 0b00000000, 0b00111100, 0b01000010
    db 0b01111110, 0b01000000, 0b00111100, 0b00000000

    ; ascii 102 to 103 not used, left blank
    times 16 db 0

    ; character h
    db 0b01000000, 0b01000000, 0b01011100, 0b01100010
    db 0b01000010, 0b01000010, 0b01000010, 0b00000000

    ; character i
    db 0b00000000, 0b00011000, 0b00000000, 0b00111000
    db 0b00011000, 0b00011000, 0b00111100, 0b00000000

    ; ascii 106 not used, left blank
    times 8 db 0

    ; character k
    db 0b01000000, 0b01000000, 0b01000100, 0b01001000
    db 0b01110000, 0b01001000, 0b01000100, 0b00000000

    ; ascii 108 not used, left blank
    times 8 db 0

    ; character m
    db 0b00000000, 0b00000000, 0b01101000, 0b01010100
    db 0b01010100, 0b01010100, 0b01010100, 0b00000000

    ; ascii 110 to 122 not used, left blank
    times 104 db 0