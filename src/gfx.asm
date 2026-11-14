; gfx.asm - shared drawing helpers
; NASM 0.98.39 friendly: no dot labels

; paints one pixel
; ax = x, bx = y, si = colour (low byte)
put_pixel:
    push ax
    push bx
    push dx
    push di
    push es

    mov di, ax              ; keep x safe, mul eats ax
    mov ax, 0xA000
    mov es, ax
    mov ax, 320
    mul bx                  ; ax = y * 320
    add di, ax
    mov ax, si
    mov [es:di], al

    pop es
    pop di
    pop dx
    pop bx
    pop ax
    ret

; paints a solid box
; ax = x, bx = y, cx = width, dx = height, si = colour (low byte)
fill_rect:
    push ax
    push bx
    push cx
    push dx
    push di
    push bp
    push es

    cmp dx, 0
    je fr_done              ; nothing to draw

    mov bp, cx              ; width, cx gets used up by rep
    mov di, ax              ; x
    mov ax, 0xA000
    mov es, ax
    cld

    mov ah, bl
    xor al, al              ; ax = y * 256 (y is under 256 so this works)
    mov cl, 6
    shl bx, cl              ; bx = y * 64
    add ax, bx              ; ax = y * 320
    add di, ax

    mov ax, si              ; colour goes in al for stosb
fr_row:
    mov cx, bp
    push di
    rep stosb               ; one row
    pop di
    add di, 320             ; next row down
    dec dx
    jnz fr_row

fr_done:
    pop es
    pop bp
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret