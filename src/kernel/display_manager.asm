; Display settings extension. Loaded separately from the fixed 128 KiB kernel.
; All private desktop services are bound through a versioned host table.
; The shared KAPI jump table and existing application offsets stay unchanged.
bits 32
vu_begin:
    db 'VDUI'
    dd 1
    times 0x10-($-vu_begin) db 0
    jmp near vu_init
    jmp near vu_draw
    jmp near vu_hit
    jmp near vu_press
    jmp near vu_save
    jmp near vu_tick
    jmp near vu_overlay
    jmp near vu_mouse
    jmp near vu_key
    jmp near vu_abort
    jmp near vu_install
    jmp near vu_calc_grid
    jmp near wu_tabs
    jmp near wu_background
    jmp near wu_palette_needed
    jmp near wu_background_base

%macro VUCALL 1
%if %1 = 24
    push eax
    push ebx
%endif
    push ebp
    mov ebp,[vu_ctx]
    call [ebp+%1]
    pop ebp
%if %1 = 24
    pop ebx
    pop eax
%endif
%endmacro
%macro VUPTR 2
    mov %1,[vu_ctx]
    mov %1,[%1+%2]
%endmacro

vu_init:
    pushad
    mov [vu_ctx],esi
    call wu_init
    push ebx
    mov edi,vu_cfg
    mov dword [edi],'VIEW'
    mov byte [edi+4],1
    mov eax,[VID_COLORS]
    mov [edi+5],al
    mov [edi+14],al
    mov eax,[VID_UI_SCALE]
    mov [edi+7],al
    mov [edi+15],al
    mov eax,[VID_PW]
    mov [edi+8],ax
    mov [edi+16],ax
    mov eax,[VID_PH]
    mov [edi+10],ax
    mov [edi+18],ax
    mov eax,[VID_TEXT_SCALE]
    mov [edi+12],ax
    mov [edi+20],ax
    pop ebx
    cmp dword [ebx+160],'VIEW'
    jne .configured
    cmp byte [ebx+164],1
    jne .configured
    lea esi,[ebx+160]
    mov ecx,22
    rep movsb
.configured:
    mov eax,[VID_COLORS]
    mov [vu_cfg+5],al
    mov eax,[VID_UI_SCALE]
    mov [vu_cfg+7],al
    mov eax,[VID_PW]
    mov [vu_cfg+8],ax
    mov eax,[VID_PH]
    mov [vu_cfg+10],ax
    mov eax,[VID_TEXT_SCALE]
    mov [vu_cfg+12],ax
    mov byte [vu_trial],0
    mov byte [vu_cfg+6],0
    mov dword [VID_CFG_TRIAL],0
.stable:
    mov eax,[VID_COLORS]
    mov [vu_color],eax
    mov eax,[VID_UI_SCALE]
    mov [vu_ui],eax
    mov eax,[VID_TEXT_SCALE]
    mov [vu_text],eax
    mov eax,[VID_PW]
    mov [vu_width],eax
    mov eax,[VID_PH]
    mov [vu_height],eax
    mov byte [vu_drop],0
    mov byte [vu_list_drag],0
    mov eax,[VID_SW]
    sub eax,432
    shr eax,1
    mov [vu_modal_x],eax
    mov eax,[VID_SH]
    sub eax,200
    shr eax,1
    mov [vu_modal_y],eax
    call vu_modes
    VUPTR edx,168
    mov al,[vu_trial]
    mov [edx],al
    popad
    ret

; Build a deduplicated list using the BIOS records, never invent a mode.
vu_modes:
    pushad
    mov dword [vu_count],0
    mov esi,VIDEO_BOOT_MODES
    movzx ecx,word [VIDEO_BOOT_INFO+4]
.next:
    test ecx,ecx
    jz .done
    mov al,[esi+6]
    cmp dword [vu_color],4
    jne .indexed
    cmp al,24
    je .test
    cmp al,32
    jne .skip
    jmp .test
.indexed:
    cmp al,8
    jne .skip
.test:
    mov eax,[esi+2]
    xor ebx,ebx
.unique:
    cmp ebx,[vu_count]
    jae .append
    cmp eax,[vu_modes_list+ebx*4]
    je .skip
    inc ebx
    jmp .unique
.append:
    cmp ebx,48
    jae .skip
    mov [vu_modes_list+ebx*4],eax
    inc dword [vu_count]
.skip:
    add esi,16
    dec ecx
    jmp .next
.done:
    ; Stable ascending dimensions keep keyboard navigation predictable.
    mov ecx,[vu_count]
.outer:
    dec ecx
    jle .select
    xor ebx,ebx
.inner:
    mov eax,[vu_modes_list+ebx*4]
    cmp eax,[vu_modes_list+ebx*4+4]
    jbe .ordered
    xchg eax,[vu_modes_list+ebx*4+4]
    mov [vu_modes_list+ebx*4],eax
.ordered:
    inc ebx
    cmp ebx,ecx
    jb .inner
    jmp .outer
.select:
    xor ebx,ebx
    mov eax,[vu_height]
    shl eax,16
    mov ax,[vu_width]
.find:
    cmp ebx,[vu_count]
    jae .fallback
    cmp eax,[vu_modes_list+ebx*4]
    je .selected
    inc ebx
    jmp .find
.fallback:
    mov ebx,[vu_count]
    test ebx,ebx
    jz .exit
    dec ebx
.selected:
    mov [vu_res],ebx
    mov eax,[vu_modes_list+ebx*4]
    movzx edx,ax
    mov [vu_width],edx
    shr eax,16
    mov [vu_height],eax
    call vu_scale_limits
.exit:
    popad
    ret

vu_res_string:
    pushad
    mov edi,vu_buf
    movzx eax,word [vu_modes_list+eax*4]
    VUCALL 40
    mov al,'x'
    stosb
    mov eax,[vu_string_index]
    movzx eax,word [vu_modes_list+eax*4+2]
    VUCALL 40
    mov byte [edi],0
    popad
    mov esi,vu_buf
    ret

vu_button:
    call vu_localize
    xor edi,edi
    cmp byte [vu_drag],54
    jne .draw
    cmp byte [vu_apply_hover],1
    jne .draw
    inc edi
.draw:
    VUCALL 32
    ret
vu_label:
    call vu_localize
    mov eax,16
    VUCALL 28
    ret

vu_draw:
    VUPTR eax,20
    cmp byte [eax],4
    je wu_draw
    pushad
    mov esi,vu_resolution
    mov ebx,140
    call vu_label
    mov eax,[vu_res]
    mov [vu_string_index],eax
    call vu_res_string
    mov ebx,138
    call vu_field
    mov esi,vu_colors
    mov ebx,204
    call vu_label
    mov eax,[vu_color]
    mov esi,[vu_color_names+eax*4]
    mov ebx,202
    call vu_field
    mov esi,vu_text_label
    mov ebx,268
    call vu_label
    mov eax,[vu_text]
    mov ebx,272
    call vu_slider
    mov esi,vu_ui_label
    mov ebx,332
    call vu_label
    mov eax,[vu_ui]
    mov ebx,336
    call vu_slider
    VUPTR eax,8
    mov eax,[eax]
    sub eax,176
    mov ebx,400
    mov ecx,160
    mov edx,36
    mov esi,vu_apply
    call vu_button
    mov eax,16
    mov ebx,400
    mov esi,vu_restart_label
    call vu_localize
    VUCALL 28
    cmp byte [vu_drop],0
    je .done
    call vu_dropdown
.done:
    popad
    ret

; Match the installer's framed field and separate arrow cell.
vu_field:
    pushad
    call vu_localize
    mov [vu_field_text],esi
    mov [vu_field_y],ebx
    mov eax,240
    mov ecx,320
    mov edx,36
    mov dword [r_c],C_BLACK
    VUCALL 24
    call vu_register_local
    add eax,2
    add ebx,2
    sub ecx,4
    sub edx,4
    mov dword [r_c],C_WHITE
    VUCALL 24
    mov eax,248
    mov ebx,[vu_field_y]
    add ebx,2
    mov esi,[vu_field_text]
    VUCALL 28
    mov eax,524
    mov ebx,[vu_field_y]
    add ebx,2
    mov ecx,2
    mov edx,32
    mov dword [r_c],C_BLACK
    VUCALL 24
    add eax,10
    add ebx,11
    mov ecx,14
    mov edx,2
.arrow:
    VUCALL 24
    add eax,2
    add ebx,2
    sub ecx,4
    jns .arrow
    popad
    ret

vu_register_local:
    pushad
    VUPTR esi,0
    add eax,[esi]
    mov [r_x],eax
    VUPTR esi,4
    add ebx,[esi]
    mov [r_y],ebx
    mov [r_w],ecx
    mov [r_h],edx
    xor edi,edi
    VUCALL 60
    popad
    ret

; Native track and thumb; percentages are staged until reboot.
vu_slider:
    pushad
    mov [vu_slider_value],eax
    mov [vu_slider_y],ebx
    mov dword [r_c],C_BLACK
    mov eax,240
    add ebx,10
    mov ecx,220
    mov edx,4
    VUCALL 24
    mov eax,[vu_slider_value]
    sub eax,100
    imul eax,210
    xor edx,edx
    mov ecx,28
    div ecx
    add eax,240
    mov ebx,[vu_slider_y]
    call vu_slider_handle
    mov eax,[vu_slider_value]
    mov edi,vu_buf
    VUCALL 40
    mov al,'%'
    stosb
    mov byte [edi],0
    mov eax,480
    mov ebx,[vu_slider_y]
    mov esi,vu_buf
    VUCALL 28
    popad
    ret

; Shared FloPaint geometry: 10x24 black handle, 2-pixel white inset.
; EAX/EBX are the top-left in native Settings coordinates.
vu_slider_handle:
    pushad
    mov ecx,10
    mov edx,24
    mov dword [r_c],C_BLACK
    VUCALL 24
    add eax,2
    add ebx,2
    mov ecx,6
    mov edx,20
    mov dword [r_c],C_WHITE
    VUCALL 24
    popad
    ret

vu_dropdown:
    pushad
    mov ebx,174
    mov ecx,[vu_count]
    cmp byte [vu_drop],1
    je .list
    mov ebx,238
    mov ecx,5
.list:
    mov [vu_list_y],ebx
    mov [vu_list_count],ecx
    cmp ecx,7
    jbe .height
    mov ecx,7
.height:
    mov [vu_visible],ecx
    imul edx,ecx,34
    add edx,4
    mov [vu_list_height],edx
    mov dword [r_c],C_BLACK
    mov eax,246
    add ebx,6
    mov ecx,320
    VUCALL 24
    sub eax,6
    sub ebx,6
    VUCALL 24
    add eax,2
    add ebx,2
    sub ecx,4
    sub edx,4
    mov dword [r_c],C_WHITE
    VUCALL 24
    xor ebp,ebp
.row:
    mov eax,ebp
    add eax,[vu_top]
    cmp eax,[vu_list_count]
    jae .done
    cmp ebp,[vu_visible]
    jae .done
    mov [vu_string_index],eax
    mov esi,[vu_color_names+eax*4]
    cmp byte [vu_drop],1
    jne .color
    call vu_res_string
.color:
    call vu_localize
    mov [vu_field_text],esi
    imul ebx,ebp,34
    add ebx,[vu_list_y]
    add ebx,2
    mov eax,242
    mov ecx,316
    cmp dword [vu_list_count],7
    jbe .row_width
    mov ecx,298
.row_width:
    mov edx,34
    mov dword [r_c],C_WHITE
    mov edi,[vu_string_index]
    cmp edi,[vu_focus]
    jne .background
    mov dword [r_c],C_BLACK
.background:
    VUCALL 24
    call vu_register_local
    mov dword [r_c],C_BLACK
    cmp edi,[vu_focus]
    jne .text
    mov dword [r_c],C_WHITE
.text:
    ; The installer's rows have no individual borders.
    mov eax,248
    add ebx,1
    VUPTR edx,0
    add eax,[edx]
    mov [t_x],eax
    VUPTR edx,4
    add ebx,[edx]
    mov [t_y],ebx
    mov esi,[vu_field_text]
    call draw_big
    inc ebp
    jmp .row
.done:
    cmp dword [vu_list_count],7
    jbe .return
    VUPTR eax,0
    mov eax,[eax]
    add eax,542
    VUPTR ebx,4
    mov ebx,[ebx]
    add ebx,[vu_list_y]
    add ebx,2
    mov ecx,[vu_list_height]
    sub ecx,4
    xor edx,edx
    mov esi,7
    mov edi,[vu_list_count]
    mov ebp,[vu_top]
    call sbar
    mov eax,542
    mov ebx,[vu_list_y]
    add ebx,2
    mov ecx,16
    mov edx,[vu_list_height]
    sub edx,4
    call vu_register_local
.return:
    popad
    ret

; ESI/EDI are the pointer relative to the Setting window. Return sub-ID.
vu_hit:
    VUPTR eax,20
    cmp byte [eax],4
    je wu_hit
    mov al,247
    cmp byte [vu_drop],0
    je .fields
    mov ebx,174
    mov ecx,[vu_count]
    cmp byte [vu_drop],1
    je .popup
    mov ebx,238
    mov ecx,5
.popup:
    cmp esi,240
    jb .fields
    cmp esi,560
    jae .fields
    mov eax,edi
    sub eax,ebx
    jb .fields
    xor edx,edx
    mov ebx,34
    div ebx
    cmp eax,[vu_visible]
    jae .fields
    add eax,[vu_top]
    cmp eax,ecx
    jae .fields
    add eax,60
    jmp .sub
.fields:
    cmp esi,240
    jb .apply
    cmp esi,560
    jae .apply
    mov eax,edi
    sub eax,138
    cmp eax,36
    jb .resolution
    mov eax,edi
    sub eax,202
    cmp eax,36
    jb .colors
    mov eax,edi
    sub eax,272
    cmp eax,24
    jb .text
    mov eax,edi
    sub eax,336
    cmp eax,24
    jb .ui
.apply:
    mov eax,edi
    sub eax,400
    cmp eax,36
    jae .inside
    VUPTR ebx,8
    mov ebx,[ebx]
    sub ebx,176
    cmp esi,ebx
    jb .inside
    add ebx,160
    cmp esi,ebx
    jae .inside
    mov al,54
    jmp .sub
.resolution: mov al,50
    jmp .sub
.colors: mov al,51
    jmp .sub
.text: mov al,52
    jmp .sub
.ui: mov al,53
.sub:
    VUPTR ebx,16
    mov [ebx],al
    mov al,255
    ret
.inside:
    mov al,247
    ret

vu_press:
    VUPTR eax,20
    cmp byte [eax],4
    je wu_press
    pushad
    VUPTR eax,16
    movzx eax,byte [eax]
    cmp eax,50
    je .res
    cmp eax,51
    je .color
    cmp eax,52
    je .text
    cmp eax,53
    je .ui
    cmp eax,54
    je .apply
    cmp eax,60
    jae .choose
    jmp .done
.apply:
    mov byte [vu_drop],0
    mov byte [vu_list_drag],0
    mov byte [vu_file_menu],0
    mov byte [vu_modal_down],0
    mov byte [vu_trial],1
    VUPTR edx,168
    mov byte [edx],1
    VUCALL 36
    jmp .done
.res:
    xor byte [vu_drop],1
    mov eax,[vu_res]
    mov [vu_focus],eax
    mov dword [vu_top],0
    jmp .draw
.color:
    cmp byte [vu_drop],2
    sete al
    xor al,1
    shl al,1
    mov [vu_drop],al
    mov eax,[vu_color]
    mov [vu_focus],eax
    mov dword [vu_top],0
    jmp .draw
.choose:
    sub eax,60
    cmp byte [vu_drop],1
    jne .choose_color
    mov [vu_res],eax
    mov eax,[vu_modes_list+eax*4]
    movzx edx,ax
    mov [vu_width],edx
    shr eax,16
    mov [vu_height],eax
    call vu_scale_limits
    jmp .chosen
.choose_color:
    mov [vu_color],eax
    call vu_modes
.chosen:
    mov byte [vu_drop],0
    mov byte [vu_list_drag],0
    jmp .draw
.text:
    call vu_slider_at
    cmp eax,[vu_ui]
    cmova eax,[vu_ui]
    mov [vu_text],eax
    jmp .draw
.ui:
    call vu_slider_at
    mov [vu_ui],eax
    cmp eax,[vu_text]
    jae .draw
    mov [vu_text],eax
.draw:
    VUCALL 36
.done:
    popad
    ret
vu_slider_at:
    mov eax,[m_x]
    VUPTR ebx,0
    sub eax,[ebx]
    sub eax,240
    xor edx,edx
    test eax,eax
    cmovs eax,edx
    mov ecx,210
    cmp eax,ecx
    cmova eax,ecx
    imul eax,28
    xor edx,edx
    div ecx
    add eax,100
    ; Smaller resolutions already shrink the whole interface automatically.
    mov ebx,[vu_width]
    imul ebx,100
    mov ecx,800
    push eax
    mov eax,ebx
    xor edx,edx
    div ecx
    mov ebx,eax
    mov eax,[vu_height]
    imul eax,100
    mov ecx,600
    xor edx,edx
    div ecx
    cmp eax,ebx
    cmova eax,ebx
    mov ecx,100
    cmp eax,ecx
    cmovb eax,ecx
    mov ebx,eax
    pop eax
    cmp eax,ebx
    cmova eax,ebx
    ret

vu_ctx dd 0
vu_color dd 3
vu_ui dd 100
vu_text dd 100
vu_width dd 1024
vu_height dd 768
vu_res dd 0
vu_count dd 0
vu_top dd 0
vu_string_index dd 0
vu_list_y dd 0
vu_list_count dd 0
vu_slider_y dd 0
vu_slider_value dd 0
vu_drop db 0
vu_buf times 24 db 0
vu_modes_list times 48 dd 0
vu_color_names dd vu_c0,vu_c1,vu_c2,vu_c3,vu_c4
vu_c0 db '2 colors',0
vu_c1 db '4 colors',0
vu_c2 db '16 colors',0
vu_c3 db '256 colors',0
vu_c4 db 'Millions colors',0
vu_resolution db 'Resolution',0
vu_colors db 'Color mode',0
vu_text_label db 'Text size',0
vu_ui_label db 'Interface',0
vu_apply db 'Apply',0
vu_restart_label db 'After reboot',0
vu_empty db 0
vu_arrow db 'v',0

; Persist only committed/pending configuration, not edits in the View controls.
vu_save:
    call wu_save
    pushad
    add edi,160
    mov esi,vu_cfg
    mov ecx,22
    rep movsb
    popad
    ret
vu_abort:
    mov byte [vu_drop],0
    mov byte [vu_list_drag],0
    mov byte [vu_drag],0
    mov byte [vu_apply_state],0
    mov byte [vu_wait_app],0
    ret

vu_tick:
    pushad
    cmp byte [vu_trial],0
    jne .done
.apply:
    cmp byte [vu_apply_state],0
    je .done
    cmp byte [sv_who],0
    jne .done
    VUPTR edx,116
    cmp byte [edx],0
    jne .done
    VUPTR edx,120
    cmp byte [edx],0
    jne .failed
    mov al,[vu_wait_app]
    mov byte [vu_wait_app],0
    cmp al,1
    jne .waiting_itge
    VUPTR edx,124
    cmp byte [edx],0
    jne .failed
.waiting_itge:
    cmp al,2
    jne .waiting_text
    VUPTR edx,128
    cmp byte [edx],0
    jne .failed
.waiting_text:
    cmp al,3
    jne .next_app
    VUPTR edx,132
    cmp byte [edx],0
    jne .failed
.next_app:
    VUPTR edx,124
    cmp byte [edx],0
    je .itge
    mov byte [vu_wait_app],1
    VUCALL 68
    jmp .done
.itge:
    VUPTR edx,128
    cmp byte [edx],0
    je .text
    mov byte [vu_wait_app],2
    VUCALL 72
    jmp .done
.text:
    VUPTR edx,132
    cmp byte [edx],0
    je .commit
    mov byte [vu_wait_app],3
    VUCALL 76
    jmp .done
.commit:
    mov eax,[vu_color]
    mov [vu_cfg+5],al
    mov eax,[vu_ui]
    mov [vu_cfg+7],al
    mov eax,[vu_width]
    mov [vu_cfg+8],ax
    mov eax,[vu_height]
    mov [vu_cfg+10],ax
    mov eax,[vu_text]
    mov [vu_cfg+12],ax
    mov byte [vu_cfg+6],0
    mov al,[vu_cfg+5]
    mov [vu_cfg+14],al
    mov al,[vu_cfg+7]
    mov [vu_cfg+15],al
    mov eax,[vu_cfg+8]
    mov [vu_cfg+16],eax
    mov ax,[vu_cfg+12]
    mov [vu_cfg+20],ax
    VUCALL 44
    VUCALL 48
.failed:
    call vu_abort
.done:
    popad
    ret

vu_revert:
    call vu_outline_cancel
    mov al,[vu_cfg+14]
    mov [vu_cfg+5],al
    mov al,[vu_cfg+15]
    mov [vu_cfg+7],al
    mov eax,[vu_cfg+16]
    mov [vu_cfg+8],eax
    mov ax,[vu_cfg+20]
    mov [vu_cfg+12],ax
    mov byte [vu_cfg+6],0
    VUCALL 44
    VUCALL 48
    ret
vu_keep:
    call vu_outline_cancel
    mov al,[vu_cfg+5]
    mov [vu_cfg+14],al
    mov al,[vu_cfg+7]
    mov [vu_cfg+15],al
    mov eax,[vu_cfg+8]
    mov [vu_cfg+16],eax
    mov ax,[vu_cfg+12]
    mov [vu_cfg+20],ax
    mov byte [vu_cfg+6],0
    mov byte [vu_trial],0
    VUPTR edx,168
    mov byte [edx],0
    VUCALL 44
    VUCALL 36
    ret

; Compact native System confirmation, with a draggable title and real timeout.
vu_overlay:
    call wu_overlay
    cmp byte [vu_trial],0
    je .return
    pushad
    mov eax,[vu_modal_x]
    mov [cw_x],eax
    mov eax,[vu_modal_y]
    mov [cw_y],eax
    mov dword [win_w],432
    mov dword [win_h],200
    VUCALL 80
    mov eax,[cw_x]
    add eax,2
    mov [r_x],eax
    mov eax,[cw_y]
    add eax,40
    mov [r_y],eax
    mov dword [r_w],428
    mov dword [r_h],2
    mov dword [r_c],C_BLACK
    call fill_rect
    mov eax,[cw_x]
    mov ebx,[cw_y]
    add ebx,4
    mov edx,432
    mov esi,vu_system
    call vu_localize
    call sys_modal_center
    mov eax,[cw_x]
    mov ebx,[cw_y]
    mov ecx,432
    mov dl,[vu_file_menu]
    call sys_file_draw
    mov eax,[cw_x]
    add eax,400
    mov ebx,[cw_y]
    add ebx,8
    xor edi,edi
    cmp byte [vu_modal_down],3
    jne .x
    cmp byte [vu_hover],3
    jne .x
    inc edi
.x: VUCALL 88
    mov eax,[cw_x]
    add eax,16
    mov [t_x],eax
    mov eax,[cw_y]
    add eax,92
    mov [t_y],eax
    mov esi,vu_restart_question
    call vu_localize
    call draw_big
    mov eax,16
    mov ebx,148
    mov ecx,120
    mov edx,36
    mov esi,vu_cancel_label
    call vu_localize
    mov edi,2
    call vu_confirm_button
    mov eax,156
    mov esi,vu_ok_label
    mov edi,1
    call vu_confirm_button
    mov eax,296
    mov esi,vu_no_label
    call vu_localize
    mov edi,6
    call vu_confirm_button
    cmp byte [vu_modal_down],4
    jne .no_ghost
    call vu_outline
.no_ghost:
    popad
.return:
    ret

vu_confirm_button:
    pushad
    mov [vu_confirm_id],edi
    xor edi,edi
    mov al,[vu_modal_down]
    cmp al,[vu_confirm_id]
    jne .draw
    cmp al,[vu_hover]
    jne .draw
    inc edi
.draw:
    mov eax,[esp+28]
    VUCALL 32
    popad
    ret
vu_confirm_cancel:
    call vu_outline_cancel
    mov byte [vu_trial],0
    mov byte [vu_file_menu],0
    mov byte [vu_modal_down],0
    VUPTR edx,168
    mov byte [edx],0
    VUCALL 36
    ret
vu_confirm_ok:
    call vu_confirm_cancel
    mov byte [vu_apply_state],1
    mov byte [vu_wait_app],0
    ret
vu_confirm_id dd 0
vu_restart_question db 'Restart the computer?',0
vu_cancel_label db 'Cancel',0
vu_ok_label db 'OK',0
vu_no_label db 'No',0

; Only the countdown field changes between mouse events.
vu_countdown_draw:
    pushad
    mov eax,[vu_modal_x]
    add eax,16
    mov [r_x],eax
    mov [t_x],eax
    mov eax,[vu_modal_y]
    add eax,130
    mov [r_y],eax
    mov [t_y],eax
    mov dword [r_w],400
    mov dword [r_h],32
    mov dword [r_c],C_WHITE
    call fill_rect
    mov dword [r_c],C_BLACK
    mov edi,vu_countdown
    mov eax,[vu_seconds]
    call u32str
    mov esi,vu_seconds_label
    call vu_localize
.copy:
    lodsb
    stosb
    test al,al
    jnz .copy
    mov esi,vu_countdown
    call draw_big
    popad
    ret

; Use the existing native System/DOS border, keeping all drag globals intact.
vu_outline:
    mov eax,[vu_ghost_x]
    mov ebx,[vu_ghost_y]
    mov ecx,432
    mov edx,200
    VUCALL 164
    ret
vu_outline_cancel:
    cmp byte [vu_modal_down],4
    jne .done
    VUCALL 136
    call vu_outline
    mov byte [vu_modal_down],0
    VUPTR edx,108
    mov byte [edx],0
.done:ret

vu_modal_hit:
    xor eax,eax
    mov esi,[m_x]
    sub esi,[vu_modal_x]
    mov edi,[m_y]
    sub edi,[vu_modal_y]
    mov dl,[vu_file_menu]
    call sys_file_hit
    cmp al,193
    je .file
    cmp al,194
    je .exit
    xor eax,eax
    cmp edi,8
    jb .done
    cmp edi,30
    ja .buttons
    cmp esi,400
    jb .title
    cmp esi,424
    jae .done
    mov al,3
    ret
.title:
    cmp esi,4
    jb .done
    cmp esi,396
    jae .done
    mov al,4
    ret
.buttons:
    sub edi,148
    cmp edi,36
    jae .done
    sub esi,16
    cmp esi,120
    jb .cancel
    sub esi,140
    cmp esi,120
    jb .keep
    sub esi,140
    cmp esi,120
    jae .done
    mov al,6
    ret
.cancel:mov al,2
    ret
.keep:mov al,1
    ret
.file:mov al,5
    ret
.exit:mov al,3
.done:ret

vu_mouse:
    call wu_mouse
    jnc .wall_pass
    ret
.wall_pass:
    cmp byte [vu_trial],0
    je vu_settings_mouse
    pushad
    VUCALL 136
    mov al,[vu_hover]
    mov [vu_prev_hover],al
    call vu_modal_hit
    mov [vu_hover],al
    VUPTR edx,108
    mov byte [edx],0
    test al,al
    jz .edge
    cmp al,4
    je .edge
    mov byte [edx],1
.edge:
    cmp byte [vu_modal_down],4
    jne .button_edge
    mov byte [edx],9
.button_edge:
    VUPTR edx,100
    mov al,[edx]
    and al,1
    cmp al,[vu_mouse_old]
    je .drag
    mov [vu_mouse_old],al
    test al,al
    jz .release
    mov al,[vu_hover]
    mov [vu_modal_down],al
    cmp al,4
    jne .draw
    VUPTR edx,108
    mov byte [edx],9
    mov eax,[m_x]
    sub eax,[vu_modal_x]
    mov [vu_drag_x],eax
    mov eax,[m_y]
    sub eax,[vu_modal_y]
    mov [vu_drag_y],eax
    mov eax,[vu_modal_x]
    mov [vu_ghost_x],eax
    mov eax,[vu_modal_y]
    mov [vu_ghost_y],eax
    call vu_outline
    jmp .done
.release:
    cmp byte [vu_modal_down],0
    je .done
    cmp byte [vu_modal_down],4
    jne .button_release
    call vu_outline_cancel
    mov eax,[vu_ghost_x]
    mov [vu_modal_x],eax
    mov eax,[vu_ghost_y]
    mov [vu_modal_y],eax
    jmp .draw
.button_release:
    mov al,[vu_modal_down]
    mov byte [vu_modal_down],0
    VUPTR edx,108
    xor ecx,ecx
    cmp byte [vu_hover],4
    je .release_cursor
    cmp byte [vu_hover],0
    setne cl
.release_cursor:
    mov [edx],cl
    cmp al,[vu_hover]
    jne .draw
    cmp al,1
    jne .not_keep
    call vu_confirm_ok
    jmp .done
.not_keep:
    cmp al,5
    jne .not_file
    xor byte [vu_file_menu],1
    jmp .draw
.not_file:
    cmp al,2
    je .revert
    cmp al,6
    je .revert
    cmp al,3
    jne .draw
.revert:
    call vu_confirm_cancel
    jmp .done
.drag:
    cmp byte [vu_modal_down],4
    jne .button_hover_drag
    mov eax,[m_x]
    sub eax,[vu_drag_x]
    mov ebx,[VID_SW]
    sub ebx,440
    xor ecx,ecx
    cmp eax,ecx
    cmovl eax,ecx
    cmp eax,ebx
    cmovg eax,ebx
    and eax,-8
    mov edx,[m_y]
    sub edx,[vu_drag_y]
    mov ebx,[VID_SH]
    sub ebx,208
    cmp edx,ecx
    cmovl edx,ecx
    cmp edx,ebx
    cmovg edx,ebx
    and edx,-2
    cmp eax,[vu_ghost_x]
    jne .move_ghost
    cmp edx,[vu_ghost_y]
    je .done
.move_ghost:
    push eax
    push edx
    call vu_outline
    pop edx
    pop eax
    mov [vu_ghost_x],eax
    mov [vu_ghost_y],edx
    call vu_outline
    jmp .done
.button_hover_drag:
    cmp byte [vu_modal_down],0
    je .done
    mov al,[vu_hover]
    cmp al,[vu_prev_hover]
    jne .draw
    jmp .done
.draw:
    VUCALL 36
.done:
    VUCALL 140
    popad
    stc
    ret
.pass:
    clc
    ret

vu_key:
    cmp byte [wu_menu],0
    je .wall_pass
    mov byte [wu_menu],0
    pushad
    VUCALL 36
    popad
    stc
    ret
.wall_pass:
    cmp byte [vu_trial],0
    je vu_settings_key
    pushad
    VUCALL 136
    cmp al,27
    jne .not_cancel_move
    cmp byte [vu_modal_down],4
    jne .revert
    call vu_outline_cancel
    VUCALL 36
    jmp .done
.not_cancel_move:
    cmp al,13
    je .keep
    cmp al,27
    je .revert
    cmp al,5
    je .revert
    jmp .done
.keep:
    call vu_confirm_ok
    jmp .done
.revert:
    call vu_confirm_cancel
.done:
    VUCALL 140
    popad
    stc
    ret
.pass:
    clc
    ret

vu_cfg times 22 db 0
vu_apply_state db 0
vu_wait_app db 0
vu_trial db 0
vu_mouse_old db 0
vu_modal_down db 0
vu_pass_tab db 0
vu_hover db 0
vu_prev_hover db 0
vu_deadline dd 0
vu_seconds dd 15
vu_modal_x dd 184
vu_modal_y dd 182
vu_drag_x dd 0
vu_drag_y dd 0
vu_ghost_x dd 0
vu_ghost_y dd 0
vu_countdown times 32 db 0
vu_system db 'System',0
vu_keep_label db 'Keep display settings?',0
vu_seconds_label db ' seconds to revert.',0
vu_keep_button db 'Keep',0
vu_revert_button db 'Revert',0

; Sliders capture the hand pointer for the complete drag, including outside.
vu_settings_mouse:
    pushad
    VUPTR edx,100
    mov al,[edx]
    and al,1
    mov ah,[vu_settings_old]
    mov [vu_settings_old],al
    call vu_list_mouse
    jnc .not_list_mouse
    popad
    stc
    ret
.not_list_mouse:
    cmp byte [vu_drop],0
    je .popup_checked
    test al,al
    jz .popup_checked
    test ah,ah
    jnz .popup_checked
    mov esi,[m_x]
    VUPTR edx,0
    sub esi,[edx]
    mov edi,[m_y]
    VUPTR edx,4
    sub edi,[edx]
    call vu_hit
    cmp al,255
    jne .close_popup
    VUPTR edx,16
    movzx eax,byte [edx]
    cmp eax,50
    je .popup_checked
    cmp eax,51
    je .popup_checked
    cmp eax,60
    jae .popup_checked
.close_popup:
    mov byte [vu_pass_tab],0
    mov ecx,edi
    sub ecx,88
    cmp ecx,36
    ja .consume_popup
    cmp esi,16
    jb .consume_popup
    cmp esi,544
    ja .consume_popup
    mov byte [vu_pass_tab],1
.consume_popup:
    VUCALL 136
    mov byte [vu_drop],0
    mov byte [vu_list_drag],0
    cmp byte [vu_pass_tab],1
    je .tab_popup_closed
    VUPTR edx,104
    mov byte [edx],1
.tab_popup_closed:
    VUCALL 36
    VUCALL 140
    popad
    cmp byte [vu_pass_tab],1
    je .pass_tab
    stc
    ret
.pass_tab:
    clc
    ret
.popup_checked:
    cmp byte [vu_drag],0
    jne .captured
    test al,al
    jz .pass
    test ah,ah
    jnz .pass
    VUPTR edx,112
    cmp byte [edx],0
    je .pass
    VUPTR ebx,20
    cmp byte [ebx],3
    jne .pass
    cmp byte [sv_who],0
    jne .pass
    VUPTR edx,116
    cmp byte [edx],0
    jne .pass
    VUCALL 96
    cmp al,2
    jne .pass
    mov esi,[m_x]
    VUPTR ebx,0
    sub esi,[ebx]
    mov edi,[m_y]
    VUPTR ebx,4
    sub edi,[ebx]
    call vu_hit
    cmp al,255
    jne .pass
    VUPTR ebx,16
    mov al,[ebx]
    cmp al,52
    je .capture
    cmp al,53
    je .capture
    cmp al,54
    jne .pass
.capture:
    mov [vu_drag],al
.captured:
    cmp byte [vu_drag],54
    je vu_apply_capture
    VUCALL 136
    VUPTR edx,108
    mov byte [edx],1
    VUPTR edx,100
    mov al,[edx]
    and al,1
    VUPTR edx,104
    mov [edx],al
    test al,al
    jz .release
    call vu_slider_at
    cmp byte [vu_drag],52
    jne .interface
    cmp eax,[vu_ui]
    cmova eax,[vu_ui]
    mov [vu_text],eax
    jmp .draw
.interface:
    mov [vu_ui],eax
    cmp eax,[vu_text]
    jae .draw
    mov [vu_text],eax
.draw:
    VUCALL 36
    jmp .done
.release:
    mov byte [vu_drag],0
.done:
    VUCALL 140
    popad
    stc
    ret
.pass:
    popad
    clc
    ret
vu_apply_capture:
    VUCALL 136
    VUPTR edx,108
    mov byte [edx],1
    mov esi,[m_x]
    VUPTR edx,0
    sub esi,[edx]
    mov edi,[m_y]
    VUPTR edx,4
    sub edi,[edx]
    call vu_hit
    xor ecx,ecx
    cmp al,255
    jne .hover
    VUPTR edx,16
    cmp byte [edx],54
    sete cl
.hover:
    VUPTR edx,100
    mov al,[edx]
    and al,1
    VUPTR edx,104
    mov [edx],al
    test al,al
    jz .release
    cmp cl,[vu_apply_hover]
    je .done
    mov [vu_apply_hover],cl
    VUCALL 36
    jmp .done
.release:
    mov byte [vu_drag],0
    mov byte [vu_apply_hover],0
    test cl,cl
    jz .cancel
    VUPTR edx,16
    mov byte [edx],54
    call vu_press
    jmp .done
.cancel:
    VUCALL 36
.done:
    VUCALL 140
    popad
    stc
    ret
vu_apply_hover db 0
vu_drag db 0
vu_settings_old db 0

vu_field_text dd 0
vu_field_y dd 0
vu_focus dd 0
vu_visible dd 5
vu_list_height dd 174
vu_file_menu db 0

; A filesystem copy lets installation disks boot without a large image tail.
; Only the pristine executable is stored; UI state and callbacks are excluded.
vu_install:
    pushad
    push dword [fs3_folder_id]
    VUPTR eax,144
    movzx eax,byte [eax]
    call fs_setdisk
    jc .done
    mov dword [fs3_folder_id],0
    mov esi,vu_flopsys
    call dir_find
    jc .done
    call dir_last_id
    mov [fs3_folder_id],eax
    mov esi,vu_file_name
    call file_read
    jc .new
    cmp eax,VIDUI_BYTES
    jne .replace
    mov esi,DATA_BUF
    mov edi,VIDUI_IMAGE
    mov ecx,VIDUI_BYTES/4
    repe cmpsd
    je .done
.replace:
    mov dl,1
    jmp .write
.new:
    xor edx,edx
.write:
    mov esi,vu_file_name
    mov edi,VIDUI_IMAGE
    mov ecx,VIDUI_BYTES
    call fs3_write_buffer
.done:
    pop dword [fs3_folder_id]
    popad
    ret
vu_flopsys db 'flopsys',0
vu_file_name db 'display.sys',0

; Use the installer's existing key codes and selection behavior.
vu_settings_key:
    pushad
    mov [vu_last_key],al
    VUPTR edx,112
    cmp byte [edx],0
    je .pass
    VUPTR edx,20
    cmp byte [edx],3
    jne .pass
    cmp byte [sv_who],0
    jne .pass
    VUPTR edx,116
    cmp byte [edx],0
    jne .pass
    VUCALL 96
    cmp al,2
    jne .pass
    mov al,[vu_last_key]
    cmp al,5
    je .exit
    cmp al,27
    je .close
    cmp al,32
    je .space
    cmp byte [vu_drop],0
    je .consumed
    cmp al,13
    je .choose
    mov ebx,[vu_focus]
    cmp al,0x90
    je .up
    cmp al,0x91
    jne .consumed
    inc ebx
    jmp .clamp
.up:
    test ebx,ebx
    jz .consumed
    dec ebx
.clamp:
    mov ecx,[vu_count]
    cmp byte [vu_drop],1
    je .count
    mov ecx,5
.count:
    cmp ebx,ecx
    jae .consumed
    mov [vu_focus],ebx
    cmp ebx,[vu_top]
    jae .bottom
    mov [vu_top],ebx
.bottom:
    mov eax,[vu_top]
    add eax,7
    cmp ebx,eax
    jb .draw
    sub ebx,6
    mov [vu_top],ebx
    jmp .draw
.space:
    cmp byte [vu_drop],0
    jne .close
    VUPTR edx,16
    mov byte [edx],50
    call vu_press
    jmp .consumed
.choose:
    mov eax,[vu_focus]
    add eax,60
    VUPTR edx,16
    mov [edx],al
    call vu_press
    jmp .consumed
.close:
    mov byte [vu_drop],0
    mov byte [vu_list_drag],0
.draw:
    VUCALL 36
    jmp .consumed
.exit:
    VUCALL 64
.consumed:
    popad
    stc
    ret
.pass:
    popad
    clc
    ret
vu_last_key db 0

vu_localize:
    cmp byte [ui_ru],0
    je .done
    push eax
    push edi
    mov edi,vu_translation
.next:
    mov eax,[edi]
    test eax,eax
    jz .return
    cmp esi,eax
    je .found
    add edi,8
    jmp .next
.found:
    mov esi,[edi+4]
.return:
    pop edi
    pop eax
.done:
    ret
vu_translation:
    dd vu_restart_question,vu_restart_question_ru
    dd vu_cancel_label,vu_cancel_label_ru
    dd vu_no_label,vu_no_label_ru
    dd vu_resolution,vu_resolution_ru
    dd vu_colors,vu_colors_ru
    dd vu_text_label,vu_text_label_ru
    dd vu_ui_label,vu_ui_label_ru
    dd vu_apply,vu_apply_ru
    dd vu_restart_label,vu_restart_label_ru
    dd vu_c0,vu_c0_ru
    dd vu_c1,vu_c1_ru
    dd vu_c2,vu_c2_ru
    dd vu_c3,vu_c3_ru
    dd vu_c4,vu_c4_ru
    dd vu_system,vu_system_ru
    dd vu_keep_label,vu_keep_label_ru
    dd vu_seconds_label,vu_seconds_label_ru
    dd vu_keep_button,vu_keep_button_ru
    dd vu_revert_button,vu_revert_button_ru
    dd 0,0
vu_resolution_ru db 0xd0,0xe0,0xe7,0xf0,0xe5,0xf8,0xe5,0xed,0xe8,0xe5,0
vu_colors_ru db 0xd6,0xe2,0xe5,0xf2,0xe0,0
vu_text_label_ru db 0xd0,0xe0,0xe7,0xec,0xe5,0xf0,0x20,0xe1,0xf3,0xea,0xe2,0
vu_ui_label_ru db 0xc8,0xed,0xf2,0xe5,0xf0,0xf4,0xe5,0xe9,0xf1,0
vu_apply_ru db 0xcf,0xf0,0xe8,0xec,0xe5,0xed,0xe8,0xf2,0xfc,0
vu_restart_label_ru db 0xcf,0xee,0xf1,0xeb,0xe5,0x20,0xef,0xe5,0xf0,0xe5,0xe7,0xe0,0xef,0xf3,0xf1,0xea,0xe0,0
vu_c0_ru db 0x32,0x20,0xf6,0xe2,0xe5,0xf2,0xe0,0
vu_c1_ru db 0x34,0x20,0xf6,0xe2,0xe5,0xf2,0xe0,0
vu_c2_ru db 0x31,0x36,0x20,0xf6,0xe2,0xe5,0xf2,0xee,0xe2,0
vu_c3_ru db 0x32,0x35,0x36,0x20,0xf6,0xe2,0xe5,0xf2,0xee,0xe2,0
vu_c4_ru db 0xcc,0xe8,0xeb,0xeb,0xe8,0xee,0xed,0xfb,0x20,0xf6,0xe2,0xe5,0xf2,0xee,0xe2,0
vu_system_ru db 0xd1,0xe8,0xf1,0xf2,0xe5,0xec,0xe0,0
vu_keep_label_ru db 0xd1,0xee,0xf5,0xf0,0xe0,0xed,0xe8,0xf2,0xfc,0x20,0xed,0xe0,0xf1,0xf2,0xf0,0xee,0xe9,0xea,0xe8,0x3f,0
vu_seconds_label_ru db 0x20,0xf1,0xe5,0xea,0xf3,0xed,0xe4,0x20,0xe4,0xee,0x20,0xe2,0xee,0xe7,0xe2,0xf0,0xe0,0xf2,0xe0,0x2e,0
vu_keep_button_ru db 0xd1,0xee,0xf5,0xf0,0xe0,0xed,0xe8,0xf2,0xfc,0
vu_revert_button_ru db 0xc2,0xe5,0xf0,0xed,0xf3,0xf2,0xfc,0

vu_scale_limits:
    pushad
    mov eax,[vu_width]
    imul eax,100
    xor edx,edx
    mov ecx,800
    div ecx
    mov ebx,eax
    mov eax,[vu_height]
    imul eax,100
    xor edx,edx
    mov ecx,600
    div ecx
    cmp eax,ebx
    cmova eax,ebx
    mov ecx,100
    cmp eax,ecx
    cmovb eax,ecx
    cmp [vu_ui],eax
    jbe .text
    mov [vu_ui],eax
.text:
    mov eax,[vu_ui]
    cmp [vu_text],eax
    jbe .done
    mov [vu_text],eax
.done:
    popad
    ret

; Scale the existing calculator grid to the selected native display size.
vu_calc_grid:
    pushad
    VUPTR eax,148
    mov eax,[eax]
    sub eax,32
    shr eax,2
    mov [vu_calc_dx],eax
    VUPTR eax,152
    mov eax,[eax]
    sub eax,180
    xor edx,edx
    mov ecx,5
    div ecx
    mov [vu_calc_dy],eax
    mov edi,0x2E4000
    mov ebp,18
.record:
    movzx eax,word [esi]
    sub eax,16
    imul eax,[vu_calc_dx]
    xor edx,edx
    mov ecx,84
    div ecx
    add eax,16
    mov [edi],ax
    movzx eax,word [esi+2]
    sub eax,164
    imul eax,[vu_calc_dy]
    xor edx,edx
    mov ecx,56
    div ecx
    add eax,164
    mov [edi+2],ax
    movzx eax,word [esi+4]
    add eax,8
    imul eax,[vu_calc_dx]
    xor edx,edx
    mov ecx,84
    div ecx
    sub eax,8
    mov [edi+4],ax
    movzx eax,word [esi+6]
    add eax,8
    imul eax,[vu_calc_dy]
    xor edx,edx
    mov ecx,56
    div ecx
    sub eax,8
    mov [edi+6],ax
    mov ax,[esi+8]
    mov [edi+8],ax
    add esi,10
    add edi,10
    dec ebp
    jnz .record
    popad
    ret
vu_calc_dx dd 192
vu_calc_dy dd 84

; Same thumb geometry and capture rules as the installer's time-zone list.
vu_list_thumb:
    VUPTR edx,160
    mov ebx,[edx]
    mov ecx,[vu_list_height]
    sub ecx,8
    sub ecx,ebx
    mov eax,[vu_top]
    imul eax,ecx
    xor edx,edx
    mov ebx,[vu_list_count]
    sub ebx,7
    div ebx
    add eax,[vu_list_y]
    add eax,4
    ret
vu_list_mouse:
    pushad
    mov [vu_list_button],ax
    cmp byte [vu_drop],0
    je .pass
    cmp dword [vu_list_count],7
    jbe .pass
    mov esi,[m_x]
    VUPTR edx,0
    sub esi,[edx]
    mov edi,[m_y]
    VUPTR edx,4
    sub edi,[edx]
    cmp byte [vu_list_drag],0
    jne .drag
    cmp esi,240
    jb .pass
    cmp esi,560
    jae .pass
    mov eax,edi
    sub eax,[vu_list_y]
    cmp eax,[vu_list_height]
    jae .pass
    VUPTR edx,156
    xor eax,eax
    xchg eax,[edx]
    test eax,eax
    jnz .wheel
    mov ax,[vu_list_button]
    test al,al
    jz .pass
    test ah,ah
    jnz .pass
    cmp esi,542
    jb .pass
    call vu_list_thumb
    mov ebx,edi
    sub ebx,eax
    VUPTR edx,160
    cmp ebx,[edx]
    jae .page
    mov [vu_list_grab],ebx
    mov byte [vu_list_drag],1
    jmp .consumed
.page:
    mov eax,-7
    cmp edi,[vu_list_y]
    jb .wheel
    call vu_list_thumb
    cmp edi,eax
    mov eax,-7
    jb .wheel
    mov eax,7
.wheel:
    add eax,[vu_top]
    jmp .clamp
.drag:
    mov ax,[vu_list_button]
    test al,al
    jnz .move
    mov byte [vu_list_drag],0
    jmp .consumed
.move:
    call vu_list_thumb
    mov eax,edi
    sub eax,[vu_list_grab]
    sub eax,[vu_list_y]
    sub eax,4
    xor edx,edx
    cmp eax,edx
    cmovl eax,edx
    cmp eax,ecx
    cmova eax,ecx
    mov ebx,[vu_list_count]
    sub ebx,7
    imul eax,ebx
    xor edx,edx
    div ecx
.clamp:
    xor edx,edx
    cmp eax,edx
    cmovl eax,edx
    mov ebx,[vu_list_count]
    sub ebx,7
    cmp eax,ebx
    cmova eax,ebx
    mov [vu_top],eax
    mov ebx,[vu_focus]
    cmp ebx,eax
    cmovb ebx,eax
    add eax,6
    cmp ebx,eax
    cmova ebx,eax
    mov [vu_focus],ebx
    VUCALL 136
    VUCALL 36
.consumed:
    VUPTR edx,108
    mov byte [edx],1
    VUPTR edx,104
    mov ax,[vu_list_button]
    mov [edx],al
    VUCALL 140
    popad
    stc
    ret
.pass:
    popad
    clc
    ret
vu_list_drag db 0
vu_list_grab dd 0
vu_list_button dw 0

%include "src/desktop/wallpaper_settings.asm"

vu_restart_question_ru db 0xcf,0xe5,0xf0,0xe5,0xe7,0xe0,0xe3,0xf0,0xf3,0xe7,0xe8,0xf2,0xfc,0x20,0xea,0xee,0xec,0xef,0xfc,0xfe,0xf2,0xe5,0xf0,0x3f,0

vu_cancel_label_ru db 0xce,0xf2,0xec,0xe5,0xed,0xe0,0

vu_no_label_ru db 0xcd,0xe5,0xf2,0
