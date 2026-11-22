; gfx.asm - shared drawing helpers
; NASM 0.98.39 friendly: no dot labels

; ---
; double buffering: every routine draws into back_seg (64000 bytes of ordinary memory),
; not into the screen. present copies the finished frame to the screen in one go, right
; after the vertical retrace, so the screen never shows a half drawn frame (no blinking)
; if dos has no memory for the buffer, back_seg stays 0xA000 and the game draws straight on
; the screen like it did before
; ---
back_seg dw 0xA000

; ---
; init_backbuffer: call once at the very start of the program (before anything else uses es)
; a .com program owns all the memory, so first give back what it does not need (it keeps
; 64 kb = 0x1000 paragraphs for the code and the stack), then ask dos for 4000 paragraphs
; ---
init_backbuffer:
    push ax
    push bx
    push es

    mov ax, cs
    mov es, ax                  ; es = our own segment, dos wants that for the resize
    mov ah, 0x4A
    mov bx, 0x1000
    int 0x21                    ; shrink our block to 64 kb
    mov ah, 0x48
    mov bx, 4000                ; 64000 bytes
    int 0x21
    jc ib_done                  ; no memory, back_seg stays on the screen
    mov [cs:back_seg], ax

ib_done:
    pop es
    pop bx
    pop ax
    ret

; ---
; present: end of every frame. waits for the vertical retrace, then copies the whole
; back buffer to the screen (64000 bytes as 16000 double words)
; ---
present:
    call wait_vsync             ; main.asm, also keeps the frame rate steady

    push ax
    push cx
    push si
    push di
    push ds
    push es

    mov ax, [cs:back_seg]
    cmp ax, 0xA000
    je pr_done                  ; drawing straight on the screen, nothing to copy

    mov ds, ax
    xor si, si
    mov ax, 0xA000
    mov es, ax
    xor di, di
    mov cx, 16000
    cld
    rep movsd

pr_done:
    pop es
    pop ds
    pop di
    pop si
    pop cx
    pop ax
    ret

; paints one pixel
; ax = x, bx = y, si = colour (low byte)
put_pixel:
    push ax
    push bx
    push dx
    push di
    push es

    mov di, ax              ; keep x safe, mul eats ax
    mov es, [cs:back_seg]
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
    mov es, [cs:back_seg]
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
