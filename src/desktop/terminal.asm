; Окно Terminal (FloTerm.sys из flopsys/programs): строка команд как в DOS, команды работают с настоящей файловой системой Floppy
; Подключается из kernel32.asm. Окно таскается за заголовок и растягивается за квадрат в углу (d_ctx = 8)
; Номера в hit: 217 крестик, 218 заголовок, 219 квадрат в углу, 220 внутри окна
TR_BUF  equ 0x1A0000                    ; строки экрана: TR_L строк по TR_W знаков
TR_L    equ 100
TR_W    equ 100                         ; characters reserved per history row
TR_C    equ 32                          ; columns in the graphical FloTerm window
TR_LEN  equ TR_BUF + TR_L * TR_W
TR_SOFT equ TR_LEN + TR_L               ; row continues the preceding row
TR_HISTORY_BYTES equ TR_L * (TR_W + 2)
TR_REFLOW equ TR_BUF + 0x5000           ; snapshot of text, lengths and soft breaks
TR_INPUT equ TR_BUF + 0x8000
TR_INPUT_SIZE equ 100                  ; whole command plus trailing NUL

tr_open:
    push eax
    mov al, 7
    call app_require
    pop eax
    jnc .package_installed
    ret
.package_installed:
    push eax
    mov al, 7
    call app_resume
    pop eax
    jnc .not_resumed
    ret
.not_resumed:
    mov byte [tr_menu], 0
    mov dl, 4
    call fz_top
    cmp byte [d2_tr], 0
    jne .have
    cmp byte [tr_hid], 0                ; терминал спрятался, когда из него запустили программу: всё как было
    je .new
    mov byte [tr_hid], 0
    jmp .have
.new:
    cmp byte [tv_ready], 0
    jne .have
    call tr_reset
.have:
    mov byte [d2_tr], 1
    mov byte [tr_foc], 1
    jmp redraw

tr_reset:
    pushad
    call tr_reset_buf
    mov al, [sys_dsk]
    mov [tr_dsk], al
    call tr_root
    mov byte [tr_inlen], 0
    mov byte [tr_selected], 0
    mov byte [tr_sel_drag], 0
    mov byte [tr_last], 0
    mov byte [tr_mode], 0
    cmp byte [tv_active], 0
    jne .prompt
    mov esi, s_trwel
    call tr_say
    mov esi, s_trhint
    call tr_say
    call tr_nl
    mov eax, [tr_ln]
    mov [tr_banner_rows], eax
.prompt:
    call tr_prompt
    popad
    ret

; Знак al в конец экранного буфера (10 - перевод строки)
tr_ch:
    pushad
    cmp al, 10
    je .nl
    mov ecx, [tr_width]
    cmp [tr_col], ecx
    jb .w
    call tr_nlr
    mov edx, [tr_ln]
    mov byte [TR_SOFT + edx], 1
.w: mov edx, [tr_ln]
    imul edi, edx, TR_W
    mov ecx, [tr_col]
    add edi, ecx
    mov [TR_BUF + edi], al
    inc ecx
    mov [tr_col], ecx
    mov [TR_LEN + edx], cl
    jmp .r
.nl:call tr_nlr
.r: popad
    ret

; Новая строка в буфере (старые уходят вверх)
tr_nlr:
    pushad
    mov dword [tr_col], 0
    inc dword [tr_ln]
    cmp dword [tr_ln], TR_L
    jb .cl
    mov esi, TR_BUF + TR_W
    mov edi, TR_BUF
    mov ecx, (TR_L - 1) * TR_W / 4
    cld
    rep movsd
    mov esi, TR_LEN + 1
    mov edi, TR_LEN
    mov ecx, TR_L - 1
    rep movsb
    mov esi, TR_SOFT + 1
    mov edi, TR_SOFT
    mov ecx, TR_L - 1
    rep movsb
    mov dword [tr_ln], TR_L - 1
    inc dword [tr_discarded]
    cmp dword [tr_startln], 0
    je .cl
    dec dword [tr_startln]
.cl:mov edi, [tr_ln]
    mov byte [TR_LEN + edi], 0
    mov byte [TR_SOFT + edi], 0
    imul edi, TR_W
    add edi, TR_BUF
    mov ecx, TR_W / 4
    mov eax, 0x20202020
    rep stosd
    popad
    ret

; Сообщение номер al: в режиме Floppy - ошибки Floppy, в режиме DOS - как в DOS
tr_msg:
    cmp byte [tv_active], 0
    jne tv_message
    ; Floppy mode: every command error uses the common kernel dialog.
    ; Code 5x5..5x12 is mapped from terminal messages 0..7.
    cmp byte [tr_mode], 0
    jne .dos
    cmp al, 7
    ja .dos
    add al, 0x55
    mov [d2_err], al
    jmp redraw
.dos:
    movzx eax, al
    cmp eax, 7
    ja .unknown
    mov esi, [tr_dm + eax * 4]
    jmp tr_say
.unknown:
    mov esi, s_trbad
    jmp tr_say

tr_nl:
    push eax
    mov al, 10
    call tr_ch
    pop eax
    ret

tr_puts:
    pushad
.l: lodsb
    test al, al
    jz .e
    call tr_ch
    jmp .l
.e: popad
    ret

tr_say:
    push esi
    call ui_tr
    call tr_puts
    pop esi
    jmp tr_nl

tr_puts_ui:
    push esi
    call ui_tr
    call tr_puts
    pop esi
    ret

tr_num:
    pushad
    mov edi, tr_nb
    call u32str
    mov byte [edi], 0
    mov esi, tr_nb
    call tr_puts
    popad
    ret

tr_2d:
    pushad
    movzx eax, al
    xor edx, edx
    mov ecx, 10
    div ecx
    add al, '0'
    call tr_ch
    mov al, dl
    add al, '0'
    call tr_ch
    popad
    ret

; Путь: C:\папка\папка
tr_path:
    pushad
    movzx eax, byte [tr_dsk]
    imul eax, DT_ESZ
    mov al, [dtab + eax]
    call tr_ch
    mov al, ':'
    call tr_ch
    mov al, '\'
    call tr_ch
    xor ebx, ebx
.l: cmp bl, [tr_dep]
    jae .e
    test ebx, ebx
    jz .n
    mov al, '\'
    call tr_ch
.n: mov esi, ebx
    shl esi, 4
    add esi, tr_pth
    call tr_puts
    inc ebx
    jmp .l
.e: popad
    ret

tr_prompt:
    pushad
    cmp byte [tr_dep], 0
    jne .path
    cmp byte [tv_active], 0
    jne .disk_only
    cmp dword [tv_program], 0
    je .path
    cmp byte [tv_from_term], 0
    je .disk_only
.path:
    call tr_path
    jmp .suffix
.disk_only:
    movzx eax, byte [tr_dsk]
    imul eax, DT_ESZ
    mov al, [dtab + eax]
    call tr_ch
    mov al, 58
    call tr_ch
.suffix:
    mov al, '>'
    call tr_ch
    mov al, ' '
    call tr_ch
    mov byte [tr_inlen], 0
    mov byte [tr_selected], 0
    mov byte [tr_sel_drag], 0
    call tr_input_origin
    popad
    ret

tr_input_origin:
    mov byte [tr_caret], 0
    mov byte [tr_drawlen], 0
    cmp byte [tv_active], 0
    je .record
    ; Leave enough room to type "cd .." even after a very long prompt.
    cmp dword [tr_col], TV_TEXT_C - 5
    jbe .record
    call tr_nlr
.record:
    mov eax, [tr_ln]
    mov [tr_startln], eax
    mov eax, [tr_col]
    mov [tr_startcol], eax
    ret

; CF indicates that the input cannot accept another character.
tr_typ:
    pushad
    movzx ebx, byte [tr_inlen]
    cmp ebx, TR_INPUT_SIZE - 1
    jae .full
    cmp byte [tv_active], 0
    je .insert
    cmp dword [tr_col], TV_TEXT_C
    jae .full
.insert:
    movzx edx, byte [tr_caret]
.shift:
    mov cl, [tr_in + ebx]
    mov [tr_in + ebx + 1], cl
    cmp ebx, edx
    je .put
    dec ebx
    jmp .shift
.put:
    mov [tr_in + edx], al
    inc byte [tr_inlen]
    inc byte [tr_caret]
    call tr_repaint_input
    popad
    clc
    ret
.full:
    popad
    stc
    ret

tr_bsp:
    cmp byte [tr_caret], 0
    je .done
    dec byte [tr_caret]
    jmp tr_delete_at_caret
.done:ret

; Erase one transcript cell; the logical command is rebuilt separately.
tr_screen_bsp:
    pushad
    dec byte [tr_inlen]
    cmp dword [tr_col], 0               ; начало строки - назад на конец прошлой
    jne .a
    dec dword [tr_ln]
    mov eax, [tr_width]
    mov [tr_col], eax
.a: dec dword [tr_col]
    mov edx, [tr_ln]
    imul ebx, edx, TR_W
    mov eax, [tr_col]
    mov [TR_LEN + edx], al
    add ebx, eax
    mov byte [TR_BUF + ebx], 32
    cmp byte [tv_active], 0
    je .done
    cmp dword [tr_col], 0
    jne .done
    mov eax, [tr_ln]
    cmp eax, [tr_startln]
    jbe .done
    dec dword [tr_ln]
    mov eax, [tr_width]
    mov [tr_col], eax
.done:
    popad
    ret

; Selection boundaries are byte offsets in the current unexecuted command.
; The history screen is not writable, and text there is not selected yet.
tr_copy_selected:
    pushad
    cmp byte [tr_selected], 0
    je .end
    movzx eax, byte [tr_sel_a]
    movzx ebx, byte [tr_sel_b]
    cmp eax, ebx
    jbe .order
    xchg eax, ebx
.order:
    mov ecx, ebx
    sub ecx, eax
    mov [clip_len], ecx
    lea esi, [tr_in + eax]
    mov edi, clip_buf
    cld
    rep movsb
.end:
    popad
    ret

; Delete only the selected input range, preserving the rest of the command.
tr_clear_selected:
    pushad
    cmp byte [tr_selected], 0
    je .done
    mov byte [tr_selected], 0
    movzx eax, byte [tr_sel_a]
    movzx edx, byte [tr_sel_b]
    cmp eax, edx
    jbe .ordered
    xchg eax, edx
.ordered:
    mov [tr_caret], al
    mov ebx, edx
    sub ebx, eax
    jz .done
    lea edi, [tr_in + eax]
    lea esi, [tr_in + edx]
    movzx ecx, byte [tr_inlen]
    sub ecx, edx
    inc ecx
    cld
    rep movsb
    sub [tr_inlen], bl
    call tr_repaint_input
.done:
    popad
    ret

; Convert mouse coordinates into a current-command offset (0..tr_inlen).
; CF=1 means the mouse is over the editable command, not terminal history.
tr_mouse_offset:
    push ebx
    push ecx
    push edx
    mov eax, [m_y]
    cmp byte [tv_active], 0
    je .window_y
    mov ecx, TV_H
    sub eax, TV_Y
    jmp .row
.window_y:
    mov ecx, 32
    sub eax, [tr_y]
    sub eax, 86
.row:
    jc .outside
    xor edx, edx
    div ecx
    add eax, [tr_fl]
    cmp eax, [tr_ln]
    ja .outside
    cmp eax, [tr_startln]
    jb .outside
    sub eax, [tr_startln]
    imul eax, [tr_width]
    mov ebx, eax
    mov eax, [m_x]
    cmp byte [tv_active], 0
    je .window_x
    mov ecx, TV_W
    sub eax, TV_X
    jmp .column
.window_x:
    mov ecx, 16
    sub eax, [tr_x]
    sub eax, 10
.column:
    jc .outside
    xor edx, edx
    div ecx
    cmp eax, [tr_width]
    ja .outside
    jb .within_row
    cmp byte [tv_active], 0
    je .outside
.within_row:
    add ebx, eax
    sub ebx, [tr_startcol]
    jc .outside
    movzx ecx, byte [tr_inlen]
    cmp ebx, ecx
    jbe .valid
    mov ebx, ecx
.valid:
    mov eax, ebx
    stc
    jmp .done
.outside:
    clc
.done:
    pop edx
    pop ecx
    pop ebx
    ret

; Mouse down in terminal text, then drag to select characters of current input.
tr_mouse_down:
    pushad
    mov byte [tr_sel_drag], 0
    call tr_mouse_offset
    jnc .done
    mov [tr_caret], al
    mov [tr_sel_a], al
    mov [tr_sel_b], al
    mov byte [tr_selected], 0
    mov byte [tr_sel_drag], 1
    call tr_body
.done:
    popad
    ret

tr_mouse_move:
    pushad
    cmp byte [tr_sel_drag], 0
    je .done
    call tr_mouse_offset
    jnc .done
    cmp al, [tr_sel_b]
    je .done
    mov [tr_caret], al
    mov [tr_sel_b], al
    mov byte [tr_selected], 0
    cmp al, [tr_sel_a]
    je .redraw
    mov byte [tr_selected], 1
.redraw:
    call tr_body
.done:
    popad
    ret

; Клавиша al в Terminal
; Закрыть окно Terminal
tr_exit:
    mov byte [tr_menu], 0
    mov byte [d2_tr], 0
    mov byte [tr_foc], 0
    jmp redraw

tr_key:
    pushad
    cmp byte [tv_confirm], 0
    je .normal
    call tv_confirm_answer
    jmp .r
.normal:
    cmp al, 1                           ; Ctrl+A: select current command input
    je .selectall
    cmp al, 3                           ; Ctrl+C: copy selected input
    je .copy
    cmp al, 0x18                        ; Ctrl+X: cut selected input
    je .cut
    cmp al, 0x16                        ; Ctrl+V: paste shared text
    je .paste
    cmp al, 5                           ; Ctrl+E - выйти
    jne .k0
    cmp byte [tv_active], 0
    jne .r
    popad
    jmp tr_exit
.k0:cmp byte [tr_menu], 0               ; меню открыто: любая клавиша его закрывает
    je .k1
    mov byte [tr_menu], 0
    popad
    jmp redraw
.k1:
    cmp al, 0x93
    jb .ordinary
    cmp al, 0x97
    ja .ordinary
    call tr_navigation
    jmp .d
.ordinary:
    cmp al, 13
    je .ent
    cmp al, 8
    je .bs
    cmp al, 0x90
    je .up
    cmp al, 32
    jb .r
    CHKHI al, .r
    push eax
    call tr_clear_selected
    pop eax
    call tr_typ
    jmp .d1
.bs:cmp byte [tr_selected], 0
    je .bsold
    call tr_clear_selected
    jmp .d1
.bsold:cmp byte [tr_caret], 0
    je .r
    call tr_bsp
    jmp .d1
.up:mov byte [tr_selected], 0
    mov al, [tr_inlen]
    mov [tr_caret], al
    cmp byte [tr_inlen], 0
    je .u2
    call tr_bsp
    jmp .up
.u2:xor ebx, ebx
.u3:mov al, [tr_last + ebx]
    test al, al
    jz .d
    call tr_typ
    jc .d
    inc ebx
    jmp .u3

; Current-line selection (no historical output selection in this phase).
.selectall:
    cmp byte [tr_inlen], 0
    je .r
    mov byte [tr_sel_a], 0
    mov al, [tr_inlen]
    mov [tr_sel_b], al
    mov byte [tr_selected], 1
    call tr_body
    jmp .r
.copy:
    cmp byte [tr_selected], 0
    je .r
    call tr_copy_selected
    jmp .r
.cut:
    cmp byte [tr_selected], 0
    je .r
    call tr_copy_selected
    call tr_clear_selected
    jmp .d1
.paste:
    call tr_clear_selected
    mov ecx, [clip_len]
    cmp ecx, 65536
    jbe .validclip
    jmp .r
.validclip:
    mov esi, clip_buf
.pasteloop:
    test ecx, ecx
    jz .d1
    lodsb
    dec ecx
    cmp al, 32
    jb .pasteloop                       ; no multiline command execution
    call tr_typ
    jnc .pasteloop
    jmp .d1

.ent:
    mov byte [tr_selected], 0
    movzx ebx, byte [tr_inlen]
    mov byte [tr_in + ebx], 0
    test ebx, ebx
    jz .nl0
    mov esi, tr_in
    mov edi, tr_last
    lea ecx, [ebx + 1]
    cld
    rep movsb
.nl0:
    call tr_nl
    call tr_exec
    cmp byte [com_active], 0
    jne .hidden_prompt
    cmp byte [tv_active], 0
    je .app_or_desktop
    cmp byte [tv_confirm], 0
    jne .d
    jmp .p
.app_or_desktop:
    cmp dword [tv_program], 0
    jne .hidden_prompt
    cmp byte [pw_open], 0
    jne .hidden_prompt
    cmp byte [d2_tr], 0
    jne .p
    cmp byte [tr_hid], 0                ; спрятался: строку приглашения готовим к возвращению
    je .r
.hidden_prompt:
    call tr_prompt
    jmp .r
.p: call tr_prompt
.d: call tr_body
    jmp .r
.d1:call tr_body
.r: popad
    ret

; Разбор и запуск строки tr_in
tr_exec:
    pushad
    mov esi, tr_in
.sp:cmp byte [esi], ' '
    jne .w
    inc esi
    jmp .sp
.w: cmp byte [esi], 0
    je .x
    mov edi, esi
.lw:mov al, [edi]
    test al, al
    jz .le
    cmp al, ' '
    je .le
    cmp al, 'A'
    jb .nl
    cmp al, 'Z'
    ja .nl
    add al, 32
    mov [edi], al
.nl:inc edi
    jmp .lw
.le:cmp byte [edi], 0
    je .na
    mov byte [edi], 0
    inc edi
.sa:cmp byte [edi], ' '
    jne .na
    inc edi
    jmp .sa
.na:mov [tr_arg], edi
    mov [tr_cmd], esi
    mov ebx, tr_common
    call tr_lookup
    jnc .x
    mov ebx, tv_commands
    cmp byte [tv_active], 0
    jne .t
    mov ebx, tr_ftab
    cmp byte [tr_mode], 0
    je .t
    mov ebx, tr_tab
.t: call tr_lookup
    jnc .x
    mov al, 0
    call tr_msg
.x: mov byte [fs_par], 0
    mov dword [fs3_folder_id], 0
    popad
    ret

; EBX points to a command table. CF is set only when the name is absent.
tr_lookup:
.t: cmp byte [ebx], 0
    je .missing
    mov esi, [tr_cmd]
    mov edi, ebx
.c: mov al, [esi]
    cmp al, [edi]
    jne .nx
    test al, al
    jz .found
    inc esi
    inc edi
    jmp .c
.nx:cmp byte [ebx], 0
    je .n2
    inc ebx
    jmp .nx
.n2:add ebx, 5
    jmp .t
.found:
    mov esi, [tr_arg]
    call dword [edi + 1]
    clc
    ret
.missing:
    stc
    ret

; Open any formatted disk listed in FloFile.
tr_drive:
    mov dl, [esi]
    or dl, 0x20
    xor ebx, ebx
.find:
    imul eax, ebx, DT_ESZ
    mov al, [dtab + eax]
    test al, al
    jz .next
    or al, 0x20
    cmp al, dl
    je .mount
.next:
    inc ebx
    cmp ebx, DT_N
    jb .find
    mov al, 0
    jmp tr_msg
.mount:
    mov eax, ebx
    call fs_setdisk
    jnc .selected
    cmp byte [lst_st], 3
    jne .not_ready
.selected:
    mov [tr_dsk], bl
    jmp tr_root
.not_ready:
    mov al, 4
    jmp tr_msg

tr_root:
    mov byte [tr_dep], 0
    mov byte [tr_par], 0
    mov word [tr_fs3par], 0
    ret

; Select the current FSM3 volume and its full directory ID.
tr_mount:
tr_fs:
    push eax
    mov al, [tr_dsk]
    call fs_setdisk
    jc .bad
    movzx eax, word [tr_fs3par]
    mov [fs3_folder_id], eax
    call fs3_catalog_count
    jc .bad
    pop eax
    clc
    ret
.bad:
    mov al, 4
    call tr_msg
    pop eax
    stc
    ret

tr_find_current:
    cmp byte [fs_state], 6
    je fat12_find
    jmp fs3o_find

; Слово из esi в [edi] (до 14 знаков), esi идёт за слово и пробелы. CF = слова нет
tr_tok:
    push ecx
    xor ecx, ecx
.l: mov al, [esi]
    test al, al
    jz .e
    cmp al, ' '
    je .e
    cmp ecx, 15
    jae .sk
    mov [edi + ecx], al
    inc ecx
.sk:inc esi
    jmp .l
.e: mov byte [edi + ecx], 0
.s2:cmp byte [esi], ' '
    jne .d
    inc esi
    jmp .s2
.d: cmp ecx, 1
    pop ecx
    ret

; Строки esi и edi равны? ZF = да
tr_seq:
    push esi
    push edi
    push eax
.l: mov al, [esi]
    cmp al, [edi]
    jne .x
    test al, al
    jz .x
    inc esi
    inc edi
    jmp .l
.x: pop eax
    pop edi
    pop esi
    ret

; Трогать нельзя? esi - имя. CF = нельзя (flopsys, всё внутри flopsys, файлы .sys)
tr_prot:
    push eax
    push ebx
    push edi
    mov al, [sys_dsk]
    cmp [tr_dsk], al
    jne .ext
    cmp byte [tr_dep], 0
    jne .inf
    mov edi, s_trfl
    call tr_seq
    je .y
    jmp .ext
.inf:
    push esi
    mov esi, tr_pth
    mov edi, s_trfl
    call tr_seq
    pop esi
    je .y
.ext:
    xor ebx, ebx
.l: cmp byte [esi + ebx], 0
    je .e
    inc ebx
    jmp .l
.e: cmp ebx, 4
    jb .n
    cmp dword [esi + ebx - 4], 0x7379732E
    je .y
.n: clc
    jmp .o
.y: stc
.o: pop edi
    pop ebx
    pop eax
    ret

tr_den:
    mov al, 3
    jmp tr_msg

cmd_help:
    cmp byte [tr_mode], 0
    jne .d
    mov esi, s_tfh1
    call tr_say
    mov esi, s_tfh2
    call tr_say
    mov esi, s_tfh3
    call tr_say
    mov esi, s_tfh4
    call tr_say
    jmp .sys_help
.d: mov esi, s_trh1
    call tr_say
    mov esi, s_trh2
    call tr_say
    mov esi, s_trh3
    call tr_say
    mov esi, s_trh4
    call tr_say
    mov esi, s_trh5
    call tr_say
.sys_help:
    mov esi, s_sys_help
    jmp tr_say

cmd_cls:
    call tr_reset_buf
    ret

tr_reset_buf:
    pushad
    mov edi, TR_BUF
    mov ecx, TR_L * TR_W / 4
    mov eax, 0x20202020
    cld
    rep stosd
    xor eax, eax
    mov ecx, TR_L * 2 / 4
    rep stosd
    mov [tr_ln], eax
    mov [tr_col], eax
    mov [tr_banner_rows], eax
    mov [tr_discarded], eax
    mov [tv_screen], al
    popad
    ret

; Replay the existing transcript at a new column width. Hard newlines
; and the editable prompt position survive a switch between the two views.
; EAX = destination width.
tr_reflow:
    cmp eax, [tr_width]
    je .unchanged
    pushad
    mov [tr_width], eax
    push dword [tr_startcol]
    push dword [tr_startln]
    mov eax, [tr_banner_rows]
    sub eax, [tr_discarded]
    push eax
    push dword [tr_ln]
    mov esi, TR_BUF
    mov edi, TR_REFLOW
    mov ecx, TR_HISTORY_BYTES / 4
    cld
    rep movsd
    call tr_reset_buf
    xor ebp, ebp
    mov esi, TR_REFLOW
.row:
    cmp ebp, [esp + 4]
    jne .start_row
    mov eax, [tr_discarded]
    add eax, [tr_ln]
    mov [tr_banner_rows], eax
.start_row:
    movzx ecx, byte [TR_REFLOW + TR_L * TR_W + ebp]
    xor ebx, ebx
.column:
    cmp ebp, [esp + 8]
    jne .write
    cmp ebx, [esp + 12]
    jne .write
    mov eax, [tr_ln]
    mov [tr_startln], eax
    mov eax, [tr_col]
    mov [tr_startcol], eax
.write:
    cmp ebx, ecx
    jae .end_row
    mov al, [esi + ebx]
    call tr_ch
    inc ebx
    jmp .column
.end_row:
    cmp ebp, [esp]
    jae .done
    inc ebp
    add esi, TR_W
    cmp byte [TR_REFLOW + TR_L * (TR_W + 1) + ebp], 0
    jne .row
    call tr_nlr
    jmp .row
.done:
    add esp, 16
    popad
.unchanged:
    ret

cmd_ver:
    mov esi, s_trban
    cmp byte [tr_mode], 0
    jne .d
    mov esi, s_trfv
.d: jmp tr_say

cmd_sys:
    mov eax, [esi]
    or eax, 0x20202020
    cmp eax, 'info'
    jne .usage
    add esi, 4
.tail:
    lodsb
    cmp al, ' '
    je .tail
    test al, al
    jnz .usage
    call tr_cpu_info
    mov esi, s_sys_ram
    call tr_puts_ui
    cmp word [BOOT_RAM_TAG], BOOT_RAM_VALID
    jne .extended
    mov eax, [BOOT_RAM_KB]
    add eax, 512
    shr eax, 10
    call tr_num
    mov esi, s_sys_mib
    jmp .ram_done
.extended:
    movzx eax, word [BOOT_EXT_KB]
    mov esi, s_sys_unknown
    test eax, eax
    jz .ram_done
    call tr_num
    mov esi, s_sys_extended
.ram_done:
    call tr_say
    mov esi, s_sys_video
    jmp tr_say
.usage:
    mov esi, s_sys_usage
    jmp tr_say

tr_cpu_info:
    mov esi, s_sys_cpu
    call tr_say
    pushfd
    pop eax
    mov ecx, eax
    btc eax, 21                       ; CPUID is available if ID can change
    push eax
    popfd
    pushfd
    pop eax
    push ecx
    popfd
    xor eax, ecx
    jz .unknown

    mov eax, 0x80000000
    cpuid
    cmp eax, 0x80000004
    jb .vendor
    sub esp, 52
    cld
    mov edi, esp
    mov esi, 0x80000002
.brand:
    mov eax, esi
    cpuid
    stosd
    mov eax, ebx
    stosd
    mov eax, ecx
    stosd
    mov eax, edx
    stosd
    inc esi
    cmp esi, 0x80000005
    jb .brand
    mov byte [edi], 0
    mov esi, esp
.trim:
    lodsb
    cmp al, ' '
    je .trim
    dec esi
    cmp byte [esi], 0
    je .empty
    call tr_say
    add esp, 52
    ret
.empty:
    add esp, 52
.vendor:
    xor eax, eax
    cpuid
    push byte 0
    push ecx
    push edx
    push ebx
    mov esi, esp
    call tr_say
    add esp, 16
    ret
.unknown:
    mov esi, s_sys_unknown
    jmp tr_say

cmd_date:
    call fs_now
    mov ebx, eax
    shr eax, 20
    add eax, 2020
    call tr_num
    mov al, '-'
    call tr_ch
    mov eax, ebx
    shr eax, 16
    and eax, 15
    call tr_2d
    mov al, '-'
    call tr_ch
    mov eax, ebx
    shr eax, 11
    and eax, 31
    call tr_2d
    jmp tr_nl

cmd_time:
    call fs_now
    mov ebx, eax
    shr eax, 6
    and eax, 31
    call tr_2d
    mov al, ':'
    call tr_ch
    mov eax, ebx
    and eax, 63
    call tr_2d
    jmp tr_nl

cmd_exit:
    mov byte [d2_tr], 0
    mov byte [tr_foc], 0
    jmp redraw

cmd_shell_exit:
    cmp byte [tv_active], 0
    jne .fullscreen
    cmp byte [tr_mode], 0
    jne cmd_exit
    jmp power_ask
.fullscreen:
    mov byte [tv_confirm], TV_CONFIRM_EXIT
    mov esi, pw_question
    call tv_say
    mov esi, s_tv_answer
    jmp tv_say

cmd_echo:
    mov esi, [tr_arg]
    mov edi, esi
.f: mov al, [edi]
    test al, al
    jz .plain
    cmp al, '>'
    je .red
    inc edi
    jmp .f
.plain:
    jmp tr_say
.red:
    mov ecx, edi
    sub ecx, esi
.tr:test ecx, ecx
    jz .t0
    cmp byte [esi + ecx - 1], ' '
    jne .t0
    dec ecx
    jmp .tr
.t0:mov [tr_len], ecx
    mov [tr_tp], esi
    lea esi, [edi + 1]
.sp:cmp byte [esi], ' '
    jne .nm
    inc esi
    jmp .sp
.nm:mov edi, tr_t1
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t1
    call tr_prot
    jc tr_den
    mov esi, tr_t1
    call dir_find
    jc .go
    cmp byte [edi + 15], 1
    je .cant
.go:mov esi, [tr_tp]
    mov ecx, [tr_len]
    mov edi, DATA_BUF
    cld
    rep movsb
    mov esi, tr_t1
    mov ecx, [tr_len]
    call file_write
    jc .cant
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.cant:
    mov al, 6
    jmp tr_msg

cmd_dir:
    call tr_mount
    jc .r
    cmp byte [tr_mode], 0
    jne .dh
    mov esi, s_trff
    call tr_say
    jmp .dl
.dh:mov esi, s_trdir
    call tr_puts_ui
    call tr_path
    call tr_nl
.dl:
    jmp tr_fs3_dir
.r: ret

tr_fs3_dir:
    xor ebx, ebx
    xor ebp, ebp
.sector:
    mov eax, ebx
    shl eax, 3
    call fs3_dir_read
    jc .error
    mov ecx, 8
.entry:
    cmp byte [edi + 24], 0
    je .next
    cmp byte [edi + 24], FS3_VDISK_KIND
    je .next
    mov ax, [tr_fs3par]
    cmp [edi + 26], ax
    jne .next
    inc ebp
    mov esi, edi
    call tr_puts
    mov al, ' '
    call tr_ch
    cmp byte [edi + 24], 2
    je .folder
    mov eax, [edi + 16]
    call tr_num
    mov esi, s_trb
    jmp .line
.folder:
    mov esi, s_trdt
.line:
    call tr_say
.next:
    add edi, 64
    loop .entry
    inc ebx
    cmp ebx, FS3_DIRN
    jb .sector
    test ebp, ebp
    jnz .count
    mov esi, s_trempty
    jmp tr_say
.count:
    mov eax, ebp
    call tr_num
    mov esi, s_tri
    jmp tr_say
.error:
    mov al, 4
    jmp tr_msg

cmd_cd:
    mov esi, [tr_arg]
    cmp byte [esi], 0
    jne .a
    call tr_path
    jmp tr_nl
.a: cmp byte [esi], '\'
    je .top
    cmp byte [esi], '/'
    jne .b
.top:
    jmp tr_root
.b: cmp word [esi], '..'
    jne .c
    cmp byte [esi + 2], 0
    jne .c
    cmp byte [tr_dep], 0
    je .r
    dec byte [tr_dep]
    movzx ebx, byte [tr_dep]
    mov byte [tr_par], 0
    mov word [tr_fs3par], 0
    test ebx, ebx
    jz .r
    mov al, [tr_stk + ebx - 1]
    mov [tr_par], al
    mov ax, [tr_fs3stk + ebx*2 - 2]
    mov [tr_fs3par], ax
.r: ret
.c: mov edi, tr_t1
    call tr_tok
    jc .np
.name_token:
    call tr_mount
    jc .r
    mov esi, tr_t1
    call tr_find_current
    jnc .found
    ; Directory names are often stored lowercase (e.g. flopsys).
    ; Retry with lowercase ASCII so `cd FLOPSYS` also succeeds.
    mov edi, tr_t1
.lower:
    mov al, [edi]
    test al, al
    jz .retry
    cmp al, 'A'
    jb .next
    cmp al, 'Z'
    ja .next
    add al, 32
    mov [edi], al
.next:
    inc edi
    jmp .lower
.retry:
    mov esi, tr_t1
    call tr_find_current
    jc .np
.found:
    movzx ebx, byte [tr_dep]
    cmp ebx, 8
    jae .np
    mov byte [tr_stk + ebx], 0
    mov word [tr_fs3stk + ebx*2], 0
    cmp byte [edi + 24], 2
    jne .np
    inc eax
    mov [tr_fs3stk + ebx*2], ax
    mov [tr_fs3par], ax
.name:
    shl ebx, 4
    add ebx, tr_pth
    ; Copy the real directory name (not the typed casing) into the prompt.
    mov esi, edi
    mov edi, ebx
    mov ecx, 15
    cld
    rep movsb
    mov byte [edi], 0
    inc byte [tr_dep]
    ret
.np:mov al, 1
    jmp tr_msg

cmd_md:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t1
    call tr_prot
    jc tr_den
    mov esi, tr_t1
    call dir_mkdir
    jc .cant
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.cant:
    mov al, 6
    jmp tr_msg

cmd_rd:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t1
    call tr_prot
    jc tr_den
    mov esi, tr_t1
    call dir_find
    jc .nf
    cmp byte [edi + 15], 1
    jne .nf
    call dir_last_id
    call dir_has_child
    jc .ne
    mov esi, tr_t1
    call file_delete
    jc .nf
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.nf:mov al, 1
    jmp tr_msg
.ne:mov al, 7
    jmp tr_msg

cmd_del:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t1
    call tr_prot
    jc tr_den
    mov esi, tr_t1
    call dir_find
    jc .nf
    cmp byte [edi + 15], 1
    je .nf
    mov esi, tr_t1
    call file_delete
    jc .nf
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.nf:mov al, 2
    jmp tr_msg

cmd_ren:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .bad
    mov edi, tr_t2
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t1
    call tr_prot
    jc tr_den
    mov esi, tr_t2
    call tr_prot
    jc tr_den
    mov esi, tr_t1
    call dir_find
    jc .nf
    mov esi, tr_t1
    mov edx, tr_t2
    call dir_rename
    jc .used
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.nf:mov al, 2
    jmp tr_msg
.used:
    mov al, 5
    jmp tr_msg

cmd_copy:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .bad
    mov edi, tr_t2
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t2
    call tr_prot
    jc tr_den
    mov esi, tr_t1
    call dir_find
    jc .nf
    cmp byte [edi + 15], 1
    je .nf
    mov esi, tr_t2
    call dir_find
    jnc .used
    mov esi, tr_t1
    call file_read
    jc .nf
    mov ecx, eax
    mov esi, tr_t2
    call file_write
    jc .cant
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.nf:mov al, 2
    jmp tr_msg
.used:
    mov al, 5
    jmp tr_msg
.cant:
    mov al, 6
    jmp tr_msg

cmd_type:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .bad
    call tr_fs
    jc .r
    mov esi, tr_t1
    call dir_find
    jc .nf
    cmp byte [edi + 15], 1
    je .nf
    mov esi, tr_t1
    call file_read
    jc .nf
    cmp eax, 3000
    jbe .ok
    mov eax, 3000
.ok:mov ecx, eax
    mov esi, DATA_BUF
.l: test ecx, ecx
    jz .e
    lodsb
    dec ecx
    cmp al, 10
    je .p
    cmp al, 32
    jb .l
    CHKHI al, .l
.p: call tr_ch
    jmp .l
.e: cmp dword [tr_col], 0
    je .r
    jmp tr_nl
.r: ret
.bad:
    mov al, 0
    jmp tr_msg
.nf:mov al, 2
    jmp tr_msg

; Тело окна: чёрное поле и текст
tr_box:
    add eax, [tr_x]
    add ebx, [tr_y]
    mov [r_x], eax
    mov [r_y], ebx
    mov [r_w], ecx
    mov [r_h], edx
    jmp fill_rect

tr_glyph:
    pushad
    movzx eax, al
    shl eax, 4
    add eax, [0x500]
    mov ebp, eax
    xor ebx, ebx
.row:
    movzx edx, byte [ebp + ebx]
    test edx, edx
    jz .nr
    xor ecx, ecx
.c: cmp ecx, 8
    jae .nr
    mov eax, 7
    sub eax, ecx
    bt edx, eax
    jnc .n1
    mov esi, ecx
.r1:inc ecx
    cmp ecx, 8
    jae .e1
    mov eax, 7
    sub eax, ecx
    bt edx, eax
    jc .r1
.e1:mov eax, [tr_gx]
    add eax, esi
    mov [r_x], eax
    mov eax, [tr_gy]
    add eax, ebx
    mov [r_y], eax
    mov eax, ecx
    sub eax, esi
    mov [r_w], eax
    mov dword [r_h], 1
    call fill_rect
    jmp .c
.n1:inc ecx
    jmp .c
.nr:inc ebx
    cmp ebx, 16
    jb .row
    popad
    ret

; Сколько строк видно (tr_vr) и какая строка буфера сверху -> eax
tr_lay:
    mov eax, [tr_ht]
    sub eax, 98
    shr eax, 5
    mov [tr_vr], eax
    mov eax, [tr_ln]
    inc eax
    sub eax, [tr_vr]
    jns .r
    xor eax, eax
.r: ret

; Перерисовать одну строку буфера eax (если она видна)
tr_drow:
    pushad
    cmp eax, [tr_ln]
    ja .e
    mov ebx, eax
    sub ebx, [tr_fl]
    jb .e
    cmp ebx, [tr_vr]
    jae .e
    mov [tr_rl], eax
    shl ebx, 5
    add ebx, 86
    mov [tr_ry], ebx
    mov dword [r_c], C_WHITE
    mov eax, 4
    mov ecx, [tr_w]
    sub ecx, 8
    mov edx, 32
    call tr_box
    mov eax, [tr_rl]
    imul eax, TR_W
    lea esi, [TR_BUF + eax]
    mov edi, tr_row
    mov ecx, TR_C
    cld
    rep movsb
    mov byte [edi], 0
    mov eax, [tr_ry]
    add eax, [tr_y]
    mov [t_y], eax
    mov eax, [tr_x]
    add eax, 10
    mov [t_x], eax
    mov dword [r_c], C_BLACK
    mov esi, tr_row
    call draw_big
    call tr_selection_overlay
    mov eax, [tr_rl]
    call tr_caret_position
    cmp eax, [tr_rl]
    jne .e
    cmp byte [tr_foc], 0
    je .e
    mov ebx, [tr_ry]
    add ebx, 28
    mov eax, edx
    shl eax, 4
    add eax, 10
    mov ecx, 16
    mov edx, 3
    mov dword [r_c], C_BLACK
    call tr_box
.e: popad
    ret

; Draw a visible selection over the currently typed command (Ctrl+A).
; This phase intentionally does not select historical output.
tr_selection_overlay:
    pushad
    cmp byte [tr_selected], 0
    je .out
    xor ebp, ebp
.next:
    movzx eax, byte [tr_inlen]
    cmp ebp, eax
    jae .out
    movzx eax, byte [tr_sel_a]
    movzx edx, byte [tr_sel_b]
    cmp eax, edx
    jbe .ordered
    xchg eax, edx
.ordered:
    cmp ebp, eax
    jb .skip
    cmp ebp, edx
    jae .skip
    mov eax, [tr_startcol]
    add eax, ebp
    xor edx, edx
    mov ecx, TR_C
    div ecx
    add eax, [tr_startln]
    cmp eax, [tr_rl]
    jne .skip
    ; edx = screen column within this display row
    mov eax, edx
    shl eax, 4
    add eax, 10
    mov [tr_selx], eax
    mov ebx, [tr_ry]
    mov dword [r_c], C_BLACK
    mov ecx, 16
    mov edx, 32
    call tr_box
    mov eax, [tr_x]
    add eax, [tr_selx]
    mov [t_x], eax
    mov eax, [tr_y]
    add eax, [tr_ry]
    mov [t_y], eax
    mov al, [tr_in + ebp]
    mov [tr_onechar], al
    mov byte [tr_onechar + 1], 0
    mov dword [r_c], C_WHITE
    mov esi, tr_onechar
    call draw_big
.skip:
    inc ebp
    jmp .next
.out:
    popad
    ret

tr_body:
    cmp byte [tv_active], 0
    jne tv_draw
    pushad
    mov dword [r_c], C_WHITE
    mov eax, 4
    mov ebx, 82
    mov ecx, [tr_w]
    sub ecx, 8
    mov edx, [tr_ht]
    sub edx, 86
    call tr_box
    call tr_lay
    mov [tr_fl], eax
    xor ebx, ebx
.l: cmp ebx, [tr_vr]
    jae .e
    mov eax, [tr_fl]
    add eax, ebx
    call tr_drow
    inc ebx
    jmp .l
.e: popad
    ret

; После набора одного знака: если ничего не сдвинулось - только две последние строки
tr_upd:
    cmp byte [tv_active], 0
    jne tv_draw
    pushad
    call tr_lay
    cmp eax, [tr_fl]
    jne .full
    mov eax, [tr_ln]
    test eax, eax
    jz .a
    dec eax
    call tr_drow
    inc eax
.a: call tr_drow
    popad
    ret
.full:
    popad
    jmp tr_body

tr_draw:
    pushad
    mov eax, [tr_x]
    mov [cw_x], eax
    mov eax, [tr_y]
    mov [cw_y], eax
    mov dword [r_c], C_BLACK
    mov eax, 8
    mov ebx, 8
    mov ecx, [tr_w]
    mov edx, [tr_ht]
    call tr_box
    xor eax, eax
    xor ebx, ebx
    call tr_box
    mov dword [r_c], C_WHITE
    mov eax, 2
    mov ebx, 2
    mov ecx, [tr_w]
    sub ecx, 4
    mov edx, [tr_ht]
    sub edx, 4
    call tr_box
    mov dword [r_c], C_BLACK
    mov eax, 2
    mov ebx, 40
    mov ecx, [tr_w]
    sub ecx, 4
    mov edx, 2
    call tr_box
    mov eax, 2
    mov ebx, 80
    mov ecx, [tr_w]
    sub ecx, 4
    mov edx, 2
    call tr_box
    mov esi, s_trt
    call strlen
    imul ecx,[VID_GLYPH_W]
    mov eax, [tr_w]
    sub eax, ecx
    shr eax, 1
    and eax, -8
    add eax, [tr_x]
    mov [t_x], eax
    mov eax, [tr_y]
    add eax, 4
    mov [t_y], eax
    mov dword [r_c], C_BLACK
    mov esi, s_trt
    call draw_big
    call tr_title_draw
    call tr_body
    mov eax, [tr_x]
    mov ebx, [tr_y]
    movzx edi, byte [tr_menu]
    call wm_file
    cmp byte [tr_menu], 0
    je .nm
    mov eax, [tr_x]
    mov ebx, [tr_y]
    call wm_menu
.nm:popad
    ret

; Под мышью окно Terminal? CF = 1: да, al = 217..220
tr_hit:
    push ebx
    push esi
    push edi
    mov esi, [m_x]
    sub esi, [tr_x]
    jl .no
    mov edi, [m_y]
    sub edi, [tr_y]
    jl .no
    mov eax, [tr_w]
    cmp esi, eax
    ja .no
    mov ebx, [tr_ht]
    cmp edi, ebx
    ja .no
    push eax
    mov dl, [tr_menu]
    call wm_hit                         ; кнопка File (221) и пункт Exit (222)
    test al, al
    jz .nw
    add al, 220
    add esp, 4
    jmp .y
.nw:pop eax
    sub eax, 18
    cmp esi, eax
    jb .a
    sub ebx, 18
    cmp edi, ebx
    jb .a
    mov al, 220
    jmp .y
.a: mov eax, [tr_w]
    sub eax, 32
    cmp esi, eax
    jb .b
    add eax, 24
    cmp esi, eax
    ja .b
    cmp edi, 8
    jb .b
    cmp edi, 30
    ja .b
    mov al, 217
    jmp .y
.b: cmp edi, 2
    jb .z
    cmp edi, 36
    ja .z
    mov eax, [tr_w]
    sub eax, 36
    cmp esi, eax
    ja .z
    cmp esi, 4
    jb .z
    mov al, 218
    jmp .y
.z: mov al, 220
.y: stc
    jmp .o
.no:clc
.o: pop edi
    pop esi
    pop ebx
    ret


tr_press:
    mov byte [tr_foc], 1
    cmp al, 221                         ; File
    jne .f1
    xor byte [tr_menu], 1
    jmp redraw
.f1:cmp al, 222                         ; Exit в меню File
    jne .f2
    jmp tr_exit
.f2:cmp byte [tr_menu], 0               ; нажали мимо меню - оно закрывается
    je .f3
    mov byte [tr_menu], 0
    push eax
    call redraw
    pop eax
.f3:cmp al, 217
    jne .a
    mov byte [d2_tr], 0
    mov byte [tr_foc], 0
    jmp redraw
.a: cmp al, 218
    jne .b
    mov bl, 1
    mov byte [d_ctx], 8
    jmp drag_start
.b: cmp al, 219
    jne .c
    mov bl, 6
    mov byte [d_ctx], 8
    jmp drag_start
.c: call tr_mouse_down
    jmp tr_body

; Команды старого текстового Floppy 1.1
cmd_about:
    mov esi, s_tfa1
    call tr_say
    mov esi, s_tfa2
    jmp tr_say

cmd_credits:
    mov esi, s_tfc1
    call tr_say
    mov esi, s_tfc2
    call tr_say
    mov esi, s_tfc3
    call tr_say
    mov esi, s_tfc4
    call tr_say
    mov esi, s_tfc5
    jmp tr_say

cmd_panic:                              ; экран смерти по команде
    mov eax, 0xFF
    jmp kpanic2

cmd_reboot:
    mov al, 0xFE
    out 0x64, al
    jmp $

; disk O - перейти на диск
cmd_disk:
    cmp byte [esi], 0
    je tv_bad_args
    lea edi, [esi + 1]
    cmp byte [edi], ':'
    jne .spaces
    inc edi
.spaces:
    cmp byte [edi], ' '
    jne .end
    inc edi
    jmp .spaces
.end:
    cmp byte [edi], 0
    je tr_drive
    jmp tv_bad_args

; disks - какие диски есть
cmd_disks:
    mov dword [tr_i], 0
.l: cmp dword [tr_i], DT_N
    jae .e
    imul eax, [tr_i], DT_ESZ
    mov al, [dtab + eax]
    test al, al
    jz .next
    push eax
    mov esi, s_tfdk
    call tr_puts_ui
    pop eax
    call tr_ch
    mov eax, [tr_i]
    call fs_setdisk
    jnc .ok
    cmp byte [lst_st], 3
    je .ok
    mov esi, s_tfnone
    call tr_puts_ui
.ok:call tr_nl
.next:
    inc dword [tr_i]
    jmp .l
.e: ret

; dos mode / dos mode-no
cmd_dos:
    mov esi, [tr_arg]
    mov edi, esi
.lw:mov al, [edi]
    test al, al
    jz .c
    cmp al, 'A'
    jb .nx
    cmp al, 'Z'
    ja .nx
    add al, 32
    mov [edi], al
.nx:inc edi
    jmp .lw
.c: mov edi, s_tfmode
    call tr_seq
    jne .c2
    mov byte [tr_mode], 1
    mov esi, s_tfdon
    jmp tr_say
.c2:mov edi, s_tfmno
    call tr_seq
    jne .bad
    mov byte [tr_mode], 0
    mov esi, s_tfdoff
    jmp tr_say
.bad:
    mov al, 0
    jmp tr_msg

; run имя: запустить программу или открыть файл из текущей папки
cmd_run:
    mov esi, [tr_arg]
    call tr_app_name
    jc .file
    call tv_find_app
    jc .file
    cmp dword [edi + 4], cal_open
    je tr_run_calendar
.file:
    mov esi, [tr_arg]
    mov edi, tr_t1
    call tr_tok
    jc .nf
    mov [tr_comargs], esi
    call tr_fs
    jc .r
    mov esi, tr_t1
    call dir_find
    jc .nf
    cmp byte [edi + 15], 1
    je .nf
    mov esi, tr_t1
    mov edx, [tr_comargs]
    mov al, [tr_dsk]
    call com_try_open
    jnc .r
    mov edi, tr_runs                    ; программы Floppy
    xor ebx, ebx
.l: cmp byte [edi], 0
    je .doc
    mov esi, tr_t1
    call tr_seq
    je .hit
.s: mov al, [edi]
    inc edi
    test al, al
    jnz .s
    inc ebx
    jmp .l
.hit:
    mov byte [tr_foc], 0
    cmp ebx, 9
    jae .doc
    cmp byte [tr_rhid + ebx], 0         ; программа на весь экран - терминал прячется
    je .go
    call tr_hide
.go:jmp [tr_rjmp + ebx * 4]
.doc:                                   ; документы: .txt - FloText, .pcf - FloPaint, .sga - itge
    mov esi, tr_t1
    xor ecx, ecx
.e: cmp byte [esi + ecx], 0
    je .ee
    inc ecx
    jmp .e
.ee:cmp ecx, 5
    jb .nf
    mov eax, [esi + ecx - 4]
    or eax, 0x20202000
    cmp eax, 0x7478742E
    je .hd
    cmp eax, 0x6663702E
    je .hd
    cmp eax, 0x6167732E
    jne .nf
.hd:call tr_hide
    movzx edx, word [tr_fs3par]
    mov [fs3_folder_id], edx
    cmp eax, 0x7478742E
    jne .d1
    mov al, [tr_dsk]
    jmp text_open_named
.d1:cmp eax, 0x6663702E
    jne .d2
    mov al, [tr_dsk]
    jmp paint_open_named
.d2:cmp eax, 0x6167732E
    jne .d3
    call itge_open
    mov esi, tr_t1
    movzx edx, word [tr_fs3par]
    mov [fs3_folder_id], edx
    mov al, [tr_dsk]
    jmp itge_open_named
.d3:
.nf:mov al, 2
    jmp tr_msg
.r: ret
.self:
    mov byte [tr_foc], 1
    ret

.tm:cmp byte [d2_tm], 0
    jne .r
    jmp tm_toggle

tr_hide:
    mov byte [d2_tr], 0
    mov byte [tr_foc], 0
    mov byte [tr_hid], 1
    ret


d2_tr       db 0
tr_hid      db 0
tr_comargs dd 0
tr_menu     db 0
tr_mode     db 0                        ; 0 - команды Floppy, 1 - команды DOS
tr_foc      db 0
tr_selected db 0                      ; selected range of current command line
tr_sel_drag db 0
tr_sel_a db 0
tr_sel_b db 0
tr_tmplen dd 0
tr_tmp equ TR_INPUT + 2 * TR_INPUT_SIZE
tr_startln dd 0                       ; first input character after prompt
tr_startcol dd 0
tr_selx dd 0
tr_onechar db 0, 0
tr_x        dd 120                      ; x, y, w, h подряд: swap_ctx таскает окно
tr_y        dd 100
tr_w        dd 552
tr_ht       dd 398
tr_ln       dd 0
tr_width    dd TR_C
tr_discarded dd 0                       ; number of lines evicted from the buffer
tr_banner_rows dd 0                     ; first non-welcome row in the transcript
tr_col      dd 0
tr_inlen    db 0
tr_dsk      db 0
tr_par      db 0
tr_dep      db 0
tr_stk      equ KBSS
tr_pth      equ KBSS + 8
tr_in       equ TR_INPUT
tr_last     equ TR_INPUT + TR_INPUT_SIZE
tr_row      equ KBSS + 296
tr_t1       equ KBSS + 336
tr_t2       equ KBSS + 352
tr_nb       equ KBSS + 368
tr_lb       equ KBSS + 384
tr_arg      dd 0
tr_cmd      dd 0
tr_len      dd 0
tr_tp       dd 0
tr_i        dd 0
tr_cur      dd 0
tr_tg       dd 0
tr_gx       dd 0
tr_gy       dd 0
tr_vc       dd 0
tr_vr       dd 0
tr_fl       dd 0
tr_rl       dd 0
tr_ry       dd 0
tr_fs3par   dw 0
tr_fs3stk   times 8 dw 0
s_sys_help     db "sys info - show hardware", 0
s_sys_usage    db "Usage: sys info", 0
s_sys_cpu      db "CPU:", 0
s_sys_ram      db "RAM (BIOS): ", 0
s_sys_mib      db " MiB (approx.)", 0
s_sys_extended db " KiB extended", 0
s_sys_unknown  db "unknown", 0
s_sys_video    db "Display: 800x600, 16 colors", 0
s_trt       db "Terminal", 0
s_trban     db "Floppy 1.1 Terminal", 0
s_trhint    db "Type help", 0
s_trbad     db "Bad command or file name", 0
s_trnp      db "Path not found", 0
s_trnf      db "File not found", 0
s_trden     db "Access denied", 0
s_trnd      db "Drive not ready", 0
s_trused    db "Name is already used", 0
s_trcant    db "Can't create it", 0
s_trne      db "Folder is not empty", 0
s_trdir     db "Directory of ", 0
s_trempty   db "(empty)", 0
s_trdt      db "<DIR>", 0
s_trb       db " bytes", 0
s_tri       db " item(s)", 0
s_trfl      db "flopsys", 0
s_trh1      db "dir cd md rd del ren copy edit", 0
s_trh2      db "type echo date ver clear exit", 0
s_trh3      db "disk X - change the disk", 0
s_trh4      db "echo text > name - new file", 0
%macro TC 2
    db %1, 0
    dd %2
%endmacro
tr_common:
    TC "clear", cmd_cls
    TC "ver", cmd_ver
    TC "about", cmd_about
    TC "credits", cmd_credits
    TC "time", cmd_time
    TC "date", cmd_date
    TC "reboot", cmd_reboot
    TC "exit", cmd_shell_exit
    TC "create", tv_create
    TC "edit", cmd_edit
    TC "disk", cmd_disk
    db 0
tr_tab:
    TC "sys", cmd_sys
    TC "help", cmd_help
    TC "cls", cmd_cls
    TC "echo", cmd_echo
    TC "dir", cmd_dir
    TC "ls", cmd_dir
    TC "cd", cmd_cd
    TC "md", cmd_md
    TC "mkdir", cmd_md
    TC "rd", cmd_rd
    TC "rmdir", cmd_rd
    TC "del", cmd_del
    TC "erase", cmd_del
    TC "ren", cmd_ren
    TC "rename", cmd_ren
    TC "copy", cmd_copy
    TC "type", cmd_type
    TC "tvos", tv_enter
    TC "dos", cmd_dos
    db 0
tr_runs     db "FloText.sys", 0, "FloFile.sys", 0, "FloCalc.sys", 0, "FloPaint.sys", 0, "FloTasks.sys", 0
            db "FloItge.sys", 0, "FloClock.sys", 0, "FloTerm.sys", 0, "boil.sys", 0, "FloBoil.sys", 0
            db 0
tr_rhid     db 1, 1, 1, 1, 1, 1, 1, 0, 1, 1
tr_rjmp     dd text_open, files_open, calc_open, paint_open, cmd_run.tm, itge_open, ck_open, cmd_run.self, boil_open, boil_open
tr_dm       dd s_trbad, s_trnp, s_trnf, s_trden, s_trnd, s_trused, s_trcant, s_trne
s_trwel     db "Welcome to Floppy 1.1", 0
s_trfv      db "Floppy 1.1", 0
s_trfp      db ":> ", 0
s_trff      db "Files on disk:", 0
s_trfd      db "folder", 0
s_tfa1      db "Floppy 1.1 - 32-bit OS", 0
s_tfa2      db "written in Assembly", 0
s_tfc1      db "I am the developer of Floppy 1.1", 0
s_tfc2      db "and I respect everyone who", 0
s_tfc3      db "has downloaded the code -", 0
s_tfc4      db "after all, this is the", 0
s_tfc5      db "first truly working OS.", 0
s_tfdk      db "Disk ", 0
s_tfnone    db " - none", 0
s_tfmode    db "mode", 0
s_tfmno     db "mode-no", 0
s_tfdon     db "DOS mode", 0
s_tfdoff    db "Floppy mode", 0
s_tfh1      db "dir cd disk disks run edit", 0
s_tfh2      db "create delf echo clear time date", 0
s_tfh3      db "ver about credits reboot exit", 0
s_tfh4      db "dos mode - DOS commands", 0
s_trh5      db "dos mode-no - Floppy commands", 0
tr_ftab:
    TC "sys", cmd_sys
    TC "help", cmd_help
    TC "clr", cmd_cls
    TC "echo", cmd_echo
    TC "dir", cmd_dir
    TC "cd", cmd_cd
    TC "disks", cmd_disks
    TC "run", cmd_run
    TC "delf", cmd_del
    TC "panic", cmd_panic
    TC "tvos", tv_enter
    TC "dos", cmd_dos
    db 0

; Same captured title-button feedback used by Clock and other native windows.
tr_title_draw:
    pushad
    xor edi,edi
    cmp byte [dk_confirm],0
    jne .draw
    cmp byte [title_down],217
    jne .draw
    cmp byte [t_id],217
    jne .draw
    inc edi
.draw:
    mov eax,[tr_x]
    add eax,[tr_w]
    sub eax,32
    mov ebx,[tr_y]
    add ebx,8
    call xbtn
    popad
    ret
