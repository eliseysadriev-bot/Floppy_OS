; FloPaint PCF wallpapers. The expanded desktop is retained outside the image.
WP_PIXELS equ 0xF20000                 ; through 0xF95300, above Itge picture clipboard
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
    cmp dword [DATA_BUF], 'PCF1'
    jne .failed
    mov ebx, [DATA_BUF+4]
    mov ecx, [DATA_BUF+8]
    test ebx, ebx
    jz .failed
    cmp ebx, 800
    ja .failed
    test ecx, ecx
    jz .failed
    cmp ecx, 600
    ja .failed
    imul ecx, ebx
    inc ecx
    shr ecx, 1
    add ecx, 16
    cmp eax, ecx
    jb .failed
    ; Validate fully before touching the previous wallpaper.
    mov [wp_width], ebx
    mov eax, [DATA_BUF+8]
    mov [wp_height], eax
    xor ebp, ebp
.map:
    mov eax, ebp
    mul dword [wp_width]
    mov ecx, 800
    div ecx
    mov [WP_XMAP+ebp*4], eax
    inc ebp
    cmp ebp, 800
    jb .map
    mov edi, WP_PIXELS
    xor ebp, ebp
.row:
    mov eax, ebp
    mul dword [wp_height]
    mov ecx, 600
    div ecx
    imul eax, [wp_width]
    mov esi, eax
    xor ebx, ebx
.pixel:
    mov eax, [WP_XMAP+ebx*4]
    add eax, esi
    mov edx, eax
    shr eax, 1
    mov al, [DATA_BUF+16+eax]
    test dl, 1
    jnz .low
    shr al, 4
.low:
    and al, 15
    stosb
    inc ebx
    cmp ebx, 800
    jb .pixel
    inc ebp
    cmp ebp, 600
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
    cmp byte [wp_active], 1
    jne .done
    mov esi, WP_PIXELS
    mov edi, RENDER_CANVAS
    mov ecx, 800*600/4
    rep movsd
.done:
    ret

wp_button:
    pushad
    mov al, 255
    mov dl, 19
    call ui_button_state
    xor eax, eax
    call st_rowy
    mov ebx, eax
    mov eax, 240
    mov ecx, 224
    mov edx, 36
    mov esi, wp_browse_label
    call wbtn
    popad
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
