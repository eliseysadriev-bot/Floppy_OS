; Compact editor controls keep icon/text pixels at native size, trimming padding.
aw_layout_start:
aw_title_feedback:
    pushad
    cmp byte [title_down],217
    jne .clock
    cmp byte [dk_confirm],0
    jne .program
    call frame_begin
    call tr_title_draw
    call frame_end
    jmp .no
.clock:
    cmp byte [title_down], 236
    jne .program
    call frame_begin
    call ck_title_draw
    call frame_end
    jmp .no
.program:
    movzx eax, byte [mn_pr]
    cmp al, 0x27
    jb .no
    cmp al, 0x2B
    ja .no
    sub eax, 0x21
    mov edx, eax
    call frame_begin
    call program_title_draw
    call frame_end
    popad
    stc
    ret
.no:popad
    clc
    ret

; EBP=app ID. Return compact source/destination control records in ESI/ECX.
aw_control_table:
    mov esi, aw_paint_controls
    mov ecx, (aw_itge_controls-aw_paint_controls)/16
    cmp ebp, 3
    je .done
    mov esi, aw_itge_controls
    mov ecx, (aw_controls_end-aw_itge_controls)/16
    cmp ebp, 5
    jne .other
    cmp byte [it_have], 0
    jne .done
    mov ecx, 1
    ret
.other:
    xor ecx, ecx
.done:ret

; Physical local client point EAX/EBX -> source point. CF=matched a control.
aw_control_hit:
    push ecx
    push edx
    push esi
    call aw_control_table
    jmp aw_table_hit
aw_header_hit:
    push ecx
    push edx
    push esi
    call aw_header_table
aw_table_hit:
.next:
    test ecx, ecx
    jz .no
    movzx edx, word [esi+8]
    cmp eax, edx
    jb .skip
    movzx edx, word [esi+12]
    add dx, [esi+8]
    cmp eax, edx
    jae .skip
    movzx edx, word [esi+10]
    cmp ebx, edx
    jb .skip
    movzx edx, word [esi+14]
    add dx, [esi+10]
    cmp ebx, edx
    jae .skip
    cmp word [esi+2],364
    je .palette_point
    movzx edx, word [esi]
    sub dx, [esi+8]
    movsx edx, dx
    add eax, edx
    movzx edx, word [esi+4]
    sub dx, [esi+12]
    shr edx, 1
    add eax, edx
    movzx edx, word [esi+2]
    sub dx, [esi+10]
    movsx edx, dx
    add ebx, edx
    movzx edx, word [esi+6]
    sub dx, [esi+14]
    shr edx, 1
    add ebx, edx
    pop esi
    pop edx
    pop ecx
    stc
    ret
.palette_point:
    movzx ecx,word [esi+8]
    sub eax,ecx
    movzx ecx,word [esi+4]
    imul eax,ecx
    xor edx,edx
    movzx ecx,word [esi+12]
    div ecx
    movzx edx,word [esi]
    add eax,edx
    push eax
    movzx ecx,word [esi+10]
    mov eax,ebx
    sub eax,ecx
    movzx ecx,word [esi+6]
    imul eax,ecx
    xor edx,edx
    movzx ecx,word [esi+14]
    div ecx
    movzx edx,word [esi+2]
    lea ebx,[eax+edx]
    pop eax
    pop esi
    pop edx
    pop ecx
    stc
    ret
.skip:add esi, 16
    dec ecx
    jmp .next
.no:pop esi
    pop edx
    pop ecx
    clc
    ret

; Draw each compact control using native bitmap pixels and a 2-pixel frame.
aw_controls_draw:
    pushad
    call aw_control_table
    jmp aw_table_draw
aw_header_draw:
    pushad
    call aw_header_table
aw_table_draw:
.next:
    test ecx, ecx
    jz .done
    push ecx
    push esi
    mov edi, [aw_geom]
    movzx eax, word [esi+8]
    add eax, [edi]
    add eax, 2
    mov [r_x], eax
    movzx eax, word [esi+10]
    add eax, [edi+4]
    add eax, 2
    mov [r_y], eax
    movzx eax, word [esi+12]
    mov [r_w], eax
    movzx eax, word [esi+14]
    mov [r_h], eax
    mov dword [r_c],0
    cmp word [esi+2],364
    jne .ordinary_control
    call aw_palette_copy
    jmp .copied
.ordinary_control:
    cmp word [esi+6],24
    je .slider
    call fill_rect
    movzx eax, word [esi+6]
    sub ax, [esi+14]
    shr eax, 1
    add ax, [esi+2]
    add eax, 2
    imul eax, VID_ROW
    add eax, [aw_source]
    movzx edx, word [esi+4]
    sub dx, [esi+12]
    shr edx, 1
    add dx, [esi]
    lea eax,[eax+edx*4+8]
    mov ebx, VID_ROW
    mov ecx, [r_w]
    sub ecx, 4
    mov edx, [r_h]
    sub edx, 4
    mov esi, [r_x]
    add esi, 2
    mov edi, [r_y]
    add edi, 2
    call frame_copy
    jmp .copied
.slider:
    mov eax, [aw_source]
    add eax, 278*VID_ROW+8*4
    mov ebx, VID_ROW
    mov ecx, 80
    mov edx, 24
    mov esi, [r_x]
    mov edi, [r_y]
    call frame_copy
.copied:
    pop esi
    pop ecx
    add esi, 16
    dec ecx
    jmp .next
.done:popad
    ret

; source x,y,w,h, then destination x,y,w,h. No glyph scaling.
aw_paint_controls:
%assign N 0
%rep 7
    dw 4+(N&1)*44,88+(N/2)*44,40,40, 4+(N&1)*40,86+(N/2)*40,36,36
%assign N N+1
%endrep
    dw 8,278,80,24, 8,244,80,24
    dw 4,312,84,44, 4,272,84,36
    dw 6,364,86,184, 6,312,80,80
    dw 4,552,40,40, 4,404,36,36
    dw 48,552,40,40, 44,404,36,36
aw_itge_controls:
%assign N 0
%rep 9
    dw 8,86+N*46,48,42, 4+(N&1)*46,86+(N/2)*42,44,40
%assign N N+1
%endrep
    dw 4,504,20,36, 4,300,20,36
    dw 26,504,20,36, 26,300,20,36
    dw 48,504,20,36, 48,300,20,36
aw_controls_end:
aw_header_table:
    push eax
    mov word [aw_header_controls+20], 80
    mov word [aw_header_controls+28], 72
    cmp byte [ui_ru], 0
    je .ready
    mov word [aw_header_controls+20], 112
    mov word [aw_header_controls+28], 104
.ready:
    mov eax, ebp
    shl eax, 4
    mov ax, [aw_rect+eax+8]
    sub ax, 104
    mov [aw_header_controls+32], ax
    add ax, 8
    mov [aw_header_controls+40], ax
    mov esi, aw_header_controls
    mov ecx, 2
    cmp ebp, 1
    jne .done
    cmp byte [fl_view], 0
    je .done
    inc ecx
.done:
    pop eax
    ret
aw_header_controls:
    dw 4,42,80,34, 4,42,72,34
    dw 92,42,80,34, 84,42,72,34
    dw 700,42,96,34, 708,42,88,34
; File-menu rows use their registered button geometry, not ambiguous hit IDs.
ui_hover_cursor:
    cmp byte [cu_kind], 0
    jne .done
    cmp byte [t_id], 0
    je .done
    cmp byte [d2_dlg], 0
    jne .done
    cmp byte [d2_err], 0
    jne .done
    cmp byte [sv_who], 0
    jne .done
    cmp byte [fx_modal], 0
    jne .done
    pushad
    mov ecx, [ui_rect_count]
    imul esi, ecx, UI_RECT_BYTES
    add esi, UI_RECTS
.next:
    test ecx, ecx
    jz .end
    sub esi, UI_RECT_BYTES
    dec ecx
    movzx eax, byte [fz_hown]
    cmp eax, [esi+20]
    jne .next
    mov eax, [m_x]
    sub eax, [esi]
    cmp eax, [esi+8]
    jae .next
    mov eax, [m_y]
    sub eax, [esi+4]
    cmp eax, [esi+12]
    jae .next
    mov byte [cu_kind], 1
.end:popad
.done:ret

; The existing layout button remains available over modal dialogs.
language_mouse:
    pushad
    call language_modal
    jz .pass
    cmp byte [d2_wl], 0
    jne .pass
    cmp byte [d2_egg], 0
    jne .pass
    mov ecx, [m_x]
    sub ecx,[VID_EN_X]
    cmp ecx, 44
    ja .outside
    mov ecx, [m_y]
    sub ecx,[VID_EN_Y]
    cmp ecx, 36
    ja .outside
    mov cl, 1
    jmp .point
.outside:
    xor ecx, ecx
    cmp byte [mn_pr], 0x81
    jne .pass
.point:
    cmp byte [mn_pr], 0x81
    je .own_gesture
    cmp byte [btn_old], 0
    jne .pass
.own_gesture:
    cmp byte [drag], 0
    jne .pass
    cmp byte [aw_drag], 0
    jne .pass
    cmp byte [sb_drag], 0
    jne .pass
    mov [cu_kind], cl
    mov al, [m_btn]
    and al, 1
    cmp byte [mn_pr], 0x81
    je .held
    test al, al
    jz .consume
    cmp byte [btn_old], 0
    jne .pass
    mov byte [mn_pr], 0x81
    mov byte [mn_ov], 0x81
    jmp .draw
.held:
    mov byte [mn_ov], 0
    test cl, cl
    jz .released
    mov byte [mn_ov], 0x81
.released:
    test al, al
    jnz .draw
    mov byte [mn_pr], 0
    test cl, cl
    jz .draw
    xor byte [kb_ru], 1
.draw:
    mov [btn_old], al
    call mn_arrow
    jmp .yes
.consume:
    mov [btn_old], al
.yes:popad
    stc
    ret
.pass:popad
    clc
    ret
modal_language_draw:
    call language_modal
    jz .done
    jmp mn_arrow
.done:ret
aw_layout_end:
