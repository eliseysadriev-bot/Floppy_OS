; Desktop power controls and modal action selector.
PW_WIDTH         equ 272
PW_HEIGHT        equ 200
PW_TOP           equ 47
PW_ROW_HEIGHT    equ 34
PW_BUTTON_Y      equ 154
PW_BUTTON_X      equ 16
PW_BUTTON_W      equ 110
PW_BUTTON_H      equ 36
PW_CANCEL_X      equ PW_WIDTH - PW_BUTTON_X - PW_BUTTON_W
PW_HIT_OK        equ 180
PW_HIT_CANCEL    equ 181
PW_HIT_REBOOT    equ 182
PW_HIT_SHUTDOWN  equ 183
PW_HIT_HIBERNATE equ 184
PW_REBOOT        equ 0
PW_HIBERNATION   equ 1
PW_SHUTDOWN      equ 2

power_ask:
    mov byte [pw_open], 1
    mov byte [pw_selected], PW_SHUTDOWN
    mov byte [pw_down], 0
    mov eax,[VID_SW]
    sub eax,PW_WIDTH
    shr eax,1
    mov [pw_x],eax
    mov eax,[VID_SH]
    sub eax,PW_HEIGHT
    shr eax,1
    mov [pw_y],eax
    jmp redraw

power_button_draw:
    pushad
    mov eax,228
    call wp_button_back
    cmp byte [pressed], 4
    je .pressed
    CRECT 24, 118, 106, 140, C_BLACK, 2, 1, 1, 2
    CRECT 22, 116, 104, 138, C_BLACK, 2, 1, 1, 2
    CRECT 23, 117, 103, 137, C_WHITE, 1, 0, 0, 1
    mov esi, pw_title
    call strlen
    imul ecx,[VID_GLYPH_W]
    shr ecx,1
    mov eax, 126
    sub eax, ecx
    mov [t_x], eax
    mov dword [t_y], 238
    mov dword [r_c], C_BLACK
    call draw_big
    jmp .done
.pressed:
    CRECT 24, 118, 106, 140, C_BLACK, 2, 1, 1, 2
    mov esi, pw_title
    call strlen
    imul ecx,[VID_GLYPH_W]
    shr ecx,1
    mov eax, 130
    sub eax, ecx
    mov [t_x], eax
    mov dword [t_y], 242
    mov dword [r_c], C_WHITE
    call draw_big
.done:
    popad
    ret

; Clear alternating pixels in the four VGA planes to darken the desktop.
; The modal is drawn afterward with the ordinary palette.
power_dialog_backdrop:
    cmp byte [render_ready], 0
    je .vga
    pushad
    xor ebx, ebx
.row_ram:
    imul edi, ebx, VID_ROW
    add edi, RENDER_CANVAS
    mov eax, ebx
    and eax, 1
    lea edi,[edi+eax*4]
    mov ecx,[VID_DRAW_W]
    shr ecx,1
.darken:
    mov dword [edi], VID_INDEX_FLAG
    add edi, 8
    loop .darken
    inc ebx
    cmp ebx, [VID_DRAW_H]
    jb .row_ram
    mov dword [r_x], 0
    mov dword [r_y], 0
    push dword [VID_SW]
    pop dword [r_w]
    push dword [VID_SH]
    pop dword [r_h]
    call render_mark
    popad
    ret
.vga:
    pushad
    mov dx, 0x3C4
    mov ax, 0x0F02
    out dx, ax
    mov dx, 0x3CE
    mov ax, 0x0005
    out dx, ax
    mov ax, 0x0003
    out dx, ax
    mov ax, 0x0000
    out dx, ax
    mov ax, 0x0F01
    out dx, ax
    mov edi, VGA
    mov ebx, [VID_DRAW_H]
    mov ah, 0xAA
    mov al, 8
.row:
    out dx, ax
    mov ecx, 100
.pixel_byte:
    mov al, [edi]
    mov [edi], al
    inc edi
    loop .pixel_byte
    xor ah, 0xFF
    mov al, 8
    dec ebx
    jnz .row
    mov ax, 0xFF08
    out dx, ax
    popad
    ret

power_dialog_draw:
    pushad
    push dword [cw_x]
    push dword [cw_y]
    MODRECT pw_x, pw_y, 6, 6, PW_WIDTH, PW_HEIGHT, C_BLACK
    MODRECT pw_x, pw_y, 0, 0, PW_WIDTH, PW_HEIGHT, C_BLACK
    MODRECT pw_x, pw_y, 2, 2, PW_WIDTH - 4, PW_HEIGHT - 4, C_WHITE
    MODRECT pw_x, pw_y, 2, 40, PW_WIDTH - 4, 2, C_BLACK
    mov eax, [pw_x]
    mov ebx, [pw_y]
    add ebx, 4
    mov edx, PW_WIDTH
    mov esi, sys_title_text
    call sys_modal_center

    xor edi, edi
    cmp byte [pw_down], 202
    jne .cross_normal
    mov edi, 1
.cross_normal:
    mov eax, [pw_x]
    add eax, PW_WIDTH - 32
    mov ebx, [pw_y]
    add ebx, 8
    call xbtn
    mov eax, [pw_x]
    mov [cw_x], eax
    mov eax, [pw_y]
    mov [cw_y], eax
    call power_draw_choices
    mov eax, PW_BUTTON_X
    mov ebx, PW_BUTTON_Y
    mov ecx, PW_BUTTON_W
    mov edx, PW_BUTTON_H
    xor edi, edi
    cmp byte [pw_down], PW_HIT_OK
    jne .draw_off
    mov edi, 1
.draw_off:
    mov esi, pw_ok
    call wbtn

    mov eax, PW_CANCEL_X
    mov ebx, PW_BUTTON_Y
    mov ecx, PW_BUTTON_W
    mov edx, PW_BUTTON_H
    xor edi, edi
    cmp byte [pw_down], PW_HIT_CANCEL
    jne .draw_cancel
    mov edi, 1
.draw_cancel:
    mov esi, pw_cancel
    call wbtn
    pop dword [cw_y]
    pop dword [cw_x]
    popad
    ret

power_draw_choices:
    xor ebp, ebp
.next:
    imul ebx, ebp, PW_ROW_HEIGHT
    add ebx, PW_TOP
    mov esi, [pw_labels + ebp * 4]
    mov dword [r_c], C_BLACK
    cmp ebp, PW_HIBERNATION
    jne .box
    cmp byte [HB_ENABLED], 0
    jne .box
    mov dword [r_c], C_GRAY2
.box:
    mov eax, 24
    add ebx, 6
    mov ecx, 22
    mov edx, 22
    call power_box
    mov eax, 26
    add ebx, 2
    mov ecx, 18
    mov edx, 18
    mov dword [r_c], C_WHITE
    call power_box
    mov dword [r_c], C_BLACK
    cmp ebp, PW_HIBERNATION
    jne .mark
    cmp byte [HB_ENABLED], 0
    jne .mark
    mov dword [r_c], C_GRAY2
.mark:
    mov eax, ebp
    cmp [pw_selected], al
    jne .label
    mov eax, 30
    add ebx, 4
    mov ecx, 10
    mov edx, 10
    call power_box
    sub ebx, 4
.label:
    mov eax, [pw_x]
    add eax, 56
    mov [t_x], eax
    mov eax, [pw_y]
    lea eax, [eax + ebx - 6]
    mov [t_y], eax
    call draw_big
    inc ebp
    cmp ebp, 3
    jb .next
    ret

; Draw a box at dialog-relative coordinates without changing the registers.
power_box:
    pushad
    add eax, [cw_x]
    add ebx, [cw_y]
    mov [r_x], eax
    mov [r_y], ebx
    mov [r_w], ecx
    mov [r_h], edx
    call fill_rect
    popad
    ret

power_dialog_hit:
    mov esi, edx
    sub esi, [pw_x]
    js .none
    mov edi, ecx
    sub edi, [pw_y]
    js .none
    xor al, al
    cmp esi, PW_WIDTH
    ja .done
    cmp edi, PW_HEIGHT
    ja .done
    ; Check the close button before dragging the title bar.
    cmp edi, 6
    jb .buttons
    cmp edi, 38
    ja .buttons
    cmp esi, PW_WIDTH - 36
    jb .drag_title
    cmp esi, PW_WIDTH - 6
    jbe .close_button
    jmp .buttons
.close_button:
    mov al, 202
    ret
.drag_title:
    cmp edi, 8
    jb .buttons
    cmp esi, 8
    jb .buttons
    cmp esi, PW_WIDTH - 8
    ja .buttons
    mov al, 200
    ret
.buttons:
    cmp esi, PW_BUTTON_X
    jb .done
    cmp esi, PW_WIDTH - PW_BUTTON_X
    ja .done
    cmp edi, PW_TOP
    jb .done
    cmp edi, PW_TOP + PW_ROW_HEIGHT
    jb .reboot
    cmp edi, PW_TOP + 2 * PW_ROW_HEIGHT
    jb .hibernate
    cmp edi, PW_TOP + 3 * PW_ROW_HEIGHT
    jb .shutdown
    cmp edi, PW_BUTTON_Y
    jb .done
    cmp edi, PW_BUTTON_Y + PW_BUTTON_H
    ja .done
    cmp esi, PW_BUTTON_X + PW_BUTTON_W
    jbe .ok
    cmp esi, PW_CANCEL_X
    jb .done
    mov al, PW_HIT_CANCEL
    ret
.ok:
    mov al, PW_HIT_OK
    ret
.reboot:
    mov al, PW_HIT_REBOOT
    ret
.hibernate:
    cmp byte [HB_ENABLED], 0
    je .done
    mov al, PW_HIT_HIBERNATE
    ret
.shutdown:
    mov al, PW_HIT_SHUTDOWN
    ret
.done:
    ret
.none:
    xor al, al
    ret

power_dialog_key:
    cmp al, 5                          ; Ctrl+E
    je power_cancel
    cmp al, 27                         ; Esc
    je power_cancel
    cmp al, 13                         ; Enter
    je power_confirm
    cmp al, 0x90                       ; Up
    je .up
    cmp al, 0x91                       ; Down
    je .down
.done:
    ret
.up:
    cmp byte [pw_selected], PW_SHUTDOWN
    jne power_select_reboot
    cmp byte [HB_ENABLED], 0
    je power_select_reboot
    jmp power_select_hibernate
.down:
    cmp byte [pw_selected], PW_REBOOT
    jne power_select_shutdown
    cmp byte [HB_ENABLED], 0
    je power_select_shutdown
    jmp power_select_hibernate

power_dialog_activate:
    cmp al, PW_HIT_CANCEL
    je power_cancel
    cmp al, 202                         ; X
    je power_cancel
    cmp al, PW_HIT_REBOOT
    je power_select_reboot
    cmp al, PW_HIT_SHUTDOWN
    je power_select_shutdown
    cmp al, PW_HIT_HIBERNATE
    je power_select_hibernate
    cmp al, PW_HIT_OK
    je power_confirm
    jmp redraw

power_select_reboot:
    mov byte [pw_selected], PW_REBOOT
    jmp power_dialog_draw
power_select_hibernate:
    mov byte [pw_selected], PW_HIBERNATION
    jmp power_dialog_draw
power_select_shutdown:
    mov byte [pw_selected], PW_SHUTDOWN
    jmp power_dialog_draw

power_cancel:
    mov byte [pw_open], 0
    mov byte [pw_down], 0
    jmp redraw

power_confirm:
    cmp byte [pw_selected], PW_REBOOT
    je cmd_reboot
    cmp byte [pw_selected], PW_SHUTDOWN
    je power_off
    cmp byte [HB_ENABLED], 0
    jne hibernate_save
    ret

; QEMU/Bochs legacy ACPI shutdown. Real PCs may need ACPI FADT/S5
; discovery, which is NOT implemented here. Fall back to a halted screen.
power_off:
    call bs_shutdown                    ; отдельный экран, часы, 1.5 секунды
    cli
    mov dx, 0x604
    mov ax, 0x2000
    out dx, ax
    mov dx, 0xB004
    out dx, ax
    mov dx, 0x4004
    mov ax, 0x3400
    out dx, ax
    ; If power was not cut, stop the operating system safely.
    RECT 0, 0, 800, 600, C_BLACK
    mov dword [r_c], C_WHITE
    mov dword [t_x], 80
    mov dword [t_y], 270
    mov esi, pw_manual
    call draw_big
    call render_flush
.halt:
    hlt
    jmp .halt

pw_x        dd (800 - PW_WIDTH) / 2
pw_y        dd (600 - PW_HEIGHT) / 2
pw_w        dd PW_WIDTH
pw_h        dd PW_HEIGHT
pw_selected db PW_SHUTDOWN
pw_title    db "Shut Down", 0
pw_labels   dd pw_reboot, pw_hibernation, pw_title
pw_reboot   db "Reboot", 0
pw_hibernation db "Hibernation", 0
pw_ok       db "OK", 0
pw_cross    db "X", 0
pw_cancel   db "Cancel", 0
pw_question db "Shut down computer?", 0
pw_manual   db "You can now turn off your computer.", 0
