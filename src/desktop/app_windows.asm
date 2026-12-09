; Native-size retained application viewports. Documents remain owned by apps.
; Logical 800x600 coordinates never scale glyphs or alter document pixels.
AW_BASE equ VID_AW_BASE
AW_BYTES equ VID_FRAME_BYTES
AW_BACK equ VID_AW_BACK
aw_hover db 0
aw_mode dd 0
aw_valid dd 0
aw_ctx db 0
aw_depth dd 0
aw_id dd 0
aw_mouse_x dd 0
aw_mouse_y dd 0
aw_panx times 6 dd 0
aw_pany times 6 dd 0
aw_rect times 6 dd 72, 48, 640, 480
aw_scroll db 0
aw_down db 0
aw_client_down db 0
aw_drag db 0
aw_newx dd 0
aw_newy dd 0
aw_grabx dd 0
aw_graby dd 0
aw_neww dd 0
aw_newh dd 0
aw_offset dd 0
aw_cw times 6 dd 800
aw_ch times 6 dd 520
aw_vw times 6 dd 0
aw_vh times 6 dd 0
aw_bar times 6 db 0

; EAX=app ID. Return its fixed-size retained surface in ESI.
aw_surface:
    lea esi, [eax-1]
    imul esi, AW_BYTES
    add esi, AW_BASE
    ret

; EAX=app ID; EDI=geometry. CF=windowed.
aw_geometry:
    test eax, eax
    jz .no
    bt dword [aw_mode], eax
    jnc .no
    lea edi, [eax*4]
    shl edi, 2
    add edi, aw_rect
    stc
    ret
.no:clc
    ret

aw_is_window:
    call hp_id
    movzx eax, al
    jmp aw_geometry

; Wrapper context batches all app drawing and converts mouse coordinates.
aw_enter:
    cmp dword [aw_depth], 0
    je .outer
    inc dword [aw_depth]
    ret
.outer:
    call aw_geometry
    jnc .done
    mov dword [aw_depth], 1
    mov [aw_id], eax
    call frame_begin
    push eax
    mov esi, RENDER_CANVAS
    mov edi, AW_BACK
    mov ecx, AW_BYTES/4
    rep movsd
    pop eax
    call aw_surface
    bt dword [aw_valid], eax
    jc .copy
    push edi
    mov edi, esi
    mov eax, VID_INDEX_FLAG|15
    mov ecx, AW_BYTES/4
    rep stosd
    pop edi
.copy:
    mov edi, RENDER_CANVAS
    mov ecx, AW_BYTES/4
    rep movsd
    mov al, 1
    call aw_bind_mouse
    call aw_list_bind
    cmp dword [aw_id], 5
    jne .done
    mov eax, [it_scroll]
    call it_setscroll
.done:ret

; Only coordinate handoff is atomic; interrupts remain enabled while drawing.
aw_bind_mouse:
    pushfd
    cli
    mov dl, al
    mov eax, [m_x]
    mov [aw_mouse_x], eax
    mov eax, [m_y]
    mov [aw_mouse_y], eax
    mov [aw_ctx], dl
    mov eax,[aw_id]
    shl eax,4
    add eax,aw_rect
    mov ecx,[eax+8]
    sub ecx,4
    mov ebx,800
    cmp ecx,ebx
    cmovb ecx,ebx
    mov [VID_DRAW_W],ecx
    mov ecx,[eax+12]
    sub ecx,4
    mov ebx,600
    cmp ecx,ebx
    cmovb ecx,ebx
    mov [VID_DRAW_H],ecx
    cmp dword [aw_id],3
    jne .bounds_ready
    mov dword [VID_DRAW_W],VID_MAX_W
    mov dword [VID_DRAW_H],VID_MAX_H
.bounds_ready:
    call mclip_off
    call aw_map_mouse
    popfd
    ret
aw_unmap_mouse:
    pushfd
    cli
    mov eax, [aw_mouse_x]
    mov [m_x], eax
    mov eax, [aw_mouse_y]
    mov [m_y], eax
    mov byte [aw_ctx],0
    call VID_ROOT
    call mclip_off
    popfd
    ret

aw_map_mouse:
    mov eax, [aw_id]
    lea edi, [eax*4]
    shl edi, 2
    add edi, aw_rect
    mov ecx, [edi+8]
    sub ecx, 4
    mov [native_client_w], ecx
    mov eax, [edi+12]
    sub eax, 100
    mov [native_doc_h], eax
    push eax
    sub eax, 6
    shr eax, 5
    mov [native_doc_rows], eax
    pop eax
    sub eax, 50
    shr eax, 5
    mov [native_file_rows], eax
    mov dword [native_doc_dx], 0
    cmp dword [aw_id], 5
    jne .no_doc_shift
    mov eax, [aw_panx+5*4]
    add eax, 65
    mov [native_doc_dx], eax
.no_doc_shift:
    mov eax, [aw_mouse_x]
    sub eax, [edi]
    sub eax, 2
    mov ebx, [aw_mouse_y]
    sub ebx, [edi+4]
    sub ebx, 2
    mov ebp, [aw_id]
    cmp ebx, 80
    jge .body_point
    cmp ebx, 42
    jl .store
    cmp ebx, 76
    jae .store
    call aw_header_hit
    jc .store
    mov eax, -10000
    jmp .store
.body_point:
    mov ebp, [aw_id]
    push eax
    call aw_popup_active
    pop eax
    jnz .store
    call aw_control_hit
    jc .store
    cmp ebp, 3
    je .paint
    cmp ebp, 5
    jne .ordinary
    cmp byte [it_menu], 0
    jne .store
    cmp byte [it_cp], 0
    jne .store
    cmp eax, 100
    jl .blank
    add eax, 65
    add eax,[aw_panx+ebp*4]
    jmp .store
.paint:
    cmp byte [pa_menu], 0
    jne .store
    cmp eax, 104
    jl .blank
.ordinary:
    add eax,[aw_panx+ebp*4]
    call aw_list_subpan
    add ebx, edx
    jmp .store
.blank:
    mov eax, -10000
    mov ebx, -10000
.store:
    mov [m_x], eax
    mov [m_y], ebx
    ret

; Pointer IRQ continues updating physical coordinates while an app is running.
aw_mouse_irq:
    pushad
    add [aw_mouse_x], ecx
    sub [aw_mouse_y], edx
    mov eax, [aw_mouse_x]
    xor ebp, ebp
    cmp eax, ebp
    cmovl eax, ebp
    mov ebp,[VID_SW]
    dec ebp
    cmp eax, ebp
    cmovg eax, ebp
    mov [aw_mouse_x], eax
    mov eax, [aw_mouse_y]
    xor ebp, ebp
    cmp eax, ebp
    cmovl eax, ebp
    mov ebp,[VID_SH]
    dec ebp
    cmp eax, ebp
    cmovg eax, ebp
    mov [aw_mouse_y], eax
    call aw_map_mouse
    popad
    ret

aw_leave:
    cmp dword [aw_depth], 0
    je .done
    dec dword [aw_depth]
    jnz .done
    cmp byte [aw_ctx], 0
    je .done
    call aw_commit
.done:ret

; Called before any kernel redraw/modal takes ownership of the physical screen.
aw_suspend:
    cmp byte [aw_ctx], 0
    je .done
    call aw_commit
    mov dword [aw_depth], 0
.done:ret

aw_commit:
    call aw_list_sync
    mov ecx,[aw_id]
    xor eax,eax
    xor ebx,ebx
    call hp_win
    mov eax,[aw_id]
    call aw_surface
    mov edi, esi
    mov esi, RENDER_CANVAS
    mov ecx, AW_BYTES/4
    rep movsd
    mov eax, [aw_id]
    bts dword [aw_valid], eax
    call aw_measure
    mov ebp, [aw_id]
    mov esi, [aw_pany+ebp*4]
    mov eax, ebp
    call aw_geometry
    call aw_fit
    cmp esi, [aw_pany+ebp*4]
    je .fit_ready
    cmp ebp, 1
    je .refit
    cmp ebp, 2
    je .refit
    cmp ebp, 5
    jne .fit_ready
    mov eax, [aw_pany+ebp*4]
    call it_setscroll
.refit:
    call aw_list_bind
    mov dword [aw_depth], 1
    call [aw_raw_draws+ebp*4]
    mov dword [aw_depth], 0
    mov eax, ebp
    call aw_surface
    mov edi, esi
    mov esi, RENDER_CANVAS
    mov ecx, AW_BYTES/4
    rep movsd
    call aw_measure
.fit_ready:
    call aw_unmap_mouse
    mov esi, AW_BACK
    mov edi, RENDER_CANVAS
    mov ecx, AW_BYTES/4
    rep movsd
    mov eax, [aw_id]
    call aw_compose
    mov eax, [aw_id]
    movzx edx, byte [aw_min+eax]
    call program_title_draw
    call mn_arrow
    call fz_draw
    cmp byte [d2_dlg], 0
    je .no_dialog
    call dlg_draw
.no_dialog:
    cmp byte [d2_err], 0
    je .no_error
    call core_err_draw
.no_error:
    cmp byte [sv_who], 0
    je .no_question
    call sv_draw
.no_question:
    cmp byte [pw_open], 0
    je .no_power
    call power_dialog_backdrop
    call power_dialog_draw
.no_power:
    call modal_language_draw
    call aw_mark
    call frame_end
    ret

aw_mark:
    mov dword [r_x], 0
    mov dword [r_y], 0
    mov eax,[VID_DRAW_W]
    mov [r_w],eax
    mov eax,[VID_DRAW_H]
    mov [r_h],eax
    call render_mark
    ret

; EAX=app ID. Blit a window at one physical pixel per source pixel.
aw_compose:
    pushad
    mov ebp, eax
    call aw_geometry
    jnc .done
    bt dword [aw_valid], ebp
    jnc .done
    mov [aw_geom], edi
    call aw_fit
    mov eax, [edi]
    mov [r_x], eax
    mov eax, [edi+4]
    mov [r_y], eax
    mov eax, [edi+8]
    mov [r_w], eax
    mov eax, [edi+12]
    mov [r_h], eax
    mov dword [r_c], 0
    add dword [r_x], 8
    add dword [r_y], 8
    call fill_rect
    sub dword [r_x], 8
    sub dword [r_y], 8
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    sub dword [r_w], 4
    sub dword [r_h], 4
    mov dword [r_c], C_WHITE
    call fill_rect
    mov eax, ebp
    call aw_surface
    mov [aw_source], esi
    ; Header and menu stay fixed; the larger document view can be scrolled.
    mov eax, esi
    mov ebx, VID_ROW
    mov edi, [aw_geom]
    mov esi, [edi]
    add esi, 2
    mov ecx, [edi+8]
    sub ecx, 4
    mov edi, [edi+4]
    add edi, 2
    mov edx, 80
    call frame_copy
    mov ecx, [aw_vw+ebp*4]
    mov edx, [aw_vh+ebp*4]
    mov edi, [aw_geom]
    mov esi, [edi]
    add esi, 2
    mov edi, [edi+4]
    add edi, 82
    call aw_list_subpan
    mov eax, edx
    add eax, 80
    imul eax, VID_ROW
    add eax, [aw_source]
    mov ebx,[aw_panx+ebp*4]
    lea eax,[eax+ebx*4]
    mov edx, [aw_vh+ebp*4]
    cmp ebp, 3
    je .paint_body
    cmp ebp, 5
    jne .body_copy
    mov eax, [aw_source]
    add eax, 80*VID_ROW+165*4
    mov ebx,[aw_panx+ebp*4]
    lea eax,[eax+ebx*4]
    add esi, 100
    sub ecx, 100
    cmp ecx, 619
    jbe .body_copy
    mov ecx, 619
    jmp .body_copy
.paint_body:
    add eax, 6*VID_ROW+104*4
    add esi, 104
    add edi, 6
    sub ecx, 104
    sub edx, 6
.body_copy:
    mov ebx, VID_ROW
    call frame_copy
    call aw_controls_draw
    call aw_popup_draw
    call aw_bars
    call aw_compact_menus
    call aw_caption
.done:popad
    ret

 ; Text and file lists need no outer bars around unused white space.
; Drawing editors and games retain their complete drawable canvas/page.
aw_measure:
    pushad
    mov ebp, [aw_id]
    cmp ebp, 3
    je .paint
    cmp ebp, 5
    je .itge
    cmp ebp, 2
    ja .done
    cmp byte [hp_on], 0
    jne .done
    cmp ebp, 2
    jne .files
    cmp byte [t_menu], 0
    jne .done
    jmp .scan
.files:
    call aw_popup_active
    jnz .done
.scan:
    mov eax, ebp
    call aw_surface
    add esi, 80*VID_ROW
    mov ebx, 200
    mov edi, 64
    xor edx, edx
.row:
    mov ecx, 764
.pixel:
    dec ecx
    cmp dword [esi+ecx*4], VID_INDEX_FLAG|15
    jne .found
    test ecx, ecx
    jnz .pixel
    jmp .next
.found:
    lea eax, [ecx+12]
    cmp ebx, eax
    cmovb ebx, eax
    lea edi, [edx+9]
.next:
    add esi, VID_ROW
    inc edx
    cmp edx, 520
    jb .row
    cmp ebp, 2
    jne .file_rows
    cmp byte [txl_mode], 0
    je .legacy_text
    call tx_total
    imul eax,[VID_GLYPH_H]
    lea edi, [eax+6]
    mov edx, [native_doc_h]
    sub edx, 6
    and edx, 31
    add edi, edx
    jmp .bounded
.legacy_text:
    call aw_text_extent
    jmp .bounded
.file_rows:
    cmp byte [fl_view], 0
    je .bounded
    cmp byte [fx_mode], 0
    jne .bounded
    movzx edi, byte [fl_cnt]
    shl edi, 5
    add edi, 50
.bounded:
    mov eax,[VID_SW]
    cmp ebx, eax
    cmova ebx, eax
    mov [aw_cw+ebp*4], ebx
    mov [aw_ch+ebp*4], edi
    jmp .done
.paint:
    mov eax, [pa_w]
    add eax, 112
    mov [aw_cw+ebp*4], eax
    mov eax, [pa_h]
    add eax, 14
    mov [aw_ch+ebp*4], eax
    jmp .done
.itge:
    mov eax, 100
    cmp byte [it_have], 0
    je .width
    mov eax, 620
.width:
    mov [aw_cw+ebp*4], eax
    mov eax, [it_native_height]
    mov [aw_ch+ebp*4], eax
    mov eax, [it_scroll]
    mov [aw_pany+ebp*4], eax
.done:popad
    ret

; EBP=app ID, EDI=window geometry. The footer holds the native resize square.
aw_fit:
    pushad
    mov ecx, [edi+8]
    sub ecx, 4
    mov edx, [edi+12]
    sub edx, 100
    xor ebx, ebx
    cmp [aw_ch+ebp*4], edx
    jbe .horizontal
    or bl, 1
    sub ecx, 16
.horizontal:
    cmp [aw_cw+ebp*4], ecx
    jbe .store
    or bl, 2
.store:
    mov [aw_bar+ebp], bl
    mov [aw_vw+ebp*4], ecx
    mov [aw_vh+ebp*4], edx
    mov eax, [aw_cw+ebp*4]
    sub eax, ecx
    xor ebx, ebx
    cmp eax, ebx
    cmovl eax, ebx
    cmp [aw_panx+ebp*4], eax
    jbe .vertical
    mov [aw_panx+ebp*4], eax
.vertical:
    mov eax, [aw_ch+ebp*4]
    sub eax, edx
    cmp eax, ebx
    cmovl eax, ebx
    cmp [aw_pany+ebp*4], eax
    jbe .done
    mov [aw_pany+ebp*4], eax
.done:popad
    ret

aw_bars:
    pushad
    call aw_scroll_insets
    mov edi, [aw_geom]
    test byte [aw_bar+ebp], 1
    jz .horizontal
    mov eax, [edi]
    add eax, [edi+8]
    sub eax, 18
    mov ebx, [edi+4]
    add ebx, 82
    add ebx, [aw_inset_y]
    mov ecx, [aw_vh+ebp*4]
    sub ecx, [aw_inset_y]
    xor edx, edx
    mov esi, ecx
    mov edi, [aw_ch+ebp*4]
    sub edi, [aw_inset_y]
    push ebp
    mov ebp, [aw_pany+ebp*4]
    mov dword [sb_w], 16
    call sbar
    pop ebp
.horizontal:
    mov edi, [aw_geom]
    test byte [aw_bar+ebp], 2
    jz .grip
    mov eax, [edi]
    add eax, 2
    add eax, [aw_inset_x]
    mov ebx, [edi+4]
    add ebx, [edi+12]
    sub ebx, 18
    mov ecx, [aw_vw+ebp*4]
    sub ecx, [aw_inset_x]
    mov edx, 1
    mov esi, ecx
    mov edi, [aw_cw+ebp*4]
    sub edi, [aw_inset_x]
    push ebp
    mov ebp, [aw_panx+ebp*4]
    call sbar
    pop ebp
.grip:
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, [edi+8]
    sub eax, 18
    mov [r_x], eax
    mov eax, [edi+4]
    add eax, [edi+12]
    sub eax, 18
    mov [r_y], eax
    mov dword [r_w], 16
    mov dword [r_h], 16
    mov dword [r_c], C_BLACK
    call fill_rect
    popad
    ret

; Cached inactive windowed sessions under the active app, in existing stack order.
aw_underlays:
    pushad
    xor ebx, ebx
.next:
    cmp bl, [z_n]
    jae .done
    movzx eax, byte [z_stk+ebx]
    call aw_ensure_cache
    call aw_compose
    inc ebx
    jmp .next
.done:popad
    ret

aw_toggle:
    pushad
    cmp word [BOOT_EXT_KB], 36*1024
    jb .done
    call hp_id
    movzx eax, al
    test eax, eax
    jz .done
    btc dword [aw_mode], eax
    jc .full
    mov dword [z_fz_hidden_mask], 0
    add al, 9
    mov dl, al
    call fz_top
    jmp .done
.full:
    mov dword [z_fz_hidden_mask], 0x3FE
.done:
    call st_save
    popad
    ret

aw_geom dd 0
aw_source dd 0
aw_vlen dd 0
aw_hlen dd 0
aw_titles dd 0,s_ffile,s_ftext,s_fpaint,s_gboil,s_fitge
aw_caption:
    mov edi, [aw_geom]
    mov esi, [aw_titles+ebp*4]
    call strlen
    imul ecx,[VID_GLYPH_W]
    mov eax, [edi+8]
    sub eax, ecx
    shr eax, 1
    sub eax, 8
    and eax, -16
    mov edx, eax
    add eax, [edi]
    mov [r_x], eax
    mov eax, [edi+8]
    sub eax, edx
    sub eax, 2
    mov [r_w], eax
    mov eax, [edi+4]
    add eax, 2
    mov [r_y], eax
    mov dword [r_h], 36
    mov dword [r_c], 15
    call fill_rect
    mov esi, [aw_titles+ebp*4]
    call strlen
    imul ecx,[VID_GLYPH_W]
    mov eax, [edi+8]
    sub eax, ecx
    shr eax, 1
    add eax, [edi]
    mov [t_x], eax
    mov eax, [edi+4]
    add eax, 4
    mov [t_y], eax
    mov dword [r_c], 0
    call draw_big
    ret
aw_min db 0,7,6,8,10,9

aw_title_xy:
    push ecx
    push edi
    mov eax,[VID_SW]
    sub eax,92
    mov ebx, 8
    cmp byte [aw_ctx], 0
    jne .done
    movzx eax, byte [mn_app+edx-6]
    call aw_geometry
    jnc .full
    mov eax, [edi]
    add eax, [edi+8]
    sub eax, 88
    mov ebx, [edi+4]
    add ebx, 8
    jmp .done
.full:mov eax,[VID_SW]
    sub eax,92
    mov ebx, 8
.done:pop edi
    pop ecx
    ret

aw_ui_rect:
    pushad
    cmp byte [aw_ctx], 0
    je .done
    mov eax, [aw_id]
    call aw_geometry
    mov ebp, [aw_id]
    call aw_control_rect
    jc .menu
    call aw_popup_active
    jnz .menu
    mov eax, [r_y]
    cmp eax, 42
    jne .body_test
    cmp dword [r_x], 4
    je .shrink
    cmp dword [r_x], 92
    jne .body_test
.shrink:
    sub dword [r_w], 4
.body_test:
    mov eax, [r_y]
    cmp eax, 80
    jl .menu
    mov ecx, [aw_id]
    mov eax, [aw_panx+ecx*4]
    sub [r_x], eax
    cmp ecx, 5
    jne .list_y
    sub dword [r_x], 65
.list_y:
    call aw_list_subpan
    cmp ecx, 5
    jne .offset_y
    xor edx, edx
.offset_y:
    sub [r_y], edx
.menu:
    mov eax, [edi]
    add eax, 2
    add [r_x], eax
    mov eax, [edi+4]
    add eax, 2
    add [r_y], eax
.done:popad
    ret

aw_on_close:
    pushad
    movzx eax, al
    movzx ecx, byte [aw_min+eax]
    bt dword [mn_mask], ecx
    jc .done
    btr dword [aw_valid], eax
.done:popad
    ret

; Window chrome has its own capture, before ambiguous app hit codes are used.
aw_mouse_event:
    pushad
    cmp byte [mn_pr], 0
    jne .pass
    cmp byte [aw_client_down], 0
    je .new_gesture
    test byte [m_btn], 1
    jnz .pass
    mov byte [aw_client_down], 0
    jmp .pass
.new_gesture:
    cmp byte [drag], 0
    jne .pass
    cmp byte [sb_drag], 0
    jne .pass
    cmp byte [d2_dlg], 0
    jne .pass
    cmp byte [d2_err], 0
    jne .pass
    cmp byte [sv_who], 0
    jne .pass
    cmp byte [pw_open], 0
    jne .pass
    cmp byte [d2_files], 0
    je .no_file_modal
    cmp byte [fx_modal], 0
    jne .pass
.no_file_modal:
    cmp byte [aw_drag], 0
    jne .own_capture
    cmp byte [aw_scroll], 0
    jne .own_capture
    movzx ebp, byte [aw_hover]
    test ebp, ebp
    jz .pass
    call hp_id
    movzx eax, al
    cmp eax, ebp
    jne .other_app
    test byte [m_btn], 1
    jz .own_capture
    cmp byte [btn_old], 0
    jne .own_capture
    lea edx, [ebp+9]
    cmp dl, [fz_ord+FZ_COUNT-1]
    je .own_capture
    call fz_top
    call redraw
    call hit
    mov [t_id], al
    jmp .own_capture
.other_app:
    mov byte [cu_kind], 0
    test byte [m_btn], 1
    jz .consume
    cmp byte [btn_old], 0
    jne .consume
    mov eax, ebp
    call aw_focus
    call redraw
    call hit
    mov [t_id], al
    call mn_find
    jmp .own_capture
.own_capture:
    call aw_is_window
    jnc .pass
    mov ebp, eax
    mov [aw_geom], edi
    cmp byte [aw_drag], 0
    jne .dragging
    cmp byte [aw_scroll], 0
    jne .scrolling
    cmp byte [fz_hown], 0
    jne .pass
    mov esi, [m_x]
    sub esi, [edi]
    js .outside
    mov ebx, [m_y]
    sub ebx, [edi+4]
    js .outside
    cmp esi, [edi+8]
    jae .outside
    cmp ebx, [edi+12]
    jae .outside
    cmp ebx, 38
    jae .body
    mov eax, [edi+8]
    sub eax, 92
    cmp esi, eax
    jae .pass
    mov byte [cu_kind], 0
    test byte [m_btn], 1
    jz .consume
    mov [aw_grabx], esi
    mov [aw_graby], ebx
    mov eax, [edi]
    mov [aw_newx], eax
    mov eax, [edi+4]
    mov [aw_newy], eax
    mov eax, [edi+8]
    mov [aw_neww], eax
    mov eax, [edi+12]
    mov [aw_newh], eax
    mov byte [aw_drag], 1
    call aw_outline
    jmp .consume
.body:
    mov eax, [edi+8]
    sub eax, 18
    cmp esi, eax
    jb .not_grip
    mov eax, [edi+12]
    sub eax, 18
    cmp ebx, eax
    jb .not_grip
    mov byte [cu_kind], 3
    test byte [m_btn], 1
    jz .consume
    mov eax, [edi]
    mov [aw_newx], eax
    mov eax, [edi+4]
    mov [aw_newy], eax
    mov eax, [edi+8]
    mov [aw_neww], eax
    sub eax, esi
    mov [aw_grabx], eax
    mov eax, [edi+12]
    mov [aw_newh], eax
    sub eax, ebx
    mov [aw_graby], eax
    mov byte [aw_drag], 2
    call aw_outline
    jmp .consume
.not_grip:
    test byte [aw_bar+ebp], 1
    jz .not_vertical
    mov eax, [edi+8]
    sub eax, 18
    cmp esi, eax
    jae .vertical
.not_vertical:
    test byte [aw_bar+ebp], 2
    jz .client
    mov eax, [edi+12]
    sub eax, 18
    cmp ebx, eax
    jae .horizontal
.client:
    mov eax, [edi+12]
    sub eax, 18
    cmp ebx, eax
    jae .consume
    test byte [m_btn], 1
    jz .pass
    mov byte [aw_client_down], 1
    jmp .pass
.vertical:
    cmp ebx, 82
    jl .consume
    mov al, 1
    jmp .bar_start
.horizontal:
    call aw_scroll_insets
    mov eax, [aw_inset_x]
    add eax, 2
    cmp esi, eax
    jb .consume
    mov al, 2
.bar_start:
    mov byte [cu_kind], 1
    test byte [m_btn], 1
    jz .consume
    mov [aw_scroll], al
    call aw_scroll_params
    ; Grab the thumb at the clicked offset; clicking the track centers it.
    push ebx
    call sblen
    mov ebx, edi
    sub ebx, esi
    mov edx, ecx
    sub edx, 4
    sub edx, eax
    push eax
    mov eax, [aw_scroll_pan]
    imul eax, edx
    xor edx, edx
    div ebx
    mov ecx, eax
    pop eax
    pop ebx
    sub ebx, ecx
    sub ebx, 2
    cmp ebx, eax
    jb .grab
    mov ebx, eax
    shr ebx, 1
.grab:
    mov [aw_offset], ebx
.scrolling:
    mov byte [cu_kind], 1
    call aw_scroll_params
    call sblen
    sub ecx, 4
    sub ecx, eax
    sub ebx, [aw_offset]
    sub ebx, 2
    xor edx, edx
    cmp ebx, edx
    cmovl ebx, edx
    cmp ebx, ecx
    cmovg ebx, ecx
    sub edi, esi
    mov eax, ebx
    imul eax, edi
    xor edx, edx
    test ecx, ecx
    jz .set_pan
    div ecx
.set_pan:
    cmp eax, [aw_scroll_pan]
    jne .changed_pan
    test byte [m_btn], 1
    jnz .consume
    mov byte [aw_scroll], 0
    jmp .consume
.changed_pan:
    cmp byte [aw_scroll], 1
    jne .store_x
    cmp ebp, 5
    jne .store_y
    push dword [native_doc_h]
    mov ecx, [aw_vh+ebp*4]
    mov [native_doc_h], ecx
    call it_setscroll
    pop dword [native_doc_h]
    jmp .scroll_draw
.store_y:
    mov [aw_pany+ebp*4], eax
    jmp .scroll_draw
.store_x:mov [aw_panx+ebp*4], eax
.scroll_draw:
    test byte [m_btn], 1
    jnz .scroll_held
    mov byte [aw_scroll], 0
.scroll_held:
    call aw_scroll_redraw
    jmp .consume
.dragging:
    cmp byte [aw_drag], 2
    je .resizing
    mov byte [cu_kind], 9
    call aw_outline
    mov eax, [m_x]
    sub eax, [aw_grabx]
    xor ecx, ecx
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx,[VID_SW]
    sub ecx, [edi+8]
    cmp eax, ecx
    cmovg eax, ecx
    and eax, -2
    mov [aw_newx], eax
    mov eax, [m_y]
    sub eax, [aw_graby]
    xor ecx, ecx
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx,[VID_SH]
    sub ecx, [edi+12]
    cmp eax, ecx
    cmovg eax, ecx
    and eax, -2
    mov [aw_newy], eax
    test byte [m_btn], 1
    jz .drag_done
    call aw_outline
    jmp .consume
.drag_done:
    mov byte [aw_drag], 0
    mov eax, [aw_newx]
    mov [edi], eax
    mov eax, [aw_newy]
    mov [edi+4], eax
    call redraw
    jmp .consume
.resizing:
    mov byte [cu_kind], 3
    call aw_outline
    mov eax, [m_x]
    sub eax, [edi]
    add eax, [aw_grabx]
    mov ecx, 480
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx,[VID_SW]
    sub ecx, [edi]
    cmp eax, ecx
    cmovg eax, ecx
    and eax, -2
    mov [aw_neww], eax
    mov eax, [m_y]
    sub eax, [edi+4]
    add eax, [aw_graby]
    mov ecx, 320
    cmp ebp, 5
    jne .paint_minimum
    mov ecx, 400
.paint_minimum:
    cmp ebp, 3
    jne .minimum_ready
    mov ecx, 460
.minimum_ready:
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx,[VID_SH]
    sub ecx, [edi+4]
    cmp eax, ecx
    cmovg eax, ecx
    and eax, -2
    mov [aw_newh], eax
    test byte [m_btn], 1
    jz .resize_done
    call aw_outline
    jmp .consume
.resize_done:
    mov byte [aw_drag], 0
    mov eax, [aw_neww]
    mov [edi+8], eax
    mov eax, [aw_newh]
    mov [edi+12], eax
    call st_save
    call redraw
    jmp .consume
.outside:
    test byte [m_btn], 1
    jz .pass
    ; Focus an exposed cached session, preserving the existing app stack.
    movzx ebx, byte [z_n]
.find:
    dec ebx
    js .consume
    movzx eax, byte [z_stk+ebx]
    call aw_geometry
    jnc .find
    mov ecx, [m_x]
    sub ecx, [edi]
    cmp ecx, [edi+8]
    jae .find
    mov ecx, [m_y]
    sub ecx, [edi+4]
    cmp ecx, [edi+12]
    jae .find
    push eax
    call z_hide_others
    pop eax
    mov esi, [z_flags+eax*4]
    mov byte [esi], 1
    mov dword [z_fz_hidden_mask], 0
    call redraw
.consume:
    mov al, [m_btn]
    and al, 1
    mov [btn_old], al
    popad
    stc
    ret
.pass:popad
    clc
    ret

aw_scroll_pan dd 0
; Relative physical pointer, visible/total lengths and current content offset.
aw_scroll_params:
    call aw_scroll_insets
    mov edi, [aw_geom]
    cmp byte [aw_scroll], 1
    jne .horizontal
    mov ebx, [m_y]
    sub ebx, [edi+4]
    sub ebx, 82
    sub ebx, [aw_inset_y]
    mov ecx, [aw_vh+ebp*4]
    sub ecx, [aw_inset_y]
    mov esi, ecx
    mov edi, [aw_ch+ebp*4]
    sub edi, [aw_inset_y]
    mov eax, [aw_pany+ebp*4]
    jmp .done
.horizontal:
    mov ebx, [m_x]
    sub ebx, [edi]
    sub ebx, 2
    sub ebx, [aw_inset_x]
    mov ecx, [aw_vw+ebp*4]
    sub ecx, [aw_inset_x]
    mov esi, ecx
    mov edi, [aw_cw+ebp*4]
    sub edi, [aw_inset_x]
    mov eax, [aw_panx+ebp*4]
.done:mov [aw_scroll_pan], eax
    ret

aw_outline:
    pushad
    call frame_begin
    push dword [r_fn]
    mov dword [r_fn], 0x18
    mov dword [r_c], 15
    mov eax, [aw_newx]
    mov [r_x], eax
    mov eax, [aw_newy]
    mov [r_y], eax
    mov eax, [aw_neww]
    mov [r_w], eax
    mov dword [r_h], 2
    call fill_rect
    mov eax, [aw_newh]
    sub eax, 2
    add [r_y], eax
    call fill_rect
    mov eax, [aw_newy]
    add eax, 2
    mov [r_y], eax
    mov eax, [aw_newh]
    sub eax, 4
    mov [r_h], eax
    mov dword [r_w], 2
    call fill_rect
    mov eax, [aw_neww]
    sub eax, 2
    add [r_x], eax
    call fill_rect
    pop dword [r_fn]
    call frame_end
    popad
    ret

; File/Help lose only four pixels of padding, never glyph size.
aw_compact_menus:
    pushad
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, 4
    mov [r_x], eax
    mov eax, [edi+4]
    add eax, 44
    mov [r_y], eax
    mov dword [r_w], 208
    mov dword [r_h], 34
    mov dword [r_c], 15
    call fill_rect
    call aw_header_draw
    push dword [cw_x]
    push dword [cw_y]
    mov esi,[aw_geom]
    mov eax,[esi]
    add eax,2
    mov [cw_x],eax
    mov eax,[esi+4]
    add eax,2
    mov [cw_y],eax
    mov eax,84
    mov ebx,42
    call hp_bw
    sub ecx,8
    mov edx,34
    mov esi,s_hp_help
    xor edi,edi
    mov eax,ebp
    cmp al,[hp_on]
    sete al
    movzx edi,al
    mov eax,84
    call wbtn
    pop dword [cw_y]
    pop dword [cw_x]
    popad
    ret

aw_cancel_drag:
    pushad
    call aw_is_window
    jnc .done
    call aw_outline
    mov byte [aw_drag], 0
    mov byte [aw_down], 0
    call redraw
.done:popad
    ret

; View caches are disposable: reconstruct hidden windows after hibernation.
aw_ensure_cache:
    pushad
    mov ebp, eax
    call aw_geometry
    jnc .done
    bt dword [aw_valid], ebp
    jc .done
    mov ecx, 1
.save:
    mov esi, [z_flags+ecx*4]
    mov al, [esi]
    mov [aw_flag_save+ecx], al
    mov byte [esi], 0
    inc ecx
    cmp ecx, 6
    jb .save
    mov esi, [z_flags+ebp*4]
    mov byte [esi], 1
    call [aw_draws+ebp*4]
    mov ecx, 1
.restore:
    mov esi, [z_flags+ecx*4]
    mov al, [aw_flag_save+ecx]
    mov [esi], al
    inc ecx
    cmp ecx, 6
    jb .restore
.done:popad
    ret
aw_flag_save times 6 db 0
aw_draws dd 0, files_draw, text_draw, paint_draw, boil_draw, itge_draw
aw_raw_draws dd 0, raw_files_draw, raw_text_draw, raw_paint_draw, raw_boil_draw, raw_itge_draw

; Hover is pure coordinate conversion: never repaint or copy a view for a hit.
aw_hit_only db 0
aw_hit_reject db 0
aw_hit_begin:
    mov byte [aw_hit_only], 0
    mov byte [aw_hit_reject], 0
    cmp byte [aw_ctx], 0
    jne .filter
    call aw_geometry
    jnc .done
    mov [aw_id], eax
    mov al, 2
    call aw_bind_mouse
    mov byte [aw_hit_only], 1
.filter:
    cmp dword [m_x], 0
    jl .reject
    mov eax, [m_y]
    cmp eax, 42
    jl .done
    cmp eax, 76
    jae .done
    mov eax, [m_x]
    cmp eax, 80
    jl .done
    cmp eax, 84
    jl .reject
    call hp_bw
    add ecx, 92
    cmp eax, ecx
    jae .done
    sub ecx, 4
    cmp eax, ecx
    jl .done
.reject:
    mov byte [aw_hit_reject], 1
.done:ret
aw_hit_end:
    cmp byte [aw_hit_only], 0
    je .done
    call aw_unmap_mouse
    mov byte [aw_hit_only], 0
.done:ret

%macro AW_HIT 3
%1:
    pushfd
    pushad
%if %2 = 0
    call hp_id
    movzx eax, al
%else
    mov eax, %2
%endif
    call aw_hit_begin
    popad
    popfd
    call %3
    pushfd
    pushad
    call aw_hit_end
    popad
    cmp byte [aw_hit_reject], 0
    jne %%reject
    popfd
    ret
%%reject:
    add esp, 4
    xor eax, eax
    ret
%endmacro

; Captured native app scrollbars keep logical coordinates during kernel drags.
aw_scroll_enter:
    xor eax, eax
    cmp byte [sb_ctx], 2
    je .text
    cmp byte [sb_ctx], 3
    je .files
    cmp byte [sb_ctx], 6
    jne .enter
.files:mov eax, 1
    jmp .enter
.text:mov eax, 2
.enter:jmp aw_enter

%macro AW_SCROLL 2
%1:
    cmp byte [aw_ctx], 0
    jne %2
    pushfd
    pushad
    call aw_scroll_enter
    popad
    popfd
    call %2
    pushfd
    pushad
    call aw_leave
    popad
    popfd
    ret
%endmacro
AW_SCROLL sb_set, raw_sb_set
AW_SCROLL sb_grab, raw_sb_grab

%macro AW_WRAP 3
%1:
    pushfd
    pushad
%if %2 = 0
    call hp_id
    movzx eax, al
%else
    mov eax, %2
%endif
    call aw_enter
    popad
    popfd
    call %3
    pushfd
    pushad
    call aw_leave
    popad
    popfd
    ret
%endmacro

AW_WRAP text_draw, 2, raw_text_draw
AW_HIT text_hit, 2, raw_text_hit
AW_WRAP text_key, 2, raw_text_key
AW_WRAP tx_sel_move, 2, raw_tx_sel_move
AW_WRAP tx_click, 2, raw_tx_click
AW_WRAP paint_draw, 3, raw_paint_draw
AW_HIT paint_hit, 3, raw_paint_hit
AW_WRAP paint_key, 3, raw_paint_key
AW_WRAP paint_move, 3, raw_paint_move
AW_WRAP paint_press, 3, raw_paint_press
AW_WRAP paint_release, 3, raw_paint_release
AW_HIT pa_ckind, 3, raw_pa_ckind
AW_WRAP itge_draw, 5, raw_itge_draw
AW_HIT itge_hit, 5, raw_itge_hit
AW_WRAP itge_key, 5, raw_itge_key
AW_WRAP itge_press, 5, raw_itge_press
AW_WRAP itge_release, 5, raw_itge_release
AW_WRAP itge_move, 5, raw_itge_move
AW_WRAP itge_rclick, 5, raw_itge_rclick
AW_WRAP itge_wheel, 5, raw_itge_wheel
AW_WRAP files_draw, 1, raw_files_draw
AW_HIT files_hit, 1, raw_files_hit
AW_WRAP files_press, 1, raw_files_press
AW_WRAP files_key, 1, raw_files_key
AW_WRAP files_rclick, 1, raw_files_rclick
files_tools_motion:
    cmp byte [fx_drag], 0
    jne aw_files_motion
    clc
    ret
AW_WRAP aw_files_motion, 1, raw_files_tools_motion
AW_WRAP boil_draw, 4, raw_boil_draw
AW_HIT boil_hit, 4, raw_boil_hit
AW_WRAP boil_press, 4, raw_boil_press
AW_WRAP boil_key, 4, raw_boil_key
AW_WRAP hp_draw, 0, raw_hp_draw
AW_HIT hp_hit, 0, raw_hp_hit

; EAX=app ID. Only live, unminimized windowed sessions join the native stack.
aw_layer_visible:
    pushad
    mov ebp, eax
    call hp_id
    movzx eax, al
    test eax, eax
    jz .no
    bt dword [aw_mode], eax
    jnc .no
    bt dword [aw_mode], ebp
    jnc .no
    movzx ecx, byte [aw_min+ebp]
    bt dword [mn_mask], ecx
    jc .no
    mov esi, [z_flags+ebp*4]
    cmp byte [esi], 0
    jne .yes
    mov eax, ebp
    call z_has
    jnc .no
.yes:popad
    stc
    ret
.no:popad
    clc
    ret

aw_focus:
    pushad
    mov ebp, eax
    call z_hide_others
    mov esi, [z_flags+ebp*4]
    mov byte [esi], 1
    mov dword [z_fz_hidden_mask], 0
    lea edx, [ebp+9]
    call fz_top
    popad
    ret

; SETG 64..151: independent normal-frame geometry and mode preferences.
aw_save:
    pushad
    mov dword [edi+64], 'AWN1'
    mov eax, [aw_mode]
    and eax, 0x3E
    mov [edi+68], eax
    add edi, 72
    mov esi, aw_rect+16
    mov ecx, 20
    rep movsd
    popad
    ret

aw_load:
    pushad
    cmp dword [esi+64], 'AWN1'
    jne .done
    mov eax, [esi+68]
    test eax, ~0x3E
    jnz .done
    lea edi, [esi+72]
    mov ecx, 5
.validate:
    mov eax, [edi+8]
    cmp eax, 480
    jb .done
    cmp eax,[VID_SW]
    ja .done
    add eax, [edi]
    jc .done
    cmp eax,[VID_SW]
    ja .done
    mov eax, [edi+12]
    cmp eax, 320
    jb .done
    cmp eax,[VID_SH]
    ja .done
    add eax, [edi+4]
    jc .done
    cmp eax,[VID_SH]
    ja .done
    add edi, 16
    loop .validate
    mov eax, [esi+68]
    cmp word [BOOT_EXT_KB], 36*1024
    jae .memory_ready
    xor eax, eax                       ; same RAM requirement as aw_toggle
.memory_ready:
    mov [aw_mode], eax
    add esi, 72
    mov edi, aw_rect+16
    mov ecx, 20
    rep movsd
    mov edi, aw_rect+3*16
    mov eax, 460
    call aw_bound_height
    mov edi, aw_rect+5*16
    mov eax, 400
    call aw_bound_height
.done:popad
    ret

aw_bound_height:
    cmp [edi+12], eax
    jae .done
    mov [edi+12], eax
    add eax, [edi+4]
    sub eax,[VID_SH]
    jbe .done
    sub [edi+4], eax
.done:ret

aw_inset_x dd 0
aw_inset_y dd 0
aw_scroll_insets:
    mov dword [aw_inset_x], 0
    mov dword [aw_inset_y], 0
    cmp ebp, 3
    jne .itge
    mov dword [aw_inset_x], 104
    mov dword [aw_inset_y], 6
    ret
.itge:
    cmp ebp, 5
    jne .done
    mov dword [aw_inset_x], 100
.done:ret

; A cached screen holds several rows; pixel panning only uses the row remainder.
aw_list_subpan:
    mov edx, [aw_pany+ebp*4]
    cmp ebp, 2
    je .text
    cmp ebp, 1
    jne .done
    cmp byte [fl_view], 0
    je .done
    cmp byte [fx_mode], 0
    jne .done
    cmp edx, 50
    jb .done
    sub edx, 50
    and edx, 31
    add edx, 50
    ret
.text:
    push eax
    push ecx
    mov eax,edx
    xor edx,edx
    div dword [VID_GLYPH_H]
    pop ecx
    pop eax
.done:ret

aw_list_bind:
    pushad
    mov ebp, [aw_id]
    mov eax, [aw_pany+ebp*4]
    cmp ebp, 2
    jne .files
    xor edx,edx
    div dword [VID_GLYPH_H]
    cmp byte [txl_mode], 0
    jne .long
    mov [t2_top], al
    jmp .done
.long:mov [txl_top], eax
    jmp .done
.files:
    cmp ebp, 1
    jne .done
    cmp byte [fl_view], 0
    je .done
    cmp byte [fx_mode], 0
    jne .done
    sub eax, 50
    jnc .rows
    xor eax, eax
.rows:shr eax, 5
    mov [fl_scr], al
.done:popad
    ret

aw_list_sync:
    pushad
    mov ebp, [aw_id]
    cmp ebp, 2
    jne .files
    movzx eax, byte [t2_top]
    cmp byte [txl_mode], 0
    je .top
    mov eax, [txl_top]
.top:
    push eax
    mov eax,[aw_pany+ebp*4]
    xor edx,edx
    div dword [VID_GLYPH_H]
    mov ecx,edx
    pop eax
    imul eax,[VID_GLYPH_H]
    add eax, ecx
    mov [aw_pany+ebp*4], eax
    jmp .done
.files:
    cmp ebp, 1
    jne .done
    cmp byte [fl_view], 0
    je .done
    cmp byte [fx_mode], 0
    jne .done
    mov eax, [aw_pany+ebp*4]
    sub eax, 50
    jnc .expected
    xor eax, eax
.expected:
    mov ecx, eax
    shr eax, 5
    movzx edx, byte [fl_scr]
    cmp eax, edx
    je .done
    xor eax, eax
    test edx, edx
    jz .store
    and ecx, 31
    shl edx, 5
    lea eax, [edx+ecx+50]
.store:
    mov [aw_pany+ebp*4], eax
.done:popad
    ret

aw_text_extent:
    mov ebx, 200
    mov edi, 1
    xor ecx, ecx
    xor edx, edx
.next:
    cmp byte [0x180000+ecx], 0
    je .empty
    mov eax, edx
    inc eax
    shl eax, 4
    add eax, 8
    cmp ebx, eax
    cmovb ebx, eax
    mov eax, ecx
    push edx
    xor edx, edx
    push ecx
    mov ecx, 49
    div ecx
    pop ecx
    pop edx
    lea edi, [eax+1]
.empty:
    inc ecx
    inc edx
    cmp edx, 49
    jb .column
    xor edx, edx
.column:
    cmp ecx, 4900
    jb .next
    movzx eax, byte [t2_row]
    inc eax
    cmp edi, eax
    cmovb edi, eax
    shl edi, 5
    add edi, 6
    mov edx, [native_doc_h]
    sub edx, 6
    and edx, 31
    add edi, edx
    movzx eax, byte [t2_col]
    inc eax
    shl eax, 4
    add eax, 8
    cmp ebx, eax
    cmovb ebx, eax
    ret

; Fit the complete rainbow into the compact sidebar, retaining every color.
aw_palette_copy:
    pushad
    mov [aw_scale_record],esi
    call render_mark
    xor ebp,ebp
.row:
    mov eax,ebp
    movzx ecx,word [esi+6]
    imul eax,ecx
    xor edx,edx
    div dword [r_h]
    movzx ecx,word [esi+2]
    add eax,ecx
    imul eax,VID_ROW
    add eax,[aw_source]
    mov [aw_scale_row],eax
    mov edi,[r_y]
    add edi,ebp
    imul edi,VID_ROW
    mov eax,[r_x]
    lea edi,[VID_CANVAS+edi+eax*4]
    xor ebx,ebx
.pixel:
    mov eax,ebx
    movzx ecx,word [esi+4]
    imul eax,ecx
    xor edx,edx
    div dword [r_w]
    movzx ecx,word [esi]
    add eax,ecx
    mov edx,[aw_scale_row]
    mov eax,[edx+eax*4]
    stosd
    inc ebx
    cmp ebx,[r_w]
    jb .pixel
    inc ebp
    cmp ebp,[r_h]
    jb .row
    popad
    ret
aw_scale_record dd 0
aw_scale_row dd 0
