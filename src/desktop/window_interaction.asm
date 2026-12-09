aw_control_rect:
    pushad
    mov ebp, [aw_id]
    cmp dword [r_y], 42
    jne .body
    call aw_header_table
    jmp .next
.body:
    call aw_control_table
.next:
    test ecx, ecx
    jz .no
    movzx eax, word [esi]
    cmp eax, [r_x]
    jne .skip
    movzx eax, word [esi+2]
    cmp eax, [r_y]
    jne .skip
    movzx eax, word [esi+8]
    mov [r_x], eax
    movzx eax, word [esi+10]
    mov [r_y], eax
    movzx eax, word [esi+12]
    mov [r_w], eax
    movzx eax, word [esi+14]
    mov [r_h], eax
    popad
    stc
    ret
.skip:add esi, 16
    dec ecx
    jmp .next
.no:popad
    clc
    ret

aw_popup_active:
    cmp byte [hp_on], 0
    jne .yes
    cmp ebp, 2
    jne .files
    cmp byte [t_menu], 0
    ret
.files:
    cmp ebp, 1
    jne .paint
    mov al, [fx_menu]
    or al, [d2_fmenu]
    test al, al
    ret
.paint:
    cmp ebp, 3
    jne .itge
    cmp byte [pa_menu], 0
    ret
.itge:
    cmp ebp, 5
    jne .no
    mov al, [it_menu]
    or al, [it_cp]
    or al, [it_rm]
    test al, al
    ret
.no:cmp eax, eax
    ret
.yes:test esp, esp
    ret

aw_popup_draw:
    pushad
    cmp ebp, 2
    jne .files
    cmp byte [t_menu], 0
    je .help
    mov esi, 4
    mov edi, 80
    mov ecx, 336
    mov edx, 152
    call aw_popup_copy
    jmp .help
.files:
    cmp ebp, 1
    jne .paint
    cmp byte [fx_menu], 0
    je .help
    mov esi, 4
    mov edi, 80
    mov ecx, 396
    mov edx, [fx_menu_h]
    call aw_popup_copy
    jmp .help
.paint:
    cmp ebp, 3
    jne .itge
    cmp byte [pa_menu], 0
    je .help
    mov esi, 4
    mov edi, 80
    mov ecx, 336
    mov edx, 188
    call aw_popup_copy
    jmp .help
.itge:
    cmp ebp, 5
    jne .help
    cmp byte [it_menu], 0
    je .palette
    mov esi, 4
    mov edi, 80
    mov ecx, 336
    mov edx, 256
    call aw_popup_copy
.palette:
    cmp byte [it_cp], 0
    je .context
    mov esi, 76
    mov edi, 90
    mov ecx, 356
    mov edx, 92
    call aw_popup_copy
.context:
    cmp byte [it_rm], 0
    je .help
    mov esi, [it_rmx]
    mov edi, [it_rmy]
    mov ecx, 216
    imul edx, [it_rmn], 34
    call aw_popup_copy
.help:
    movzx eax, byte [hp_on]
    cmp eax, ebp
    jne .done
    mov esi, 4
    mov edi, 80
    mov ecx, [hp_w]
    mov edx, [hp_h]
    call aw_popup_copy
.done:popad
    ret

aw_popup_copy:
    pushad
    mov eax, edi
    imul eax, VID_ROW
    lea eax,[eax+esi*4]
    add eax, [aw_source]
    mov ebx, [aw_geom]
    add esi, [ebx]
    add esi, 2
    add edi, [ebx+4]
    add edi, 2
    mov ebx, VID_ROW
    call frame_copy
    popad
    ret

; EAX=wheel delta. Only the document scrolls; compact tools remain stationary.
aw_wheel:
    pushad
    mov ebx, eax
    call aw_is_window
    jnc .no
    mov ebp, eax
    cmp al, [aw_hover]
    jne .no
    test byte [aw_bar+ebp], 1
    jz .no
    imul ebx, 48
    mov eax, [aw_pany+ebp*4]
    add eax, ebx
    mov ecx, [aw_ch+ebp*4]
    sub ecx, [aw_vh+ebp*4]
    xor edx, edx
    cmp eax, edx
    cmovl eax, edx
    cmp eax, ecx
    cmovg eax, ecx
    cmp eax, [aw_pany+ebp*4]
    je .yes
    cmp ebp, 5
    jne .ordinary
    sub eax, [it_scroll]
    call itge_wheel
    jmp .yes
.ordinary:
    mov [aw_pany+ebp*4], eax
    call aw_scroll_redraw
.yes:popad
    stc
    ret
.no:popad
    clc
    ret

; Repaint only the held Main card when the pointer leaves or returns to it.
main_press_feedback:
    pushad
    cmp byte [ap_id], 0
    je .done
    cmp byte [d2_main], 0
    je .done
    mov al, [ap_id]
    xor ecx, ecx
.find:
    cmp al, [main_ids+ecx]
    je .draw
    inc ecx
    cmp ecx, 7
    jb .find
    jmp .done
.draw:
    xor edi, edi
    cmp al, [t_id]
    jne .ready
    inc edi
.ready:
    call anim
.done:popad
    ret

; A stationary window needs no desktop rebuild while its view scrolls.
aw_scroll_redraw:
    call frame_begin
    cmp ebp, 3
    jne .model
    call fz_draw
    jmp .done
.model:
    call [aw_draws+ebp*4]
.done:
    jmp frame_end

; ZF=0 only while a modal window needs the language control above it.
language_modal:
    push eax
    mov al, [d2_dlg]
    or al, [d2_err]
    or al, [sv_who]
    or al, [pw_open]
    or al, [fx_modal]
    test al, al
    pop eax
    ret
