; Native-size retained application viewports. Documents remain owned by apps.
; Logical 800x600 coordinates never scale glyphs or alter document pixels.
AW_BASE equ 0x2000000
AW_BYTES equ 800*600
AW_BACK equ AW_BASE+5*AW_BYTES
aw_mode dd 0
aw_valid dd 0
aw_ctx db 0
aw_depth dd 0
aw_id dd 0
aw_mouse_x dd 0
aw_mouse_y dd 0
aw_panx times 6 dd 0
aw_pany times 6 dd 0
aw_rect times 6 dd 24, 16, 752, 568
aw_scroll db 0
aw_down db 0
aw_client_down db 0
aw_drag db 0
aw_newx dd 0
aw_newy dd 0
aw_grabx dd 0
aw_graby dd 0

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
    mov eax, 0x0F0F0F0F
    mov ecx, AW_BYTES/4
    rep stosd
    pop edi
.copy:
    mov edi, RENDER_CANVAS
    mov ecx, AW_BYTES/4
    rep movsd
    mov al, 1
    call aw_bind_mouse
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
    mov byte [aw_ctx], 0
    mov dword [native_client_w], 800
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
    mov eax, [aw_mouse_x]
    sub eax, [edi]
    sub eax, 2
    mov ecx, [aw_id]
    mov [m_x], eax
    mov eax, [aw_mouse_y]
    sub eax, [edi+4]
    sub eax, 2
    cmp eax, 80
    jl .menu
    add eax, [aw_pany+ecx*4]
    mov ebx, [aw_panx+ecx*4]
    add [m_x], ebx
.menu:mov [m_y], eax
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
    mov ebp, 799
    cmp eax, ebp
    cmovg eax, ebp
    mov [aw_mouse_x], eax
    mov eax, [aw_mouse_y]
    xor ebp, ebp
    cmp eax, ebp
    cmovl eax, ebp
    mov ebp, 599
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
    call raw_hp_draw
    mov eax, [aw_id]
    call aw_surface
    mov edi, esi
    mov esi, RENDER_CANVAS
    mov ecx, AW_BYTES/4
    rep movsd
    mov eax, [aw_id]
    bts dword [aw_valid], eax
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
    call aw_mark
    call frame_end
    ret

aw_mark:
    mov dword [r_x], 0
    mov dword [r_y], 0
    mov dword [r_w], 800
    mov dword [r_h], 600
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
    mov ebx, 800
    mov edi, [aw_geom]
    mov esi, [edi]
    add esi, 2
    mov ecx, [edi+8]
    sub ecx, 4
    mov edi, [edi+4]
    add edi, 2
    mov edx, 80
    call frame_copy
    mov eax, [aw_pany+ebp*4]
    add eax, 80
    imul eax, 800
    add eax, [aw_source]
    add eax, [aw_panx+ebp*4]
    mov ebx, 800
    mov edi, [aw_geom]
    mov esi, [edi]
    add esi, 2
    mov ecx, [edi+8]
    sub ecx, 24
    mov edx, [edi+12]
    sub edx, 104
    mov edi, [edi+4]
    add edi, 82
    call frame_copy
    call aw_bars
    call aw_compact_menus
    call aw_caption
.done:popad
    ret

aw_bars:
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, [edi+8]
    sub eax, 22
    mov [r_x], eax
    mov eax, [edi+4]
    add eax, 82
    mov [r_y], eax
    mov dword [r_w], 20
    mov eax, [edi+12]
    sub eax, 104
    mov [r_h], eax
    mov dword [r_c], C_BLACK
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    sub dword [r_w], 4
    sub dword [r_h], 4
    mov dword [r_c], C_WHITE
    call fill_rect
    mov eax, [r_h]
    imul eax, [r_h]
    xor edx, edx
    mov ecx, 520
    div ecx
    mov [aw_vlen], eax
    mov ecx, [r_h]
    sub ecx, eax
    mov eax, [aw_pany+ebp*4]
    imul eax, ecx
    mov ecx, 520
    sub ecx, [r_h]
    sub ecx, 4
    xor edx, edx
    div ecx
    add [r_y], eax
    mov eax, [aw_vlen]
    mov [r_h], eax
    mov dword [r_c], C_BLUE
    call fill_rect
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, 2
    mov [r_x], eax
    mov eax, [edi+4]
    add eax, [edi+12]
    sub eax, 22
    mov [r_y], eax
    mov eax, [edi+8]
    sub eax, 24
    mov [r_w], eax
    mov dword [r_h], 20
    mov dword [r_c], C_BLACK
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    sub dword [r_w], 4
    sub dword [r_h], 4
    mov dword [r_c], C_WHITE
    call fill_rect
    mov eax, [r_w]
    imul eax, [r_w]
    xor edx, edx
    mov ecx, 800
    div ecx
    mov [aw_hlen], eax
    mov ecx, [r_w]
    sub ecx, eax
    mov eax, [aw_panx+ebp*4]
    imul eax, ecx
    mov ecx, 800
    sub ecx, [r_w]
    sub ecx, 4
    xor edx, edx
    div ecx
    add [r_x], eax
    mov eax, [aw_hlen]
    mov [r_w], eax
    mov dword [r_c], C_BLUE
    call fill_rect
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
    jmp .done
.full:
    mov dword [z_fz_hidden_mask], 0x3FE
.done:popad
    ret

aw_geom dd 0
aw_source dd 0
aw_vlen dd 0
aw_hlen dd 0
aw_titles dd 0,s_ffile,s_ftext,s_fpaint,s_gboil,s_fitge
aw_caption:
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, 258
    mov [r_x], eax
    mov eax, [edi+4]
    add eax, 2
    mov [r_y], eax
    mov eax, [edi+8]
    sub eax, 260
    mov [r_w], eax
    mov dword [r_h], 36
    mov dword [r_c], 15
    call fill_rect
    mov esi, [aw_titles+ebp*4]
    call strlen
    shl ecx, 4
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
    mov eax, 708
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
.full:mov eax, 708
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
    mov eax, [aw_pany+ecx*4]
    sub [r_y], eax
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
    btr dword [aw_mode], eax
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
    mov byte [aw_drag], 1
    call aw_outline
    jmp .consume
.body:
    mov eax, [edi+8]
    sub eax, 22
    cmp esi, eax
    jae .vertical
    mov eax, [edi+12]
    sub eax, 22
    cmp ebx, eax
    jae .horizontal
    test byte [m_btn], 1
    jz .pass
    mov byte [aw_client_down], 1
    jmp .pass
.vertical:
    cmp ebx, 82
    jl .consume
    mov byte [cu_kind], 1
    test byte [m_btn], 1
    jz .consume
    mov byte [aw_scroll], 1
    jmp .scrolling
.horizontal:
    mov byte [cu_kind], 1
    test byte [m_btn], 1
    jz .consume
    mov byte [aw_scroll], 2
.scrolling:
    mov byte [cu_kind], 1
    cmp byte [aw_scroll], 1
    jne .horizontal_set
    mov eax, [m_y]
    sub eax, [edi+4]
    sub eax, 82
    mov ecx, [edi+12]
    sub ecx, 104
    mov ebx, 520
    sub ebx, ecx
    jmp .set_pan
.horizontal_set:
    mov eax, [m_x]
    sub eax, [edi]
    sub eax, 2
    mov ecx, [edi+8]
    sub ecx, 24
    mov ebx, 800
    sub ebx, ecx
.set_pan:
    xor edx, edx
    cmp eax, edx
    cmovl eax, edx
    cmp eax, ecx
    cmovg eax, ecx
    imul eax, ebx
    xor edx, edx
    div ecx
    cmp byte [aw_scroll], 1
    jne .store_x
    mov [aw_pany+ebp*4], eax
    jmp .scroll_draw
.store_x:mov [aw_panx+ebp*4], eax
.scroll_draw:
    test byte [m_btn], 1
    jnz .scroll_held
    mov byte [aw_scroll], 0
.scroll_held:
    call redraw
    jmp .consume
.scroll_done:
    mov byte [aw_scroll], 0
    jmp .consume
.dragging:
    mov byte [cu_kind], 9
    call aw_outline
    mov eax, [m_x]
    sub eax, [aw_grabx]
    xor ecx, ecx
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx, 800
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
    mov ecx, 600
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
    mov eax, [edi+8]
    mov [r_w], eax
    mov dword [r_h], 2
    call fill_rect
    mov eax, [edi+12]
    sub eax, 2
    add [r_y], eax
    call fill_rect
    mov eax, [aw_newy]
    add eax, 2
    mov [r_y], eax
    mov eax, [edi+12]
    sub eax, 4
    mov [r_h], eax
    mov dword [r_w], 2
    call fill_rect
    mov eax, [edi+8]
    sub eax, 2
    add [r_x], eax
    call fill_rect
    pop dword [r_fn]
    call frame_end
    popad
    ret

; File/Help lose only four pixels of padding, never glyph size.
aw_compact_menus:
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, 82
    mov [r_x], eax
    mov eax, [edi+4]
    add eax, 44
    mov [r_y], eax
    mov dword [r_w], 4
    mov dword [r_h], 34
    mov dword [r_c], 15
    call fill_rect
    sub dword [r_x], 2
    mov dword [r_w], 2
    mov dword [r_c], 0
    call fill_rect
    call hp_bw
    mov edi, [aw_geom]
    mov eax, [edi]
    add eax, 90
    add eax, ecx
    mov [r_x], eax
    mov dword [r_w], 4
    mov dword [r_c], 15
    call fill_rect
    sub dword [r_x], 2
    mov dword [r_w], 2
    mov dword [r_c], 0
    call fill_rect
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
AW_WRAP files_tools_motion, 1, raw_files_tools_motion
AW_WRAP boil_draw, 4, raw_boil_draw
AW_HIT boil_hit, 4, raw_boil_hit
AW_WRAP boil_press, 4, raw_boil_press
AW_WRAP boil_key, 4, raw_boil_key
AW_WRAP hp_draw, 0, raw_hp_draw
AW_HIT hp_hit, 0, raw_hp_hit
