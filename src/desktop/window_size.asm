; Ordinary native program windows only. System/file/error modals never enter here.
ws_geom dd 0, ab_x, st_x, ck_x, tr_x, dk_x, mx0, calc_x0, cal_x, tm_x
ws_saved times 10*4 dd 0
ws_mask dd 0

; AL=native floating window ID, 1..9.
ws_toggle:
    pushad
    movzx ebp, al
    mov esi, [ws_geom+ebp*4]
    lea edi, [ebp*4]
    shl edi, 2
    add edi, ws_saved
    btc dword [ws_mask], ebp
    jc .restore
    mov ecx, 4
    rep movsd
    mov edi, [ws_geom+ebp*4]
    xor eax, eax
    stosd
    stosd
    mov eax, 800
    stosd
    mov eax, 600
    stosd
    jmp .done
.restore:
    xchg esi, edi
    mov ecx, 4
    rep movsd
.done:
    mov byte [hp_on], 0
    popad
    ret

; Title order: minus, square, X. DL=window ID.
ws_draw:
    pushad
    movzx edx, dl
    cmp edx, 8
    jne .visible
    call cal_is_minimized
    test eax, eax
    jnz .done
.visible:
    cmp edx, 7
    jne .square_only
    mov eax, [calc_x0]
    add eax, [calc_w]
    sub eax, 88
    mov ebx, [calc_y0]
    add ebx, 8
    xor edi, edi
    cmp byte [mn_pr], 12
    jne .min_draw
    cmp byte [mn_ov], 12
    jne .min_draw
    inc edi
.min_draw:
    call mn_btn
.square_only:
    mov esi, [ws_geom+edx*4]
    mov eax, [esi]
    add eax, [esi+8]
    sub eax, 60
    mov ebx, [esi+4]
    add ebx, 8
    add dl, 0x90
    xor edi, edi
    cmp dl, [mn_pr]
    jne .draw
    cmp dl, [mn_ov]
    jne .draw
    inc edi
.draw:
    call square_btn
.done:
    popad
    ret

square_btn:
    pushad
    mov [xb_x], eax
    mov [xb_y], ebx
    call btn_colors
    mov [r_x], eax
    mov [r_y], ebx
    mov dword [r_w], 24
    mov dword [r_h], 22
    mov eax, [xb_bg]
    mov [r_c], eax
    call fill_rect
    mov eax, [xb_x]
    add eax, 5
    mov [r_x], eax
    mov eax, [xb_y]
    add eax, 4
    mov [r_y], eax
    mov dword [r_w], 14
    mov dword [r_h], 14
    mov eax, [xb_fg]
    mov [r_c], eax
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    mov dword [r_w], 10
    mov dword [r_h], 10
    mov eax, [xb_bg]
    mov [r_c], eax
    call fill_rect
    popad
    ret

; DL=window ID; set mn_ov if the pointer is over its square.
ws_hit:
    pushad
    movzx edx, dl
    cmp edx, 8
    jne .visible
    call cal_is_minimized
    test eax, eax
    jnz .done
.visible:
    mov esi, [ws_geom+edx*4]
    mov eax, [m_x]
    sub eax, [esi]
    mov ecx, [esi+8]
    sub ecx, 60
    sub eax, ecx
    cmp eax, 24
    jae .done
    mov eax, [m_y]
    sub eax, [esi+4]
    sub eax, 8
    cmp eax, 22
    jae .done
    add dl, 0x90
    mov [mn_ov], dl
.done:
    popad
    ret

; Fullscreen FloCalc keypad. ESI=immutable 18-record table; output stays in RAM.
calc_scale_grid:
    pushad
    mov edi, 0x2E4000
    mov ebp, 18
.record:
    movzx eax, word [esi]
    sub eax, 16
    imul eax, 192
    xor edx, edx
    mov ecx, 84
    div ecx
    add eax, 16
    mov [edi], ax
    movzx eax, word [esi+2]
    sub eax, 164
    imul eax, 84
    xor edx, edx
    mov ecx, 56
    div ecx
    add eax, 164
    mov [edi+2], ax
    movzx eax, word [esi+4]
    add eax, 8
    imul eax, 192
    xor edx, edx
    mov ecx, 84
    div ecx
    sub eax, 8
    mov [edi+4], ax
    movzx eax, word [esi+6]
    add eax, 8
    imul eax, 84
    xor edx, edx
    mov ecx, 56
    div ecx
    sub eax, 8
    mov [edi+6], ax
    mov ax, [esi+8]
    mov [edi+8], ax
    add esi, 10
    add edi, 10
    dec ebp
    jnz .record
    popad
    ret
