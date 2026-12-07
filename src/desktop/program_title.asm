; Shared fullscreen title controls, using the existing native glyphs.
; Placed after the fixed boot-menu entry, inside existing kernel padding.
program_title_draw:
    cmp byte [aw_ctx], 0
    jne aw_title_skip
    pushad
    call aw_title_xy
    add eax, 28
    xor edi, edi
    lea ecx, [edx+0xB0]
    cmp cl, [mn_pr]
    jne .square
    cmp cl, [mn_ov]
    jne .square
    inc edi
.square:
    call square_btn
    xor edi, edi
    lea ecx, [edx + 1]
    cmp cl, [mn_pr]
    jne .min_draw
    cmp cl, [mn_ov]
    jne .min_draw
    inc edi
.min_draw:
    call aw_title_xy
    call mn_btn
    xor edi, edi
    lea ecx, [edx + 0x21]
    cmp cl, [mn_pr]
    jne .close_draw
    cmp cl, [mn_ov]
    jne .close_draw
    inc edi
.close_draw:
    call aw_title_xy
    add eax, 56
    call xbtn
    popad
    ret

aw_title_skip:
    ret

; EDX=fullscreen minimize index. AL=control code, or zero outside controls.
program_title_hit:
    call aw_title_xy
    mov ecx, [m_y]
    sub ecx, ebx
    cmp ecx, 22
    jae .none
    mov ecx, [m_x]
    sub ecx, eax
    cmp ecx, 0
    jl .none
    cmp ecx, 24
    jl .minimize
    cmp ecx, 28
    jl .none
    cmp ecx, 52
    jl .square
    cmp ecx, 56
    jl .none
    cmp ecx, 80
    jge .none
    lea eax, [edx+0x21]
    ret
.square:lea eax, [edx+0xB0]
    ret
.minimize:lea eax, [edx+1]
    ret
.none:xor eax, eax
    ret

; The caller validates the close code and keeps the release/cancel latch.
program_title_close:
    sub eax, 0x27
    jmp [program_close_handlers + eax*4]
program_close_handlers dd text_exit, files_close, paint_exit, itge_exit, boil_close
