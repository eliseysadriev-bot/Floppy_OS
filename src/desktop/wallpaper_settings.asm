; Wallpaper controls share native Settings drawing and pointer capture.
; SETG+192 is independent of the legacy WALL image descriptor and VIEW.
wu_init:
    pushad
    cmp byte [ebx+196],2
    ja .done
    cmp dword [ebx+192],'WPA2'
    jne .legacy
    mov eax,[ebx+200]
    mov edx,eax
    shr edx,24
    cmp edx,1
    jne .done
    jmp .load
.legacy:
    cmp dword [ebx+192],'WPA1'
    jne .done
    movzx eax,byte [ebx+197]
    cmp eax,4
    ja .done
    mov eax,[wu_legacy+eax*4]
    call VID_COLOR
    or eax,VID_RGB_FLAG
.load:
    mov [wu_color],eax
    mov al,[ebx+196]
    mov [wu_style],al
    mov byte [wu_configured],1
.done:
    popad
    ret
wu_save:
    pushad
    mov dword [edi+192],'WPA2'
    mov al,[wu_style]
    mov [edi+196],al
    mov eax,[wu_color]
    mov [edi+200],eax
    popad
    ret

; The wallpaper picker needs the same sixteen native colors as the editors.
wu_palette_needed:
    movzx eax,byte [wu_configured]
    VUPTR edx,112
    cmp byte [edx],0
    je .done
    VUPTR edx,20
    cmp byte [edx],4
    jne .done
    mov eax,1
.done:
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
    mov ebx,364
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
    call wu_picker_sync
    ; Rainbow preview uses FloPaint's black frame and two-pixel inset.
    mov eax,24
    mov ebx,292
    mov ecx,504
    mov edx,24
    mov dword [r_c],C_BLACK
    VUCALL 24
    xor ebp,ebp
.band:
    mov eax,ebp
    call wu_picker_color
    mov [r_c],eax
    lea eax,[ebp+26]
    mov ebx,294
    mov ecx,1
    mov edx,20
    VUCALL 24
    inc ebp
    cmp ebp,500
    jb .band
    ; Exact FloPaint size-slider geometry: four-pixel track, 10x24 handle.
    mov eax,26
    mov ebx,338
    mov ecx,500
    mov edx,4
    mov dword [r_c],C_BLACK
    VUCALL 24
    mov eax,[wu_pick_pos]
    sub eax,5
    xor edx,edx
    cmp eax,edx
    cmovl eax,edx
    mov edx,490
    cmp eax,edx
    cmovg eax,edx
    add eax,26
    mov ebx,328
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
    cmp edi,292
    jb .done
    cmp edi,352
    jae .browse
    cmp esi,24
    jb .done
    cmp esi,528
    jae .done
    mov al,83
    jmp .sub
.browse:
    cmp edi,364
    jb .done
    cmp edi,400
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
    mov dword [wu_color],0x012828FF
    cmp al,2
    jne .not_logo_color
    mov dword [wu_color],0x01FFFFFF
.not_logo_color:
    cmp al,1
    jne .preset_color
    mov dword [wu_color],0x0140CFCF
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
    sub eax,26
    xor ecx,ecx
    cmp eax,ecx
    cmovl eax,ecx
    mov ecx,499
    cmp eax,ecx
    cmovg eax,ecx
    call wu_picker_color
    call VID_COLOR
    or eax,VID_RGB_FLAG
    cmp eax,[wu_color]
    je .drag_done
    mov [wu_color],eax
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
; Paint the complete base BEFORE the native clipped frame/shadow.
; CF=1 means the native default background is replaced; CF=0 uses it.
wu_background_base:
    cmp byte [wu_configured],0
    je .pass
    cmp byte [wu_style],0
    jne .pass
    VUPTR eax,180
    cmp byte [eax],1
    je .pass
    pushad
    call wu_resolve_ink
    ; Resolve BOTH bands independently of themed DAC entries 1 and 3.
    and eax,0xFFFFFF
    mov edx,eax
    shr edx,1
    and edx,0x7F7F7F
    mov ecx,eax
    shr ecx,16
    imul ecx,77
    mov ebx,eax
    shr ebx,8
    and ebx,255
    imul ebx,150
    add ecx,ebx
    and eax,255
    imul eax,29
    add ecx,eax
    cmp ecx,32768
    jae .shade_ready
    add edx,0x808080
.shade_ready:
    mov eax,edx
    or eax,VID_RGB_FLAG
    call VID_COLOR
    or eax,VID_RGB_FLAG
    cmp eax,[wu_ink]
    jne .contrast_ready
    mov eax,[wu_ink]
    xor eax,0xFFFFFF
    call VID_COLOR
    or eax,VID_RGB_FLAG
.contrast_ready:
    mov [wu_shade],eax
    mov [r_c],eax
    xor eax,eax
    xor ebx,ebx
    mov ecx,[VID_DRAW_W]
    mov edx,[VID_DRAW_H]
    call wu_art_box
    xor ebp,ebp
.stripe:
    mov [r_x],ebp
    mov dword [r_w],2
    mov dword [r_y],0
    mov eax,[VID_DRAW_H]
    mov [r_h],eax
    mov eax,[wu_ink]
    mov [r_c],eax
    call fill_rect
    add ebp,4
    cmp ebp,[VID_DRAW_W]
    jb .stripe
    popad
    stc
    ret
.pass:
    clc
    ret

wu_resolve_ink:
    mov eax,[wu_color]
    call VID_COLOR
    or eax,VID_RGB_FLAG
    mov [wu_ink],eax
    ret

; Picture presets remain inside the native desktop frame. Custom PCF images
; keep the existing full-image path; neither is recolored by base stripes.
wu_background:
    cmp byte [wu_configured],0
    je .done
    VUPTR eax,180
    cmp byte [eax],1
    je .done
    cmp byte [wu_style],0
    je .done
    pushad
    call wu_resolve_ink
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
wu_legacy dd VID_INDEX_FLAG,VID_INDEX_FLAG+15,VID_INDEX_FLAG+7,VID_INDEX_FLAG+1,0x0140CFCF
wu_style db 0
wu_color dd 0x012828FF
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
wu_ink dd 0x012828FF
wu_shade dd 0
wu_pick_pos dd 0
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

; A single rainbow control. Indexed modes expose every configured entry;
; truecolor uses the same grayscale/hue interpolation as FloPaint, as RGB.
; EAX = column 0..499, returns renderer color; preserve other registers.
wu_picker_color:
    push ebx
    push ecx
    push edx
    mov ebx,[VID_COLORS]
    cmp ebx,4
    jae .continuous
    mov ecx,[wu_counts+ebx*4]
    imul eax,ecx
    xor edx,edx
    mov ecx,500
    div ecx
    mov ecx,[wu_tables+ebx*4]
    movzx eax,byte [ecx+eax]
    or eax,VID_INDEX_FLAG
    jmp .return
.continuous:
    cmp eax,44
    jae .hue
    imul eax,255
    xor edx,edx
    mov ecx,43
    div ecx
    imul eax,0x010101
    jmp .literal
.hue:
    sub eax,44
    imul eax,1535
    xor edx,edx
    mov ecx,455
    div ecx
    mov edx,eax
    and edx,255
    shr eax,8
    cmp eax,0
    je .red
    cmp eax,1
    je .yellow
    cmp eax,2
    je .green
    cmp eax,3
    je .cyan
    cmp eax,4
    je .blue
    mov eax,255
    sub eax,edx
    or eax,0xFF0000
    jmp .literal
.red:
    shl edx,8
    lea eax,[edx+0xFF0000]
    jmp .literal
.yellow:
    mov eax,255
    sub eax,edx
    shl eax,16
    or eax,0xFF00
    jmp .literal
.green:
    lea eax,[edx+0xFF00]
    jmp .literal
.cyan:
    mov eax,255
    sub eax,edx
    shl eax,8
    or eax,255
    jmp .literal
.blue:
    shl edx,16
    lea eax,[edx+255]
.literal:
    or eax,VID_RGB_FLAG
.return:
    pop edx
    pop ecx
    pop ebx
    ret

; Center the handle in the nearest visible band without replacing saved RGB.
wu_picker_sync:
    pushad
    mov eax,[wu_color]
    call VID_COLOR
    and eax,0xFFFFFF
    mov [wu_pick_rgb],eax
    mov dword [wu_pick_best],0x7FFFFFFF
    mov dword [wu_pick_prev],-1
    xor ebp,ebp
.row:
    mov eax,ebp
    call wu_picker_color
    call VID_COLOR
    and eax,0xFFFFFF
    cmp eax,[wu_pick_prev]
    jne .candidate
    cmp eax,[wu_pick_best_rgb]
    jne .next
    mov edx,[wu_pick_end]
    inc edx
    cmp edx,ebp
    jne .next
    mov [wu_pick_end],ebp
    jmp .next
.candidate:
    mov [wu_pick_prev],eax
    mov [wu_pick_candidate],eax
    mov ebx,eax
    mov edx,[wu_pick_rgb]
    and eax,255
    and edx,255
    sub eax,edx
    imul eax,eax
    mov edi,eax
    mov eax,ebx
    shr eax,8
    and eax,255
    mov edx,[wu_pick_rgb]
    shr edx,8
    and edx,255
    sub eax,edx
    imul eax,eax
    add edi,eax
    shr ebx,16
    mov eax,[wu_pick_rgb]
    shr eax,16
    sub eax,ebx
    imul eax,eax
    add edi,eax
    cmp edi,[wu_pick_best]
    jae .next
    mov [wu_pick_best],edi
    mov eax,[wu_pick_candidate]
    mov [wu_pick_best_rgb],eax
    mov [wu_pick_start],ebp
    mov [wu_pick_end],ebp
.next:
    inc ebp
    cmp ebp,500
    jb .row
    mov eax,[wu_pick_start]
    add eax,[wu_pick_end]
    shr eax,1
    mov [wu_pick_pos],eax
    popad
    ret
wu_counts dd 2,4,16,256
wu_tables dd wu_colors2,wu_colors4,wu_colors16,wu_colors256
wu_colors2 db 0,15
wu_colors4 db 0,1,7,15
wu_colors16 db 0,8,7,15,4,12,6,14,2,10,3,11,1,9,5,13
wu_pick_rgb dd 0
wu_pick_best dd 0
wu_pick_prev dd 0
wu_pick_best_rgb dd 0
wu_pick_candidate dd 0
wu_pick_start dd 0
wu_pick_end dd 0
wu_colors256:
    db 0,16,232,233,234,235,236,59,237,238,239,8,240,241,102,242
    db 243,244,245,145,246,247,7,248,249,250,188,251,252,253,254,15
    db 231,255,52,88,124,4,160,196,203,167,12,131,210,95,174,217
    db 138,181,224,202,166,209,216,130,173,208,180,94,6,172,215,137
    db 223,214,179,136,222,178,221,220,58,100,142,184,226,227,185,14
    db 143,228,101,186,229,144,187,230,190,148,191,106,192,149,154,64
    db 112,155,107,150,193,118,70,113,156,76,119,82,22,28,34,2
    db 40,46,83,77,10,71,120,65,114,157,108,151,194,47,41,84
    db 121,35,78,48,29,42,85,72,115,158,49,79,36,122,43,86
    db 50,23,30,37,3,44,51,87,80,11,73,123,66,116,159,109
    db 152,195,45,38,81,31,74,117,39,24,32,75,67,110,153,33
    db 25,68,111,26,69,27,17,18,19,20,21,1,63,62,9,61
    db 105,60,104,147,103,146,189,57,56,99,55,98,141,93,54,92
    db 135,97,140,183,129,91,134,177,128,171,165,53,90,127,5,164
    db 201,207,170,13,133,213,96,176,219,139,182,225,200,163,206,126
    db 169,212,199,89,162,205,132,218,175,198,125,168,211,204,161,197
