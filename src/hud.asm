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