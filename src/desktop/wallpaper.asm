; FloPaint PCF wallpapers. The expanded desktop is retained outside the image.
WP_PIXELS equ VID_WALLPAPER                 ; tagged RGB rows, outside Itge picture clipboard
WP_XMAP equ 0x2E3000                   ; follows reconstructed Russian dictionary

wp_pick:
    mov byte [dl_app], 4
    mov al, 2
    jmp dlg_open_in

; AL=logical disk, EDX=directory ID, ESI=exact filename. CF=failed.
wp_set_named:
    pushad
    mov [wp_candidate_disk], al
    mov [wp_candidate_parent], edx
    mov edi, wp_candidate_name
    mov ecx, 16
    rep movsb
    cmp byte [wp_candidate_name+15], 0
    jne .invalid
    cmp byte [render_ready], 0
    je .invalid
    push dword [cur_drive]
    push dword [cur_base]
    push dword [cur_size]
    push dword [cur_letter]
    push dword [fs_par]
    push dword [fs3_folder_id]
    cmp byte [wp_loading], 0
    jne .mount
    call wait_start
.mount:
    mov al, [wp_candidate_disk]
    call fs_setdisk
    jc .failed
    mov eax, [wp_candidate_parent]
    mov [fs3_folder_id], eax
    mov byte [fs_par], 0
    mov esi, wp_candidate_name
    call file_read
    jc .failed
    cmp eax, 16
    jb .failed
    cmp dword [DATA_BUF],'PCF1'
    je .format_ok
    cmp dword [DATA_BUF],'PCF2'
    jne .failed
    cmp dword [DATA_BUF+12],24
    jne .failed
.format_ok:
    mov ebx, [DATA_BUF+4]
    mov ecx, [DATA_BUF+8]
    test ebx, ebx
    jz .failed
    cmp ebx,1024
    ja .failed
    test ecx, ecx
    jz .failed
    cmp ecx,768
    ja .failed
    imul ecx,ebx
    cmp dword [DATA_BUF],'PCF2'
    je .rgb_size
    inc ecx
    shr ecx,1
    jmp .size_ready
.rgb_size:
    imul ecx,3
.size_ready:
    add ecx,16
    cmp eax, ecx
    jb .failed
    ; Validate fully before touching the previous wallpaper.
    mov [wp_width], ebx
    mov eax, [DATA_BUF+8]
    mov [wp_height], eax
    xor ebp,ebp
.map:
    mov eax,ebp
    mul dword [wp_width]
    div dword [VID_SW]
    mov [WP_XMAP+ebp*4],eax
    inc ebp
    cmp ebp,[VID_SW]
    jb .map
    xor ebp,ebp
.row:
    mov eax,ebp
    mul dword [wp_height]
    div dword [VID_SH]
    imul eax,[wp_width]
    mov esi,eax
    imul edi,ebp,VID_ROW
    add edi,WP_PIXELS
    xor ebx,ebx
.pixel:
    mov eax,[WP_XMAP+ebx*4]
    add eax,esi
    cmp dword [DATA_BUF],'PCF2'
    je .rgb
    mov edx,eax
    shr eax,1
    movzx eax,byte [DATA_BUF+16+eax]
    test dl,1
    jnz .low
    shr eax,4
.low:
    and eax,15
    or eax,VID_INDEX_FLAG
    jmp .store
.rgb:
    lea eax,[eax+eax*2]
    movzx edx,byte [DATA_BUF+18+eax]
    shl edx,16
    movzx eax,word [DATA_BUF+16+eax]
    or eax,edx
    or eax,VID_RGB_FLAG
.store:
    stosd
    inc ebx
    cmp ebx,[VID_SW]
    jb .pixel
    inc ebp
    cmp ebp,[VID_SH]
    jb .row
    mov al, [wp_candidate_disk]
    mov [wp_disk], al
    mov eax, [wp_candidate_parent]
    mov [wp_parent], eax
    mov esi, wp_candidate_name
    mov edi, wp_name
    mov ecx, 4
    rep movsd
    mov byte [wp_active], 1
    mov byte [render_desktop_valid], 0
    mov byte [wp_failed], 0
    jmp .restore
.failed:
    mov byte [wp_failed], 1
.restore:
    pop dword [fs3_folder_id]
    pop dword [fs_par]
    pop dword [cur_letter]
    pop dword [cur_size]
    pop dword [cur_base]
    pop dword [cur_drive]
    push dword [fs3_folder_id]
    push dword [fs_par]
    call fs_mount
    pop dword [fs_par]
    pop dword [fs3_folder_id]
    cmp byte [wp_loading], 0
    jne .restored
    call wait_end
.restored:
    cmp byte [wp_failed], 0
    jne .invalid
    cmp byte [wp_loading], 0
    jne .success
    call st_save
.success:
    popad
    clc
    ret
.invalid:
    popad
    stc
    ret

wp_apply:
    call wp_set_named
    jnc .draw
    mov al, 0x36
    call core_err_raise
.draw:
    jmp redraw

wp_reload:
    cmp byte [wp_active], 1
    jne .done
    mov byte [wp_active], 0
    mov byte [wp_loading], 1
    mov al, [wp_disk]
    mov edx, [wp_parent]
    mov esi, wp_name
    call wp_set_named
    mov byte [wp_loading], 0
.done:
    ret

wp_draw:
    call VIDUI_WALLDRAW
    cmp byte [wp_active], 1
    jne .done
    mov esi, WP_PIXELS
    mov eax,WP_PIXELS
    mov ebx,VID_ROW
    xor esi,esi
    xor edi,edi
    mov ecx,[VID_SW]
    mov edx,[VID_SH]
    call frame_copy
.done:
    ret

wp_desktop_hit:
    call hit
    test al,al
    jnz .no
    cmp byte [aw_hover],0
    jne .no
    cmp byte [fz_hown],0
    jne .no
    cmp byte [d2_ist],0
    jne .no
    cmp byte [tv_active],0
    jne .no
    cmp byte [com_active],0
    jne .no
    stc
    ret
.no:
    clc
    ret

wp_label db 'Set wallpaper',0
wp_browse_label db 'Wallpaper...',0
wp_active db 0
wp_disk db 0
wp_parent dd 0
wp_name times 16 db 0
wp_candidate_disk db 0
wp_candidate_parent dd 0
wp_candidate_name times 16 db 0
wp_width dd 0
wp_height dd 0
wp_loading db 0
wp_failed db 0

; Restore the retained background before repainting a desktop button.
; Erasing with white would leave a visible rectangle on custom wallpapers.
; EAX = top of the original 180x56 damage rectangle.
wp_button_back:
    pushad
    mov ebx,eax
    cmp byte [render_desktop_valid],0
    je .legacy
    mov edi,eax
    imul eax,VID_ROW
    add eax,RENDER_DESKTOP+40*4
    mov ebx,VID_ROW
    mov esi,40
    mov ecx,180
    mov edx,56
    call frame_copy
    popad
    ret
.legacy:
    mov dword [r_x],40
    mov [r_y],ebx
    mov dword [r_w],180
    mov dword [r_h],56
    mov dword [r_c],C_WHITE
    call fill_rect
    popad
    ret
