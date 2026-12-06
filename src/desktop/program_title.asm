; Shared fullscreen title controls, using the existing native glyphs.
; Placed after the fixed boot-menu entry, inside existing kernel padding.
program_title_draw:
    pushad
    xor edi, edi
    lea ecx, [edx + 1]
    cmp cl, [mn_pr]
    jne .min_draw
    cmp cl, [mn_ov]
    jne .min_draw
    inc edi
.min_draw:
    mov eax, 736
    mov ebx, 8
    call mn_btn
    xor edi, edi
    lea ecx, [edx + 0x21]
    cmp cl, [mn_pr]
    jne .close_draw
    cmp cl, [mn_ov]
    jne .close_draw
    inc edi
.close_draw:
    mov eax, 764
    mov ebx, 8
    call xbtn
    popad
    ret

; EDX=fullscreen minimize index. AL=control code, or zero outside controls.
program_title_hit:
    mov eax, [m_x]
    mov ebx, [m_y]
    cmp ebx, 8
    jb .none
    cmp ebx, 30
    jae .none
    cmp eax, 736
    jb .none
    cmp eax, 760
    jb .minimize
    cmp eax, 764
    jb .none
    cmp eax, 788
    jae .none
    lea eax, [edx + 0x21]
    ret
.minimize:
    lea eax, [edx + 1]
    ret
.none:
    xor eax, eax
    ret

; The caller validates the close code and keeps the release/cancel latch.
program_title_close:
    sub eax, 0x27
    jmp [program_close_handlers + eax*4]
program_close_handlers dd text_exit, files_close, paint_exit, itge_exit, boil_close
