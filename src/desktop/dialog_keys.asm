; Save/Open keyboard handler in fixed kernel tail padding.
dlg_key:
    pushad
    cmp byte [drag], 0
    je .not_dragging
    cmp al, 27                         ; cancel only the active outline drag
    jne .r                             ; do not edit/close while context is swapped
    call outline
    call swap_ctx
    mov byte [drag], 0
    mov byte [d_ctx], 0
    mov byte [cu_kind], 0
    call redraw
    jmp .r
.not_dragging:
    cmp al, 5                           ; Ctrl+E = File > Exit on top modal
    jne .not_ctrl_e
    cmp byte [d2_conf], 0
    je .cancel
    call dlg_conf_no                     ; Replace? closes; Save/Open stays
    jmp .r
.not_ctrl_e:
    cmp byte [d2_nm], 0
    jne .normal_key
    cmp byte [dl_min], 0
    je .check_child
    cmp al, 27                         ; no invisible Open/Save or name edits
    je .cancel
    jmp .r
.check_child:
    cmp byte [d2_conf], 0
    je .normal_key
    cmp byte [dl_conf_min], 0
    je .normal_key
    cmp al, 27                        ; Escape cancels minimized Replace?
    jne .r                           ; no hidden confirmation via Enter
    call dlg_conf_no
    jmp .r
.normal_key:
    cmp byte [d2_conf], 0
    je .input_key
    cmp al, 13
    je .confirm_yes
    cmp al, 27
    jne .r
    call dlg_conf_no
    jmp .r
.confirm_yes:
    call dlg_conf_yes
    jmp .r
.input_key:
    cmp al, 27
    je .cancel
    cmp al, 13
    je .ok
    cmp byte [d2_nm], 0
    jne .kk
    cmp byte [dl_fs3], 0
    je .mode
    cmp al, 14
    je .next_page
    cmp al, 16
    je .prev_page
.mode:
    cmp byte [d2_dlg], 2                ; при открытии поля имени нет: остальные клавиши не нужны
    jne .kk
    cmp byte [dl_ren], 0
    je .r
    jmp .kk
.next_page:
    cmp byte [dl_fs3page], 31
    jae .r
    inc byte [dl_fs3page]
    jmp .page
.prev_page:
    cmp byte [dl_fs3page], 0
    je .r
    dec byte [dl_fs3page]
.page:
    call dlg_newdir
    jmp .r
.kk:
    cmp al, 0x93
    je .left
    cmp al, 0x94
    je .right
    cmp al, 0x95
    je .home
    cmp al, 0x96
    je .end
    cmp al, 0x97
    je .del
    cmp al, 8
    je .bs
    cmp al, 1
    je .all
    cmp al, 3
    je .copy
    cmp al, 0x18
    je .cut
    cmp al, 0x16
    je .paste
    call dlg_char_ok
    jc .r
    call dlg_ins
    jmp .upd
.bs:
    call dlg_sel_range
    cmp al, ah
    jne .del
    cmp byte [dl_car], 0
    je .r
    dec byte [dl_car]
.del:
    call dlg_sel_range
    cmp al, ah
    je .d1
    call dlg_sel_del
    jmp .upd
.d1:call dlg_del1
    jmp .upd
; Shift extends the mouse/keyboard selection; plain arrows collapse it.
.left:
    mov dl, [dl_car]
    cmp byte [shift], 0
    jne .left_step
    call dlg_sel_range
    cmp al, ah
    je .left_step
    mov dl, al
    jmp .navigate
.left_step:
    test dl, dl
    jz .navigate
    dec dl
    jmp .navigate
.right:
    mov dl, [dl_car]
    cmp byte [shift], 0
    jne .right_step
    call dlg_sel_range
    cmp al, ah
    je .right_step
    mov dl, ah
    jmp .navigate
.right_step:
    cmp dl, [dl_len]
    jae .navigate
    inc dl
    jmp .navigate
.home:
    xor edx, edx
    jmp .navigate
.end:
    mov dl, [dl_len]
.navigate:
    cmp byte [shift], 0
    je .unselect
    cmp byte [dl_anc], 0xFF
    jne .move
    mov al, [dl_car]
    mov [dl_anc], al
    jmp .move
.unselect:
    mov byte [dl_anc], 0xFF
.move:
    mov [dl_car], dl
    jmp .upd
.all:
    mov byte [dl_anc], 0
    mov al, [dl_len]
    mov [dl_car], al
    jmp .upd
.cut:
    call dlg_copy
    call dlg_sel_del
    jmp .upd
.copy:
    call dlg_copy
    jmp .r
.paste:
    xor ebx, ebx
.pl:cmp ebx, [clip_len]
    jae .upd
    mov al, [clip_buf + ebx]
    push ebx
    call dlg_char_ok
    jc .pn
    call dlg_ins
.pn:pop ebx
    inc ebx
    jmp .pl
.upd:
    cmp byte [d2_nm], 0                 ; то же поле ввода работает и в окне имени FloFile
    jne .un
    call dlg_name_draw
    jmp .r
.un:call nm_input
    jmp .r
.ok:call dlg_ok
    jmp .r
.cancel:
    call dlg_cancel
.r: popad
    ret


dlg_keys_end:
