input_fields_start:
; Shared command-line caret and editing for FloTerm and TVOS.
tr_caret db 0
tr_drawlen db 0
tr_delete_at_caret:
    pushad
    movzx eax, byte [tr_caret]
    movzx ecx, byte [tr_inlen]
    sub ecx, eax
    jbe .done
    lea edi, [tr_in + eax]
    lea esi, [edi + 1]
    cld
    rep movsb
    dec byte [tr_inlen]
    call tr_repaint_input
.done:
    popad
    ret

tr_repaint_input:
    pushad
    movzx ebp, byte [tr_inlen]
    mov al, [tr_drawlen]
    mov [tr_inlen], al
.erase:
    cmp byte [tr_inlen], 0
    je .print
    call tr_screen_bsp
    jmp .erase
.print:
    mov eax, ebp
    mov [tr_inlen], al
    mov [tr_drawlen], al
    xor ebx, ebx
.next:
    cmp ebx, ebp
    jae .done
    mov al, [tr_in + ebx]
    call tr_ch
    inc ebx
    jmp .next
.done:
    popad
    ret

; Return transcript row EAX and column EDX without moving its write head.
tr_caret_position:
    movzx eax, byte [tr_caret]
    add eax, [tr_startcol]
    xor edx, edx
    div dword [tr_width]
    add eax, [tr_startln]
    cmp eax, [tr_ln]
    jbe .done
    mov eax, [tr_ln]
    mov edx, [tr_width]
    dec edx
.done:ret

tr_navigation:
    cmp al, 0x97
    jne .move
    cmp byte [tr_selected], 0
    jne tr_clear_selected
    jmp tr_delete_at_caret
.move:
    mov dl, [tr_caret]
    cmp al, 0x95
    jne .not_home
    xor edx, edx
    jmp .set
.not_home:
    cmp al, 0x96
    jne .step
    mov dl, [tr_inlen]
    jmp .set
.step:
    cmp byte [shift], 0
    jne .single
    cmp byte [tr_selected], 0
    je .single
    mov dl, [tr_sel_a]
    mov dh, [tr_sel_b]
    cmp dl, dh
    jbe .ordered
    xchg dl, dh
.ordered:
    cmp al, 0x93
    je .set
    mov dl, dh
    jmp .set
.single:
    cmp al, 0x93
    jne .right
    test dl, dl
    jz .set
    dec dl
    jmp .set
.right:
    cmp dl, [tr_inlen]
    jae .set
    inc dl
.set:
    cmp byte [shift], 0
    jne .extend
    mov [tr_sel_a], dl
.extend:
    mov [tr_caret], dl
    mov [tr_sel_b], dl
    mov byte [tr_selected], 0
    cmp dl, [tr_sel_a]
    je .done
    mov byte [tr_selected], 1
.done:ret

tr_caret_row dd 0
tr_caret_column dd 0

input_fields_end:
