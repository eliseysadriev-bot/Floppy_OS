; Wallpaper controls share native Settings drawing and pointer capture.
; SETG+192 is independent of the legacy WALL image descriptor and VIEW.
wu_init:
    pushad
    cmp dword [ebx+192],'WPA1'
    jne .done
    cmp byte [ebx+196],2
    ja .done
    cmp byte [ebx+197],4
    ja .done
    mov al,[ebx+196]
    mov [wu_style],al
    mov al,[ebx+197]
    mov [wu_color],al
    mov byte [wu_configured],1
.done:
    popad
    ret
wu_save:
    pushad
    mov dword [edi+192],'WPA1'
    mov al,[wu_style]
    mov [edi+196],al
    mov al,[wu_color]
    mov [edi+197],al
    popad
    ret

; Five tabs fit the original 584-pixel window. No smaller font.
wu_tabs:
    test eax,eax
    jnz .hit
    pushad
    xor ebp,ebp
.draw:
    movzx eax,word [wu_tabs_x+ebp*2]
    movzx ecx,word [wu_tabs_w+ebp*2]
    mov ebx,88
    mov edx,36
    mov esi,[wu_tabs_en+ebp*4]
    cmp byte [ui_ru],0
    je .label
    mov esi,[wu_tabs_ru+ebp*4]
.label:
    xor edi,edi
    VUPTR esi,20
    ; EBP is preserved by native wbtn.
    movzx edi,byte [esi]
    cmp edi,ebp
    sete al
    movzx edi,al
    movzx eax,word [wu_tabs_x+ebp*2]
    mov esi,[wu_tabs_en+ebp*4]
    cmp byte [ui_ru],0
    je .button
    mov esi,[wu_tabs_ru+ebp*4]
.button:
    VUCALL 32
    inc ebp
    cmp ebp,5
    jb .draw
    popad
    ret
.hit:
    xor ebx,ebx
.next:
    movzx eax,word [wu_tabs_x+ebx*2]
    cmp esi,eax
    jb .inside
    movzx ecx,word [wu_tabs_w+ebx*2]
    add eax,ecx
    cmp esi,eax
    jb .found
    inc ebx
    cmp ebx,5
    jb .next
.inside:
    mov al,247
    ret
.found:
    inc ebx
    VUPTR eax,16
    mov [eax],bl
    mov al,255
    ret

wu_draw:
    pushad
    mov esi,wu_presets
    call wu_localize
    mov eax,16
    mov ebx,136
    VUCALL 28
    xor ebp,ebp
.preset:
    imul eax,ebp,184
    add eax,16
    mov ebx,178
    mov ecx,168
    mov edx,64
    mov esi,[wu_presets_en+ebp*4]
    cmp byte [ui_ru],0
    je .name
    mov esi,[wu_preset_names_ru+ebp*4]
.name:
    mov edi,ebp
    add edi,80
    call wu_button
    inc ebp
    cmp ebp,3
    jb .preset
    mov esi,wu_color_label
    call wu_localize
    mov eax,16
    mov ebx,258
    VUCALL 28
    call wu_slider
    mov eax,16
    mov ebx,354
    mov ecx,256
    mov edx,36
    mov esi,wu_browse
    call wu_localize
    mov edi,84
    call wu_button
    mov esi,wu_builtin
    VUPTR eax,180
    cmp byte [eax],1
    jne .source
    ; wp_name follows wp_active, wp_disk and wp_parent.
    lea esi,[eax+6]
    jmp .source_ready
.source:
    call wu_localize
.source_ready:
    mov eax,16
    mov ebx,402
    VUCALL 28
    popad
    ret

wu_button:
    pushad
    mov [wu_button_id],edi
    xor edi,edi
    mov al,[wu_down]
    cmp al,[wu_button_id]
    jne .draw
    cmp al,[wu_hover]
    jne .draw
    inc edi
.draw:
    mov eax,[esp+28]
    VUCALL 32
    popad
    ret

wu_slider:
    pushad
    ; Same 4-pixel track and 10x24 handle as FloPaint / View.
    mov eax,24
    mov ebx,310
    mov ecx,500
    mov edx,4
    mov dword [r_c],C_BLACK
    VUCALL 24
    xor ebp,ebp
.band:
    mov eax,[wu_palette+ebp*4]
    mov [r_c],eax
    imul eax,ebp,100
    add eax,24
    mov ebx,310
    mov ecx,100
    mov edx,4
    VUCALL 24
    inc ebp
    cmp ebp,5
    jb .band
    movzx eax,byte [wu_color]
    imul eax,100
    add eax,69
    mov ebx,300
    call vu_slider_handle
    popad
    ret

wu_hit:
    mov al,247
    cmp edi,178
    jb .done
    cmp edi,242
    jae .slider
    cmp esi,16
    jb .done
    mov eax,esi
    sub eax,16
    xor edx,edx
    mov ecx,184
    div ecx
    cmp eax,3
    jae .inside
    cmp edx,168
    jae .inside
    add eax,80
    jmp .sub
.slider:
    cmp edi,300
    jb .done
    cmp edi,324
    jae .browse
    cmp esi,24
    jb .done
    cmp esi,528
    jae .done
    mov al,83
    jmp .sub
.browse:
    cmp edi,354
    jb .done
    cmp edi,390
    jae .done
    cmp esi,16
    jb .done
    cmp esi,272
    jae .done
    mov al,84
.sub:
    VUPTR edx,16
    mov [edx],al
    mov al,255
    ret
.inside:
    mov al,247
.done:
    ret
wu_press:
    ret                         ; captured by wu_mouse, including release animation

wu_localize:
    cmp byte [ui_ru],0
    je .done
    push eax
    mov eax,wu_strings
.next:
    cmp dword [eax],0
    je .return
    cmp esi,[eax]
    je .found
    add eax,8
    jmp .next
.found:
    mov esi,[eax+4]
.return:
    pop eax
.done:
    ret

wu_overlay:
    cmp byte [wu_menu],0
    je .done
    pushad
    mov eax,[wu_menu_x]
    mov [r_x],eax
    mov ebx,[wu_menu_y]
    mov [r_y],ebx
    mov dword [r_w],200
    mov dword [r_h],44
    mov dword [r_c],C_BLACK
    add dword [r_x],6
    add dword [r_y],6
    call fill_rect
    sub dword [r_x],6
    sub dword [r_y],6
    call fill_rect
    inc dword [r_x]
    inc dword [r_y]
    sub dword [r_w],2
    sub dword [r_h],2
    mov dword [r_c],C_WHITE
    cmp byte [wu_down],85
    jne .fill
    cmp byte [wu_hover],85
    jne .fill
    mov dword [r_c],C_BLACK
.fill:
    call fill_rect
    mov dword [r_c],C_BLACK
    cmp byte [wu_down],85
    jne .text
    cmp byte [wu_hover],85
    jne .text
    mov dword [r_c],C_WHITE
.text:
    add eax,12
    add ebx,6
    mov [t_x],eax
    mov [t_y],ebx
    mov esi,wu_wallpaper
    call wu_localize
    call draw_big
    popad
.done:
    ret
wu_menu_hit:
    xor eax,eax
    mov ecx,[m_x]
    sub ecx,[wu_menu_x]
    cmp ecx,200
    jae .done
    mov ecx,[m_y]
    sub ecx,[wu_menu_y]
    cmp ecx,44
    jae .done
    mov al,85
.done:
    ret

wu_mouse:
    pushad
    VUPTR edx,100
    mov al,[edx]
    mov ah,[wu_old]
    mov [wu_old],al
    mov [wu_edges],ax
    cmp byte [vu_trial],0
    jne .pass
    cmp byte [wu_menu],0
    jne .menu
    ; Only a fresh right click on uncovered desktop opens its context menu.
    test al,2
    jz .settings
    test ah,2
    jnz .settings
    VUCALL 188
    jnc .settings
    mov eax,[m_x]
    mov ecx,[VID_SW]
    sub ecx,208
    cmp eax,ecx
    cmova eax,ecx
    mov [wu_menu_x],eax
    mov eax,[m_y]
    mov ecx,[VID_SH]
    sub ecx,52
    cmp eax,ecx
    cmova eax,ecx
    mov [wu_menu_y],eax
    mov byte [wu_menu],1
    mov byte [wu_down],0
    call wu_menu_hit
    mov [wu_hover],al
    jmp .draw
.menu:
    call wu_menu_hit
    mov [wu_hit_id],al
    jmp .handle
.settings:
    cmp byte [wu_down],83
    je .drag
    VUPTR edx,112
    cmp byte [edx],0
    je .pass
    VUPTR edx,20
    cmp byte [edx],4
    jne .pass
    VUCALL 96
    cmp al,2
    jne .pass
    cmp byte [sv_who],0
    jne .pass
    VUPTR edx,116
    cmp byte [edx],0
    jne .pass
    VUPTR edx,120
    cmp byte [edx],0
    jne .pass
    mov esi,[m_x]
    VUPTR edx,0
    sub esi,[edx]
    mov edi,[m_y]
    VUPTR edx,4
    sub edi,[edx]
    call wu_hit
    xor ebx,ebx
    cmp al,255
    jne .have_hit
    VUPTR edx,16
    mov bl,[edx]
.have_hit:
    mov [wu_hit_id],bl
    test bl,bl
    jnz .handle
    cmp byte [wu_down],0
    je .pass
.handle:
    mov al,[wu_hit_id]
    mov ah,[wu_hover]
    mov [wu_hover],al
    VUPTR edx,108
    mov byte [edx],0
    test al,al
    jz .edge
    mov byte [edx],1
.edge:
    mov bx,[wu_edges]
    test bl,1
    jz .release
    test bh,1
    jnz .held
    mov [wu_down],al
    cmp al,83
    je .drag
    test al,al
    jnz .draw
    mov byte [wu_menu],0
    jmp .draw
.held:
    cmp byte [wu_down],0
    je .consumed
    cmp al,ah
    jne .draw
    jmp .consumed
.release:
    test bh,1
    jz .consumed
    mov bl,[wu_down]
    mov byte [wu_down],0
    cmp al,bl
    jne .draw
    cmp al,85
    je .open
    cmp al,84
    je .browse
    cmp al,80
    jb .draw
    cmp al,82
    ja .draw
    sub al,80
    mov [wu_style],al
    mov byte [wu_color],3
    cmp al,1
    jne .preset_color
    mov byte [wu_color],4
.preset_color:
    mov byte [wu_configured],1
    VUPTR edx,180
    mov byte [edx],0
    call wu_changed
    jmp .draw
.open:
    mov byte [wu_menu],0
    VUPTR edx,20
    mov byte [edx],4
    VUCALL 172
    jmp .consumed
.browse:
    VUCALL 176
    jmp .consumed
.drag:
    VUCALL 136
    VUPTR edx,108
    mov byte [edx],1
    VUPTR edx,104
    mov al,[wu_edges]
    and al,1
    mov [edx],al
    test al,al
    jz .drag_end
    mov eax,[m_x]
    VUPTR edx,0
    sub eax,[edx]
    sub eax,24
    xor ecx,ecx
    cmp eax,ecx
    cmovl eax,ecx
    mov ecx,503
    cmp eax,ecx
    cmovg eax,ecx
    xor edx,edx
    mov ecx,101
    div ecx
    cmp al,[wu_color]
    je .drag_done
    mov [wu_color],al
    mov byte [wu_configured],1
    VUPTR edx,184
    mov byte [edx],0
    VUCALL 36
.drag_done:
    VUCALL 140
    jmp .consumed
.drag_end:
    mov byte [wu_down],0
    VUCALL 44
    VUCALL 140
    jmp .consumed
.draw:
    VUCALL 136
    VUCALL 36
    VUCALL 140
.consumed:
    VUPTR edx,104
    mov al,[wu_edges]
    and al,1
    mov [edx],al
    mov [vu_settings_old],al
    popad
    stc
    ret
.pass:
    popad
    clc
    ret
wu_changed:
    VUPTR edx,184
    mov byte [edx],0
    VUCALL 44
    ret

; Built-ins are native pixel drawings, cached with the desktop by the host.
; Custom PCF images are drawn afterward and never recolored.
wu_background:
    cmp byte [wu_configured],0
    je .done
    VUPTR eax,180
    cmp byte [eax],1
    je .done
    pushad
    movzx eax,byte [wu_color]
    mov eax,[wu_palette+eax*4]
    mov [wu_ink],eax
    cmp byte [wu_style],0
    jne .picture
    ; Recolor only the stripe surround; preserve the white work area/frame.
    xor ebp,ebp
.stripe:
    mov [r_x],ebp
    mov dword [r_w],2
    mov dword [r_y],0
    mov dword [r_h],16
    mov eax,[wu_ink]
    mov [r_c],eax
    call fill_rect
    mov eax,[VID_SH]
    sub eax,30
    mov [r_y],eax
    mov dword [r_h],30
    call fill_rect
    cmp ebp,16
    jb .side
    mov eax,[VID_SW]
    sub eax,36
    cmp ebp,eax
    jb .next
.side:
    mov dword [r_y],16
    mov eax,[VID_SH]
    sub eax,46
    mov [r_h],eax
    call fill_rect
.next:
    add ebp,4
    cmp ebp,[VID_SW]
    jb .stripe
    jmp .return
.picture:
    mov dword [r_x],20
    mov dword [r_y],20
    mov eax,[VID_SW]
    sub eax,60
    mov [r_w],eax
    mov eax,[VID_SH]
    sub eax,56
    mov [r_h],eax
    mov eax,[wu_ink]
    mov [r_c],eax
    call fill_rect
    mov dword [wu_art_y],32
.tile_row:
    mov dword [wu_art_x],32
.tile_col:
    cmp byte [wu_style],2
    je .logo
    mov eax,[wu_art_x]
    shr eax,7
    mov ebx,[wu_art_y]
    shr ebx,7
    xor eax,ebx
    test al,1
    jz .circle
    mov eax,[wu_art_x]
    mov ebx,[wu_art_y]
    mov ecx,64
    mov edx,64
    mov dword [r_c],1
    call wu_art_box
    jmp .tile_next
.circle:
    mov ebp,-31
.circle_row:
    mov eax,31
.find_edge:
    mov ebx,eax
    imul ebx,eax
    mov ecx,ebp
    imul ecx,ebp
    add ebx,ecx
    cmp ebx,31*31
    jbe .circle_span
    dec eax
    jmp .find_edge
.circle_span:
    lea ecx,[eax*2+1]
    neg eax
    add eax,[wu_art_x]
    add eax,31
    mov ebx,[wu_art_y]
    add ebx,31
    add ebx,ebp
    mov edx,1
    mov dword [r_c],1
    call wu_art_box
    inc ebp
    cmp ebp,31
    jle .circle_row
    jmp .tile_next
.logo:
    VUPTR esi,192
    xor ebp,ebp
.logo_row:
    xor ebx,ebx
.logo_col:
    mov eax,ebp
    shl eax,5
    add eax,ebx
    movzx eax,byte [esi+eax]
    mov edx,0
    cmp al,'B'
    jne .not_blue
    mov edx,1
.not_blue:
    cmp al,'G'
    jne .not_gray
    mov edx,7
.not_gray:
    cmp al,'W'
    jne .logo_pixel
    mov edx,15
.logo_pixel:
    mov [r_c],edx
    lea eax,[ebx*2]
    add eax,[wu_art_x]
    mov [r_x],eax
    lea eax,[ebp*2]
    add eax,[wu_art_y]
    mov [r_y],eax
    mov dword [r_w],2
    mov dword [r_h],2
    call fill_rect
    inc ebx
    cmp ebx,32
    jb .logo_col
    inc ebp
    cmp ebp,32
    jb .logo_row
.tile_next:
    add dword [wu_art_x],128
    mov eax,[wu_art_x]
    add eax,104
    cmp eax,[VID_SW]
    jb .tile_col
    add dword [wu_art_y],128
    mov eax,[wu_art_y]
    add eax,100
    cmp eax,[VID_SH]
    jb .tile_row
.return:
    popad
.done:
    ret
wu_art_box:
    mov [r_x],eax
    mov [r_y],ebx
    mov [r_w],ecx
    mov [r_h],edx
    jmp fill_rect

wu_tabs_x dw 16,112,200,320,408
wu_tabs_w dw 88,80,112,80,160
wu_tabs_en dd wu_theme,wu_date,wu_region,wu_view,wu_wallpaper
wu_tabs_ru dd wu_theme_ru,wu_date_ru,wu_region_ru,wu_view_ru,wu_wallpaper_ru
wu_presets_en dd wu_stripes,wu_grid,wu_floppy
wu_preset_names_ru dd wu_stripes_ru,wu_grid_ru,wu_floppy_ru
wu_theme db 'Theme',0
wu_date db 'Date',0
wu_region db 'Region',0
wu_view db 'View',0
wu_wallpaper db 'Wallpaper',0
wu_presets db 'Built-in wallpapers',0
wu_color_label db 'Background color',0
wu_browse db 'Choose picture',0
wu_builtin db 'Built-in background',0
wu_stripes db 'Stripes',0
wu_grid db 'Shapes',0
wu_floppy db 'Logo',0
wu_strings:
    dd wu_wallpaper,wu_wallpaper_ru,wu_presets,wu_presets_ru
    dd wu_color_label,wu_color_label_ru,wu_browse,wu_browse_ru,wu_builtin,wu_builtin_ru
    dd 0,0
wu_palette dd C_BLACK,C_WHITE,7,1,0x0140CFCF
wu_style db 0
wu_color db 3
wu_configured db 0
wu_menu db 0
wu_old db 0
wu_down db 0
wu_hover db 0
wu_hit_id db 0
wu_edges dw 0
wu_button_id dd 0
wu_menu_x dd 0
wu_menu_y dd 0
wu_art_x dd 0
wu_art_y dd 0
wu_ink dd 1
wu_theme_ru db 0xd2,0xe5,0xec,0xe0,0
wu_date_ru db 0xc4,0xe0,0xf2,0xe0,0
wu_region_ru db 0xd0,0xe5,0xe3,0xe8,0xee,0xed,0
wu_view_ru db 0xc2,0xe8,0xe4,0
wu_wallpaper_ru db 0xce,0xe1,0xee,0xe8,0
wu_presets_ru db 0xc3,0xee,0xf2,0xee,0xe2,0xfb,0xe5,0x20,0xee,0xe1,0xee,0xe8,0
wu_color_label_ru db 0xd6,0xe2,0xe5,0xf2,0x20,0xf4,0xee,0xed,0xe0,0
wu_browse_ru db 0xc2,0xfb,0xe1,0xf0,0xe0,0xf2,0xfc,0x20,0xf0,0xe8,0xf1,0xf3,0xed,0xee,0xea,0
wu_builtin_ru db 0xc2,0xf1,0xf2,0xf0,0xee,0xe5,0xed,0xed,0xfb,0xe9,0x20,0xf4,0xee,0xed,0
wu_stripes_ru db 0xcf,0xee,0xeb,0xee,0xf1,0xfb,0
wu_grid_ru db 0xd4,0xe8,0xe3,0xf3,0xf0,0xfb,0
wu_floppy_ru db 0xcb,0xee,0xe3,0xee,0xf2,0xe8,0xef,0
