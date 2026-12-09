; Registered button rectangles share press/release feedback.
; Each entry contains x, y, width, height, selected state and window owner.
UI_RECTS equ 0x64000
UI_RECT_BYTES equ 24
UI_RECT_MAX equ 128

ui_button_rect:
    pushad
    push dword [r_x]
    push dword [r_y]
    push dword [r_w]
    push dword [r_h]
    call aw_ui_rect
    mov esi, UI_RECTS
    mov ecx, [ui_rect_count]
.find:
    test ecx, ecx
    jz .append
    mov eax, [r_x]
    cmp eax, [esi]
    jne .next
    mov eax, [r_y]
    cmp eax, [esi+4]
    jne .next
    movzx eax, byte [ui_draw_owner]
    cmp eax, [esi+20]
    je .store
.next:
    add esi, UI_RECT_BYTES
    dec ecx
    jmp .find
.append:
    cmp dword [ui_rect_count], UI_RECT_MAX
    jae .done
    inc dword [ui_rect_count]
.store:
    mov eax, [r_x]
    mov [esi], eax
    mov eax, [r_y]
    mov [esi+4], eax
    mov eax, [r_w]
    mov [esi+8], eax
    mov eax, [r_h]
    mov [esi+12], eax
    mov [esi+16], edi
    movzx eax, byte [ui_draw_owner]
    mov [esi+20], eax
.done:
    pop dword [r_h]
    pop dword [r_w]
    pop dword [r_y]
    pop dword [r_x]
    popad
    ret

ui_controls_paint:
    cmp byte [ui_pending], 0
    je .done
    cmp dword [ui_selected], 0
    jne .done
    pushad
    mov esi, ui_bounds
    mov edi, r_x
    mov ecx, 4
    rep movsd
    push dword [r_fn]
    mov dword [r_fn], 0x18
    mov dword [r_c], 15
    call fill_rect
    pop dword [r_fn]
    popad
.done:
    ret

; Called after the normal button edge detector. Replay preserves each control's
; existing action, including controls that already have native release handling.
ui_controls_event:
    cmp byte [ui_replay], 0
    jne .ignore
    cmp byte [ui_pending], 0
    jne .release
    test bl, bl
    jz .ignore
    cmp byte [sv_who], 0
    jne .ignore
    cmp byte [d2_dlg], 0
    je .not_modal_context
    cmp byte [dl_ctx], 0
    je .ignore
    mov al, [t_id]
    cmp al, 55
    je .not_modal_context
    cmp al, 56
    jne .ignore
.not_modal_context:
    cmp byte [d2_nm], 0
    jne .ignore
    cmp byte [d2_err], 0
    jne .ignore
    cmp byte [dk_confirm], 0
    jne .ignore
    cmp byte [hp_on], 0
    je .help_closed
    cmp dword [m_y], 80
    jae .ignore
.help_closed:
    ; Native resize handles and inputs are never ordinary buttons.
    mov al, [t_id]
    cmp al, 252
    je .ignore
    cmp al, 138
    je .ignore
    cmp byte [fx_modal], 0
    je .not_file_question
    mov al, [t_id]
    cmp al, 72
    jb .ignore
    cmp al, 76
    ja .ignore
    cmp al, 74
    je .ignore
.not_file_question:
    pushad
    mov ecx, [ui_rect_count]
    imul esi, ecx, UI_RECT_BYTES
    add esi, UI_RECTS
.find:
    test ecx, ecx
    jz .missing
    sub esi, UI_RECT_BYTES
    dec ecx
    movzx eax, byte [fz_hown]
    cmp eax, [esi+20]
    jne .find
    mov eax, [m_x]
    sub eax, [esi]
    cmp eax, [esi+8]
    jae .find
    mov eax, [m_y]
    sub eax, [esi+4]
    cmp eax, [esi+12]
    jae .find
    mov edi, ui_bounds
    push esi
    mov ecx, 4
    rep movsd
    pop esi
    mov eax, [esi+16]
    mov [ui_selected], eax
    mov al, [t_id]
    mov [ui_target], al
    mov al, [fz_hown]
    mov [ui_owner], al
    mov byte [ui_pending], 1
    call ui_controls_paint
    popad
    stc
    ret
.missing:
    popad
.ignore:
    clc
    ret
.release:
    test bl, bl
    jnz .handled
    pushad
    call ui_controls_paint
    mov byte [ui_pending], 0
    mov al, [t_id]
    cmp al, [ui_target]
    jne .cancel
    mov al, [fz_hown]
    cmp al, [ui_owner]
    jne .cancel
    mov eax, [m_x]
    sub eax, [ui_bounds]
    cmp eax, [ui_bounds+8]
    jae .cancel
    mov eax, [m_y]
    sub eax, [ui_bounds+4]
    cmp eax, [ui_bounds+12]
    jae .cancel
    mov byte [ui_replay], 1
    push dword [m_btn]
    mov byte [m_btn], 1
    mov byte [btn_old], 0
    call mouse_event
    mov byte [m_btn], 0
    mov byte [btn_old], 1
    call mouse_event
    pop eax
    mov [m_btn], al
    mov byte [btn_old], 0
    mov byte [ui_replay], 0
    popad
    stc
    ret
.cancel:
    popad
.handled:
    stc
    ret

; Wheel packets are drained atomically outside the IRQ.
mouse_scroll:
    xor eax, eax
    xchg eax, [mouse_wheel_delta]
    test eax, eax
    jz .idle
    pushad
    cmp byte [m_btn], 0
    jne .done
    cmp byte [d2_dlg], 0
    jne .done
    cmp byte [sv_who], 0
    jne .done
    cmp byte [pw_open], 0
    jne .done
    cmp byte [d2_err], 0
    jne .done
    cmp byte [fx_modal], 0
    jne .done
    cmp byte [hp_on], 0
    jne .done
    call aw_wheel
    jc .done
    imul eax, 3
    mov ebp, eax
    cmp byte [fz_hown], 6
    je .main
    cmp byte [fz_hown], 0
    jne .done
    cmp dword [m_y], 80
    jb .done
    cmp byte [d2_itge], 0
    jne .itge
    cmp byte [d2_paint],0
    je .not_paint_wheel
    mov eax,ebp
    call paint_wheel
    jmp .done
.not_paint_wheel:
    cmp byte [d2_text],0
    jne .text
    cmp byte [d2_files], 0
    jne .files
    jmp .done
.main:
    mov byte [sb_ctx], 0
    call mlayout
    mov eax, [msy]
    shl ebp, 3
    add eax, ebp
    mov edx, [mv_ch]
    sub edx, [mv_vh]
    mov edi, msy
    jmp .set
.files:
    cmp byte [t_id], 99
    je .file_list
    cmp byte [t_id], 80
    jb .done
    cmp byte [t_id], 93
    ja .done
.file_list:
    cmp byte [fx_mode], 0
    je .ordinary_file_list
    mov byte [sb_ctx], 6
    mov eax, [fx_scroll]
    add eax, ebp
    mov edx, [fx_count]
    sub edx, [fx_visible]
    mov edi, fx_sbo
    shl eax, 5
    shl edx, 5
    jmp .set
.ordinary_file_list:
    mov byte [sb_ctx], 3
    movzx eax, byte [fl_scr]
    add eax, ebp
    movzx edx, byte [fl_cnt]
    sub edx,[native_file_rows]
    xor edi, edi
    jmp .clamp
.text:
    mov byte [sb_ctx], 2
    call tx_total
    mov edx, eax
    sub edx, 16
    cmp byte [txl_mode], 0
    je .grid
    mov eax,[native_doc_h]
    sub eax,8
    xor edx,edx
    div dword [VID_GLYPH_H]
    mov ecx,eax
    call tx_total
    mov edx,eax
    sub edx,ecx
    mov edi, txl_top
    mov eax, [edi]
    add eax, ebp
    jmp .set
.grid:
    movzx eax, byte [t2_top]
    add eax, ebp
    xor edi, edi
.clamp:
    test edx, edx
    jle .done
    cmp eax, edx
    cmovg eax, edx
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    shl eax, 5
    cmp byte [sb_ctx], 2
    jne .file_pos
    mov [t2_sbo], eax
    jmp .render
.file_pos:
    mov [fl_sbo], eax
    jmp .render
.set:
    test edx, edx
    jle .done
    cmp eax, edx
    cmovg eax, edx
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    cmp eax, [edi]
    je .done
    mov [edi], eax
.render:
    call scroll_frame_show
.done:
    popad
    stc
    ret
.itge:
    mov eax, ebp
    imul eax, 16
    call itge_wheel
    jmp .done
.idle:
    clc
    ret

ui_rect_count dd 0
ui_draw_owner db 0
ui_pending db 0
ui_replay db 0
ui_target db 0
ui_owner db 0
ui_selected dd 0
ui_bounds times 4 dd 0

