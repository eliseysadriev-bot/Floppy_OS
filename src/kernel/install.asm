; Установка Floppy 1.1 на другой диск. Подключается из kernel32.asm
; Disk I is reserved for read-only FAT12 input and is never an install target.
; Управление мышью, стрелками и Enter. Шаги: приветствие, выбор диска, "всё сотрётся?", копирование, перезагрузка.
IST_DIR equ 0x3F0000                    ; FSM3 catalog snapshot (64 KiB)
IST_MAP equ 0x3E0000                    ; source directory ID -> destination ID (words)
IST_DONE equ 0x3E1000                   ; completed source entries
IST_SYS equ 512                         ; столько секторов в начале диска занимает система

; При запуске: нужна ли установка
ist_check:
    pushad
    movzx eax, byte [0x4F1]             ; меню загрузки записало, с какого диска грузимся
    test al, al
    jz .c
    cmp al, 0x80
    jne .r                              ; загрузились с диска, куда Floppy уже поставили
.c: mov eax, 480                        ; пометка: диск C выбран главным, остальные очищены
    mov dl, 0
    mov ebx, DATA_BUF
    call ist_rd
    jc .nm
    cmp dword [DATA_BUF], 'CMAN'
    je .r
.nm:mov ebx, 1
.l: cmp byte [dk_present + ebx], 0
    je .n
    mov eax, 313
    mov dl, bl
    mov ebx, DATA_BUF
    call ist_rd
    movzx ebx, dl
    jc .n
    cmp dword [DATA_BUF], 'FSYS'
    je .r                               ; уже установлено
.n: inc ebx
    cmp ebx, 2
    jb .l
    mov byte [d2_ist], 1
    mov byte [ist_st], 1
    mov byte [ist_sel], 0
.r: popad
    ret

; Сектор eax диска dl (0 C, 1 O, 2 I) в ebx / из ebx. CF = ошибка
ist_rd:
    mov [cur_drive], dl
    mov dword [cur_base], 0
    mov dword [cur_size], 0
    jmp lba_read
ist_wr:
    mov [cur_drive], dl
    mov dword [cur_base], 0
    mov dword [cur_size], 0
    jmp lba_write

; Сколько пунктов на этом шаге -> eax
ist_nopt:
    movzx eax, byte [ist_st]
    movzx eax, byte [ist_ntab + eax]
    cmp byte [ist_st], 2
    jne .r
    movzx eax, byte [ist_ndk]
.r: ret

 ; Keyboard and mouse share explicit answer selection and confirmation.
ist_key:
    cmp byte [ist_st], 11
    je ist_tz_key
    pushad
    cmp byte [ist_st], 4
    je .done
    cmp al, 0x90
    je .up
    cmp al, 0x91
    je .down
    cmp al, 13
    jne .done
    cmp byte [ist_st], 5
    je .reboot
    cmp byte [ist_st], 8
    jne .answer
.reboot:
    call ist_reboot
.answer:
    cmp byte [ist_st], 6
    jne .has_answer
    call ist_back
    jmp .draw
.has_answer:
    cmp byte [ist_answered], 0
    jne .confirm
    call ist_nopt
    test eax, eax
    jz .done
    call ist_select_current
    jmp .draw
.confirm:
    call ist_confirm
    jmp .draw
.up:
    call ist_nopt
    test eax, eax
    jz .done
    cmp byte [ist_answered], 0
    je .select
    cmp byte [ist_sel], 0
    je .select
    dec byte [ist_sel]
    jmp .select
.down:
    call ist_nopt
    test eax, eax
    jz .done
    cmp byte [ist_answered], 0
    je .select
    movzx ebx, byte [ist_sel]
    inc ebx
    cmp ebx, eax
    jae .select
    mov [ist_sel], bl
.select:
    call ist_select_current
.draw:
    mov byte [ist_press], 0
    mov byte [ist_hover], 0
    mov byte [cu_kind], 0
    call ist_draw
.done:
    popad
    ret

; Remember selections separately from defaults, so Next starts disabled.
ist_select_current:
    push eax
    push ebx
    movzx eax, byte [ist_st]
    mov bl, [ist_sel]
    mov [ist_saved+eax], bl
    mov byte [ist_chosen+eax], 1
    mov byte [ist_answered], 1
    pop ebx
    pop eax
    ret

ist_restore_choice:
    mov byte [ist_tz_open], 0
    mov byte [ist_tz_drag], 0
    movzx eax, byte [ist_st]
    mov bl, [ist_chosen+eax]
    mov [ist_answered], bl
    test bl, bl
    jnz .saved
    cmp eax, 11
    jne .done
    call ist_select_current
    ret
.saved:
    mov bl, [ist_saved+eax]
    mov [ist_sel], bl
.done:
    ret

ist_confirm:
    cmp byte [ist_answered], 0
    je .done
    ; A previous confirmation must never approve a different destination.
    cmp byte [ist_st], 2
    jne .enter
    mov byte [ist_chosen+3], 0
    mov byte [ist_chosen+7], 0
.enter:
    call ist_enter
    call ist_restore_choice
.done:
    ret

ist_back_allowed:
    movzx eax, byte [ist_st]
    mov al, [ist_previous+eax]
    test al, al
    ret

ist_back:
    call ist_back_allowed
    jz .done
    cmp al, 2
    jne .previous
    call ist_disks
    jmp .restore
.previous:
    mov [ist_st], al
.restore:
    call ist_restore_choice
    mov byte [ist_press], 0
    mov byte [ist_hover], 0
.done:
    ret

ist_enter:
    movzx eax, byte [ist_st]
    movzx ebx, byte [ist_sel]
    mov byte [ist_sel], 0
    cmp eax, 9
    jne .n9
    mov [kb_ru], bl                     ; раскладка
    mov byte [ist_st], 10
    mov al, [ui_ru]
    mov [ist_sel], al
    ret
.n9:cmp eax, 10
    jne .n10
    mov [ui_ru], bl                     ; язык
    mov byte [ist_st], 11
    mov byte [ist_sel], 15              ; UTC+3, Москва
    ret
.n10:cmp eax, 12
    je .n12
    cmp eax, 11
    jne .n11
    sub bl, 12                          ; часовой пояс
    mov [tz_off], bl
    mov byte [ist_st], 12
    ret
.n12:
    mov [tv_startup], bl
    mov byte [ist_st], 13
    mov al, [app_profile]
    mov [ist_sel], al
    ret
.n11:
    cmp eax, 13
    jne .not_profile
    mov [app_profile], bl
    call app_apply
    mov al, [ist_nx]
    mov [ist_st], al
    ret
.not_profile:
    cmp eax, 1
    jne .s2
    test ebx, ebx
    jnz ist_reboot                      ; No: назад в серое меню
    jmp ist_disks
.s2:cmp eax, 2
    jne .s3
    cmp bl, [ist_ndk]
    jae .back
    mov al, [ist_dk + ebx]
    mov [ist_tg], al
    movzx eax, al
    test eax, eax
    jnz .nc
    mov byte [ist_nx], 7                ; C главным: остальные диски очистятся
    jmp ist_reg
.nc:cmp dword [dk_total + eax * 4], 2048
    jb .small
    mov byte [ist_nx], 3
    jmp ist_reg
.small:
    mov esi, s_ist_sm
    jmp ist_fail
.back:
    mov byte [ist_st], 1
    ret
.s3:cmp eax, 3
    jne .s5
    test ebx, ebx
    jnz ist_disks                       ; No: выбрать другой диск
    jmp ist_run
.s5:cmp eax, 7
    jne .s8
    test ebx, ebx
    jnz ist_disks                       ; No: выбрать другой диск
    jmp ist_runc
.s8:cmp eax, 8
    je ist_reboot
    cmp eax, 5
    je ist_reboot
    jmp ist_disks                       ; после ошибки - снова выбор диска

; После выбора диска: раскладка, язык, часовой пояс, потом шаг ist_nx
ist_reg:
    mov byte [ist_st], 9
    mov al, [kb_ru]
    mov [ist_sel], al
    ret

; Настройки раскладки, языка и часового пояса записываются на новый главный диск
ist_setg:
    push eax
    mov al, [sys_dsk]
    push eax
    mov al, [ist_tg]
    mov [sys_dsk], al
    call app_sync_files
    jc .failed
    call st_save
    pop eax
    mov [sys_dsk], al
    pop eax
    clc
    ret
.failed:
    pop eax
    mov [sys_dsk], al
    pop eax
    stc
    ret

ist_reboot:
    mov al, 0xFE
    out 0x64, al
    jmp $

; Список дисков, куда можно ставить
ist_disks:
    mov byte [ist_st], 2
    mov byte [ist_ndk], 0
    xor ebx, ebx                        ; C тоже в списке
.l: cmp byte [dk_present + ebx], 0
    je .n
    movzx eax, byte [ist_ndk]
    mov [ist_dk + eax], bl
    inc byte [ist_ndk]
.n: inc ebx
    cmp ebx, 2
    jb .l
    ret

ist_fail:
    mov [ist_err], esi
    mov byte [ist_st], 6
    mov byte [ist_sel], 0
    ret

; Установка: система (первые 512 секторов), потом новый формат диска и все папки и файлы диска C
ist_run:
    mov byte [ist_st], 4
    mov dword [ist_pct], 0
    mov dword [ist_name], s_ist_sys
    call ist_draw
    xor ebp, ebp                        ; сектор
.sys:
    mov ecx, 64                         ; кусками по 64 сектора
    mov ebx, DATA_BUF
    mov eax, ebp
.rd:mov dl, 0
    call ist_rd
    jc .err
    inc eax
    add ebx, 512
    loop .rd
    mov ecx, 64
    mov ebx, DATA_BUF
    mov eax, ebp
.wr:mov dl, [ist_tg]
    call ist_wr
    jc .err
    inc eax
    add ebx, 512
    loop .wr
    add ebp, 64
    mov eax, ebp
    imul eax, 30
    shr eax, 9
    mov [ist_pct], eax
    call ist_bar
    cmp ebp, IST_SYS
    jb .sys
    movzx eax, byte [ist_tg]            ; новая файловая система на весь диск
    call fs_setdisk
    call fs3_format
    jc .err
    xor eax, eax                        ; каталог диска C
    call fs_setdisk
    jc .err
    call fs3_catalog_count
    jc .err
    mov ecx, FS3_DIRN
    mov eax, [fs_dir]
    mov ebx, IST_DIR
.read_catalog:
    call lba_read
    jc .err
    inc eax
    add ebx, 512
    loop .read_catalog
    mov edi, IST_MAP
    mov ecx, (IST_DONE + 1024 - IST_MAP) / 4
    xor eax, eax
    cld
    rep stosd
    mov esi, IST_DIR
    mov ecx, 1024
    xor edx, edx
.count:
    cmp byte [esi + 24], 1
    jb .next_count
    cmp byte [esi + 24], 2
    ja .next_count
    call ist_catalog_live
    jc .next_count
    call app_catalog_allowed
    jnc .next_count
    inc edx
.next_count:
    add esi, 64
    loop .count
    mov [ist_tot], edx
    mov dword [ist_cnt], 0
.pass:
    mov byte [ist_prog], 0
    mov dword [ist_i], 0
.entry:
    mov eax, [ist_i]
    cmp eax, 1024
    jae .pass_end
    cmp byte [IST_DONE + eax], 0
    jne .next
    shl eax, 6
    lea esi, [IST_DIR + eax]
    cmp byte [esi + 24], 1
    jb .next
    cmp byte [esi + 24], 2
    ja .next
    call ist_catalog_live
    jc .skip_package_file
    call app_catalog_allowed
    jnc .skip_package_file
    movzx eax, word [esi + 26]
    movzx edx, word [IST_MAP + eax * 2]
    test eax, eax
    jz .parent
    test edx, edx
    jz .next
.parent:
    mov [ist_name], esi
    mov [ist_np], edx
    cmp byte [esi + 24], 2
    je .directory
    mov bh, [ist_tg]
    xor bl, bl
    mov ch, 1
    call fs3_paste_from
    jc .full
    jmp .metadata
.directory:
    mov al, [ist_tg]
    call fs_setdisk
    jc .err
    mov edx, [ist_np]
    mov [fs3_folder_id], edx
    call fs3_mkdir_root
    jc .full
.metadata:
    mov esi, [ist_name]
    mov edx, [ist_np]
    mov [fs3_folder_id], edx
    call fs3o_find
    jc .err
    mov ebx, [ist_i]
    lea ecx, [eax + 1]
    cmp byte [edi + 24], 2
    jne .dates
    mov [IST_MAP + ebx * 2 + 2], cx
.dates:
    mov ecx, [esi + 28]
    mov [edi + 28], ecx
    mov ecx, [esi + 32]
    mov [edi + 32], ecx
    call fs3o_commit
    jc .err
    mov eax, [ist_i]
    mov byte [IST_DONE + eax], 1
    mov byte [ist_prog], 1
    inc dword [ist_cnt]
    mov eax, [ist_cnt]
    imul eax, 70
    xor edx, edx
    div dword [ist_tot]
    add eax, 30
    mov [ist_pct], eax
    call ist_bar
.skip_package_file:
    mov eax, [ist_i]
    mov byte [IST_DONE + eax], 1
.next:
    inc dword [ist_i]
    jmp .entry
.pass_end:
    mov eax, [ist_cnt]
    cmp eax, [ist_tot]
    je .done
    cmp byte [ist_prog], 0
    jne .pass
    jmp .err
.done:
    call ist_setg
    jc .err
    call ata_flush
    mov dword [fs3_folder_id], 0
    mov byte [ist_st], 5
    mov byte [ist_sel], 0
    ret
.full:
    mov dword [fs3_folder_id], 0
    mov esi, s_ist_full
    jmp ist_fail
.err:
    mov dword [fs3_folder_id], 0
    mov esi, s_ist_dsk
    jmp ist_fail

; C is primary: clear and format O only, never the input disk I.

ist_runc:
    mov byte [ist_st], 4
    mov dword [ist_pct], 0
    mov dword [ist_name], s_ist_clr
    call ist_draw
    mov edi, DATA_BUF
    mov ecx, 64 * 512 / 4
    xor eax, eax
    rep stosd
    mov byte [ist_ci], 1
.dk:movzx edx, byte [ist_ci]
    cmp byte [dk_present + edx], 0
    je .nd
    xor ebp, ebp
.ch:mov ecx, 64
    mov ebx, DATA_BUF
    mov eax, ebp
.wr:movzx edx, byte [ist_ci]
    call ist_wr
    jc .err
    inc eax
    add ebx, 512
    loop .wr
    add ebp, 64
    cmp ebp, IST_SYS
    jb .ch
    movzx eax, byte [ist_ci]
    call fs_setdisk
    call fs3_format
    jc .err
.nd:movzx eax, byte [ist_ci]
    imul eax, 100
    mov [ist_pct], eax
    call ist_bar
    inc byte [ist_ci]
    cmp byte [ist_ci], 2
    jb .dk
    mov dword [ist_pct], 100
    call ist_bar
    call ist_setg
    jc .err
    mov dword [DATA_BUF], 'CMAN'        ; пометка на диске C, чтобы окно установки не появлялось снова
    mov eax, 480
    mov dl, 0
    mov ebx, DATA_BUF
    call ist_wr
    call ata_flush
    mov byte [ist_st], 8
    mov byte [ist_sel], 0
    ret
.err:
    mov dword [fs3_folder_id], 0
    mov esi, s_ist_dsk
    jmp ist_fail

; Строка esi в точке eax, ebx цветом ecx
ist_txt:
    mov [t_x], eax
    mov [t_y], ebx
    mov [r_c], ecx
    jmp draw_big

; Весь экран установки
ist_draw:
    call frame_begin
    call ist_draw_scene
    jmp frame_end

ist_draw_scene:
    pushad
    mov dword [ui_rect_count], 0
    mov dword [cw_x], 0
    mov dword [cw_y], 0
    call ist_layout
    cmp byte [ist_st], 13
    jne .normal
    call ist_profile_draw
    popad
    ret
.normal:
    RECT 0, 0, 800, 600, 3
    xor ebx, ebx
.stripe:
    lea eax, [ebx*4]
    mov [r_x], eax
    mov dword [r_y], 0
    mov dword [r_w], 2
    mov eax,[VID_SH]
    mov [r_h],eax
    mov dword [r_c], 4
    call fill_rect
    inc ebx
    mov eax,[VID_SW]
    shr eax,2
    cmp ebx,eax
    jb .stripe
    mov eax, [ist_x]
    add eax, 8
    mov ebx, [ist_y]
    add ebx, 8
    mov ecx, [ist_w]
    mov edx, [ist_h]
    mov dword [r_c], C_BLACK
    call power_box
    mov eax, [ist_x]
    mov ebx, [ist_y]
    call power_box
    add eax, 2
    add ebx, 2
    sub ecx, 4
    sub edx, 4
    mov dword [r_c], C_WHITE
    call power_box
    mov ebx, [ist_y]
    add ebx, 40
    mov edx, 2
    mov dword [r_c], C_BLACK
    call power_box
    mov esi, s_ist_t
    call strlen
    shl ecx, 3
    mov eax,[VID_SW]
    shr eax,1
    sub eax, ecx
    mov ebx, [ist_y]
    add ebx, 6
    mov ecx, C_BLACK
    call ist_txt
    xor edi, edi
.lines:
    call ist_line_name
    test esi, esi
    jz .line_next
    mov eax, [ist_x]
    add eax, 24
    imul ebx, edi, 34
    add ebx, [ist_body_y]
    mov ecx, C_BLACK
    call ist_txt
.line_next:
    inc edi
    cmp edi, 3
    jb .lines
    cmp byte [ist_st], 4
    jne .choices
    call ist_bar_draw
    jmp .done
.choices:
    cmp byte [ist_st], 11
    jne .radios
    call ist_combo_draw
    jmp .footer
.radios:
    call ist_nopt
    mov [ist_no], eax
    xor edi, edi
.row:
    cmp edi, [ist_no]
    jae .footer
    imul ebx, edi, 40
    add ebx, [ist_option_y]
    call ist_radio_draw
    push ebx
    call ist_optname
    pop ebx
    add ebx, 2
    mov eax, [ist_choice_x]
    add eax, 32
    mov ecx, C_BLACK
    call ist_txt
    inc edi
    jmp .row
.footer:
    call ist_navigation_draw
    cmp byte [ist_tz_open], 0
    je .done
    call ist_tz_list_draw
.done:
    popad
    ret

; Resolve the existing step text; no new installation messages.
ist_line_name:
    movzx eax, byte [ist_st]
    imul eax, 12
    lea esi, [ist_lines+eax]
    mov esi, [esi+edi*4]
    cmp esi, 1
    jne .error
    mov esi, [ist_name]
.error:
    cmp esi, 2
    jne .disk
    mov esi, [ist_err]
.disk:
    cmp esi, 3
    jne .done
    movzx eax, byte [ist_tg]
    mov al, [dt_letters+eax]
    mov [s_ist_dl+5], al
    mov esi, s_ist_dl
.done:
    ret

ist_layout:
    pushad
    call ist_choice_layout
    cmp byte [ist_st], 13
    je .profile
    mov dword [ist_nav_w], 160
    mov dword [ist_lines_count], 0
    mov ebp, [ist_choice_w]
    add ebp, 48
    cmp ebp, 384
    jae .measure
    mov ebp, 384
.measure:
    xor edi, edi
.line:
    call ist_line_name
    test esi, esi
    jz .next
    inc dword [ist_lines_count]
    call strlen
    imul ecx,[VID_GLYPH_W]
    add ecx, 48
    cmp ecx, ebp
    jbe .next
    mov ebp, ecx
.next:
    inc edi
    cmp edi, 3
    jb .line
    add ebp, 7
    and ebp, -8
    cmp ebp, 640
    jbe .width
    mov ebp, 640
.width:
    mov [ist_w], ebp
    mov eax,[VID_SW]
    sub eax, ebp
    shr eax, 1
    mov [ist_x], eax
    call ist_nopt
    cmp byte [ist_st], 11
    jne .count
    mov eax, 1
.count:
    imul eax, 40
    mov ebx, 142
    test eax, eax
    jnz .height
    mov ebx, 130
.height:
    mov ecx, [ist_lines_count]
    imul ecx, 34
    add eax, ecx
    add eax, ebx
    cmp byte [ist_st], 4
    jne .round
    mov eax, 252
    mov dword [ist_w], 640
    mov edx,[VID_SW]
    sub edx,640
    shr edx,1
    mov [ist_x],edx
.round:
    add eax, 7
    and eax, -8
    mov [ist_h], eax
    mov ebx,[VID_SH]
    sub ebx, eax
    shr ebx, 1
    mov [ist_y], ebx
    add ebx, 58
    mov [ist_body_y], ebx
    add ebx, ecx
    add ebx, 16
    mov [ist_option_y], ebx
    mov eax, [ist_y]
    add eax, [ist_h]
    sub eax, 52
    mov [ist_nav_y], eax
    mov eax, [ist_x]
    add eax, 24
    mov [ist_back_x], eax
    add eax, [ist_w]
    sub eax, 208
    mov [ist_next_x], eax
    jmp .done
.profile:
    mov dword [ist_nav_w], 160
    mov edx,[VID_SW]
    sub edx,640
    shr edx,1
    mov [ist_x],edx
    mov edx,[VID_SH]
    sub edx,496
    shr edx,1
    mov [ist_y],edx
    mov dword [ist_w], 640
    mov dword [ist_h], 496
    mov edx,[ist_y]
    add edx,104
    mov [ist_option_y],edx
    mov edx,[ist_y]
    add edx,448
    mov [ist_nav_y],edx
    mov edx,[ist_x]
    add edx,24
    mov [ist_back_x],edx
    mov edx,[ist_x]
    add edx,456
    mov [ist_next_x],edx
.done:
    mov eax,[VID_SW]
    shr eax,1
    sub eax,160
    mov [ist_combo_x], eax
    mov eax, [ist_option_y]
    add eax, 38
    mov [ist_drop_y], eax
    popad
    ret

; The profile preview uses the standard font and one independent right column.
ist_profile_draw:
    RECT 0, 0, 800, 600, 3
    xor ebx, ebx
.background:
    mov eax, ebx
    shl eax, 2
    mov [r_x], eax
    mov dword [r_y], 0
    mov dword [r_w], 2
    mov eax,[VID_SH]
    mov [r_h],eax
    mov dword [r_c], 4
    call fill_rect
    inc ebx
    mov eax,[VID_SW]
    shr eax,2
    cmp ebx,eax
    jb .background
    MODRECT ist_x,ist_y,8,8,640,496,C_BLACK
    MODRECT ist_x,ist_y,0,0,640,496,C_BLACK
    MODRECT ist_x,ist_y,2,2,636,492,C_WHITE
    MODRECT ist_x,ist_y,2,40,636,2,C_BLACK
    mov esi, s_ist_t
    call strlen
    shl ecx, 3
    mov eax,[VID_SW]
    shr eax,1
    sub eax, ecx
    mov ebx,[ist_y]
    add ebx,6
    mov ecx, C_BLACK
    call ist_txt
    mov esi, s_ist_package
    mov eax,[ist_x]
    add eax,24
    mov ebx,[ist_y]
    add ebx,60
    mov ecx, C_BLACK
    call ist_txt
    mov esi, s_ist_programs
    mov eax,[ist_x]
    add eax,272
    call ist_txt
    MODRECT ist_x,ist_y,256,58,2,386,C_BLACK
    mov eax,[ist_x]
    add eax,24
    mov [ist_choice_x],eax
    xor edi, edi
.profiles:
    mov ebx, edi
    imul ebx, 40
    add ebx,[ist_option_y]
    call ist_radio_draw
    mov ecx, C_BLACK
.label:
    mov esi, [app_profile_names+edi*4]
    mov eax, [ist_choice_x]
    add eax, 32
    add ebx, 2
    call ist_txt
    inc edi
    cmp edi, 4
    jb .profiles
    movzx eax, byte [ist_sel]
    mov ebp, [app_masks+eax*4]
    xor edi, edi
    xor edx, edx
.programs:
    bt ebp, edi
    jnc .next
    mov esi, [app_labels+edi*4]
    mov ebx, edx
    shl ebx, 5
    add ebx,[ist_option_y]
    mov eax,[ist_x]
    add eax,272
    mov ecx, C_BLACK
    call ist_txt
    inc edx
.next:
    inc edi
    cmp edi, 10
    jb .programs
    call ist_navigation_draw
    ret
s_ist_package db "Program set",0
s_ist_programs db "Programs",0

; Надпись пункта edi -> esi
ist_optname:
    movzx eax, byte [ist_st]
    cmp eax, 11
    je .tz
    cmp eax, 2
    jne .o
    movzx eax, byte [ist_ndk]
    cmp edi, eax
    jae .bk
    movzx ebx, byte [ist_dk + edi]      ; "Disk O - 16 MB"
    push edi
    mov edi, ist_ob
    mov esi, s_ist_dk
.c: lodsb
    stosb
    test al, al
    jnz .c
    dec edi
    mov al, [dt_letters + ebx]
    stosb
    mov al, ' '
    stosb
    mov al, '-'
    stosb
    mov al, ' '
    stosb
    mov eax, [dk_total + ebx * 4]
    shr eax, 11
    call u32str
    mov esi, s_ist_mb
.c2:lodsb
    stosb
    test al, al
    jnz .c2
    pop edi
    mov esi, ist_ob
    ret
.bk:mov esi, s_ist_back
    ret
.tz:push edi                            ; "UTC+3 - Moscow"
    mov ecx, edi
    mov ebx, edi
    sub ebx, 12
    mov edi, ist_ob
    mov byte [edi], 'U'
    mov byte [edi + 1], 'T'
    mov byte [edi + 2], 'C'
    add edi, 3
    mov dl, '+'
    test ebx, ebx
    jns .tp
    neg ebx
    mov dl, '-'
.tp:mov [edi], dl
    inc edi
    mov eax, ebx
    cmp eax, 10
    jb .to
    mov byte [edi], '1'
    inc edi
    sub eax, 10
.to:add al, '0'
    mov [edi], al
    inc edi
    mov byte [edi], 0
    cmp ecx, 15
    jne .te
    mov esi, s_ist_msk
    cmp byte [ui_ru], 0
    je .tc
    mov esi, s_ist_mskr
.tc:lodsb
    stosb
    test al, al
    jnz .tc
.te:pop edi
    mov esi, ist_ob
    ret
.o: imul eax, 8
    mov esi, [ist_opts + eax + edi * 4]
    ret

; Полоска копирования (ist_pct %)
ist_bar:
    call frame_begin
    call ist_bar_draw
    jmp frame_end

ist_bar_draw:
    pushad
    mov eax, [ist_x]
    add eax, 24
    mov [r_x], eax
    mov ebx, [ist_body_y]
    add ebx, 84
    mov [r_y], ebx
    mov ecx, [ist_w]
    sub ecx, 48
    mov [r_w], ecx
    mov dword [r_h], 36
    mov dword [r_c], C_BLACK
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    sub dword [r_w], 4
    mov dword [r_h], 32
    mov dword [r_c], C_WHITE
    call fill_rect
    mov eax, [ist_pct]
    cmp eax, 100
    jbe .pct
    mov eax, 100
.pct:
    mov ecx, [ist_w]
    sub ecx, 56
    imul eax, ecx
    xor edx, edx
    mov ecx, 100
    div ecx
    mov [r_w], eax
    add dword [r_x], 2
    add dword [r_y], 2
    mov dword [r_h], 28
    mov dword [r_c], C_BLACK
    call fill_rect
    mov eax, [ist_x]
    add eax, 24
    mov ebx, [ist_body_y]
    add ebx, 40
    mov ecx, [ist_w]
    sub ecx, 48
    mov edx, 32
    mov dword [r_c], C_WHITE
    call power_box
    mov esi, [ist_name]
    mov ecx, C_BLACK
    call ist_txt
    mov eax, 352
    mov ebx, [ist_body_y]
    add ebx, 128
    mov ecx, 112
    mov edx, 32
    mov dword [r_c], C_WHITE
    call power_box
    mov edi, ist_ob
    mov eax, [ist_pct]
    call u32str
    mov word [edi], '%'
    mov esi, ist_ob
    mov eax, 376
    mov ecx, C_BLACK
    call ist_txt
    popad
    ret

d2_ist      db 0
ist_st      db 0                        ; 1 привет, 2 диски, 3 сотрётся?, 4 копирование, 5 готово, 6 ошибка
ist_sel     db 0
ist_tg      db 0
ist_ndk     db 0
ist_dk      db 0, 0, 0
ist_ntab    db 0, 2, 0, 2, 0, 0, 0, 2, 0, 2, 2, 27, 2, 4
ist_ci      db 0
ist_no      dd 0
ist_first   dd 0
ist_nx      db 0
ist_pct     dd 0
ist_name    dd 0
ist_err     dd 0
ist_tot     dd 0
ist_cnt     dd 0
ist_prog    dd 0
ist_i       dd 0
ist_np      dd 0
ist_ob      times 24 db 0
; три строки текста на каждый шаг (0 - нет строки, 1 - имя файла, 2 - ошибка, 3 - "Disk O")
ist_lines   dd 0, 0, 0
            dd s_ist_w1, s_ist_w2, s_ist_w3
            dd s_ist_c1, 0, 0
            dd s_ist_e1, 3, s_ist_e2
            dd s_ist_i1, 0, 0
            dd s_ist_d1, s_ist_d2, 0
            dd s_ist_x1, 2, 0
            dd s_ist_c2, s_ist_c3, s_ist_c4
            dd s_ist_c5, s_ist_c6, 0
            dd s_ist_k1, 0, 0
            dd s_ist_l1, 0, 0
            dd s_ist_z1, 0, 0
            dd s_tv_startup, 0, 0
ist_opts    dd 0, 0
            dd s_ist_yes, s_ist_no
            dd 0, 0
            dd s_ist_ey, s_ist_en
            dd 0, 0
            dd s_ist_rb, 0
            dd s_ist_back, 0
            dd s_ist_cy, s_ist_en
            dd s_ist_rb, 0
            dd s_ist_ken, s_ist_kru
            dd s_lang_en, s_lang_ru
            dd 0, 0
            dd s_tv_desktop, s_tv_name
s_ist_t     db "Floppy 1.1 Setup", 0
s_ist_w1    db "Welcome to the Floppy 1.1 setup.", 0
s_ist_w2    db "It puts Floppy 1.1 and all your", 0
s_ist_w3    db "files on another disk.", 0
s_ist_yes   db "Yes - install Floppy 1.1", 0
s_ist_no    db "No - back to the boot menu", 0
s_ist_c1    db "Choose the disk for Floppy 1.1:", 0
s_ist_dk    db "Disk ", 0
s_ist_mb    db " MB", 0
s_ist_back  db "Back", 0
s_ist_e1    db "All files on this disk", 0
s_ist_dl    db "Disk X", 0
s_ist_e2    db "will be erased. Continue?", 0
s_ist_ey    db "Yes - erase and install", 0
s_ist_en    db "No - choose another disk", 0
s_ist_i1    db "Installing Floppy 1.1...", 0
s_ist_sys   db "system", 0
s_ist_d1    db "Floppy 1.1 is now installed.", 0
s_ist_d2    db "It is in the boot menu now.", 0
s_ist_rb    db "Reboot now", 0
s_ist_x1    db "Error:", 0
s_ist_sm    db "the disk is too small", 0
s_ist_full  db "the disk is full", 0
s_ist_dsk   db "the disk can't be read", 0
s_ist_c2    db "Disk C will be the main disk.", 0
s_ist_c3    db "Disk O will be erased.", 0
s_ist_c4    db "Continue?", 0
s_ist_c5    db "Disk C is the main disk now.", 0
s_ist_c6    db "Disk O is empty.", 0
s_ist_cy    db "Yes - erase O", 0
s_ist_clr   db "clearing disks", 0
s_ist_k1    db "Choose the keyboard layout:", 0
s_ist_l1    db "Choose the language:", 0
s_ist_z1    db "Choose the time zone:", 0
s_ist_ken   db "English (EN)", 0
s_ist_kru   db 0xD0, 0xF3, 0xF1, 0xF1, 0xEA, 0xE0, 0xFF, " (RU)", 0
s_ist_msk   db " - Moscow", 0
s_ist_mskr  db " - ", 0xCC, 0xEE, 0xF1, 0xEA, 0xE2, 0xE0, 0

; Загрузились с диска O или I: он главный (sys_dsk), диск C остаётся, просто не главный
boot_main:
    movzx eax, byte [0x4F1]
    cmp al, 0x81
    je .h
    cmp al, 0x82
    jne .r
.h: sub al, 0x80
    mov [sys_dsk], al
.r: ret

 ; Center each answer group by its widest translated label.
; All time zones share one width, so scrolling never shifts rows sideways.
ist_choice_layout:
    pushad
    call ist_nopt
    mov [ist_choice_count], eax
    xor edi, edi
    xor ebp, ebp
.measure:
    cmp edi, [ist_choice_count]
    jae .width
    cmp byte [ist_st], 13
    jne .normal
    mov esi, [app_profile_names+edi*4]
    jmp .label
.normal:
    call ist_optname
.label:
    call strlen
    cmp ecx, ebp
    jbe .next
    mov ebp, ecx
.next:
    inc edi
    jmp .measure
.width:
    imul ebp,[VID_GLYPH_W]
    add ebp, 32
    mov eax,[VID_SW]
    shr eax,1
    cmp byte [ist_st], 13
    jne .center
    mov eax,[VID_SW]
    shr eax,1
    sub eax,192
.center:
    mov [ist_choice_w], ebp
    shr ebp, 1
    sub eax, ebp
    mov [ist_choice_x], eax
    popad
    ret
ist_choice_x dd 104
ist_choice_w dd 592
ist_choice_count dd 0

; Radio marks match the desktop power dialog (22/18/10 pixels).
ist_radio_draw:
    pushad
    mov dword [cw_x], 0
    mov dword [cw_y], 0
    mov dword [r_c], C_BLACK
    mov eax, [ist_choice_x]
    add ebx, 7
    mov ecx, 22
    mov edx, 22
    call power_box
    mov eax, [ist_choice_x]
    add eax, 2
    add ebx, 2
    mov ecx, 18
    mov edx, 18
    mov dword [r_c], C_WHITE
    call power_box
    lea eax, [edi+1]
    cmp al, [ist_press]
    jne .selected
    cmp al, [ist_hover]
    je .mark
.selected:
    cmp byte [ist_answered], 0
    je .done
    movzx eax, byte [ist_sel]
    cmp eax, edi
    jne .done
.mark:
    mov eax, [ist_choice_x]
    add eax, 6
    add ebx, 4
    mov ecx, 10
    mov edx, 10
    mov dword [r_c], C_BLACK
    call power_box
.done:
    popad
    ret

ist_navigation_y:
    mov ebx, [ist_nav_y]
    ret

ist_navigation_draw:
    pushad
    cmp byte [ist_st], 4
    je .done
    mov dword [cw_x], 0
    mov dword [cw_y], 0
    call ist_navigation_y
    mov byte [ist_single], 0
    cmp byte [ist_st], 5
    je .reboot
    cmp byte [ist_st], 8
    je .reboot
    cmp byte [ist_st], 6
    je .error
    mov esi, s_ist_back
    call ist_back_allowed
    setnz dl
    mov eax, [ist_back_x]
    mov cl, 129
    call ist_navigation_button
    mov eax, [ist_next_x]
    mov esi, ist_next_en
    cmp byte [ui_ru], 0
    je .next_label
    mov esi, ist_next_ru
.next_label:
    mov dl, [ist_answered]
    mov cl, 128
    call ist_navigation_button
    jmp .done
.reboot:
    mov esi, s_ist_rb
    mov byte [ist_single], 128
    jmp .single
.error:
    mov esi, s_ist_back
    mov byte [ist_single], 129
.single:
    call strlen
    imul ecx,[VID_GLYPH_W]
    add ecx, 32
    cmp ecx, 160
    jae .width
    mov ecx, 160
.width:
    mov [ist_nav_w], ecx
    shr ecx, 1
    mov eax,[VID_SW]
    shr eax,1
    sub eax, ecx
    mov [ist_single_x], eax
    mov cl, [ist_single]
    mov dl, 1
    call ist_navigation_button
.done:
    popad
    ret

ist_navigation_button:
    pushad
    mov [ist_button_x], eax
    mov [ist_button_y], ebx
    mov [ist_button_enabled], dl
    xor edi, edi
    test dl, dl
    jz .normal
    cmp cl, [ist_press]
    jne .normal
    cmp cl, [ist_hover]
    jne .normal
    mov edi, 1
.normal:
    mov ecx, [ist_nav_w]
    mov edx, 36
    call wbtn
    cmp byte [ist_button_enabled], 0
    jne .done
    mov eax, [ist_button_x]
    add eax, 2
    mov [r_x], eax
    mov eax, [ist_button_y]
    add eax, 2
    mov [r_y], eax
    mov eax, [ist_nav_w]
    sub eax, 4
    mov [r_w], eax
    mov dword [r_h], 32
    mov dword [r_c], C_WHITE
    call fill_rect
    call strlen
    shl ecx, 3
    mov eax, [ist_nav_w]
    shr eax, 1
    add eax, [ist_button_x]
    sub eax, ecx
    mov ebx, [ist_button_y]
    add ebx, 2
    mov ecx, C_GRAY2
    call ist_txt
.done:
    popad
    ret

; Installer-local IDs cannot collide with desktop or application controls.
; 1..27 = answer, 128 = Next, 129 = Back, 0 = background/disabled.
ist_mouse_hit:
    xor eax, eax
    cmp byte [ist_st], 4
    je .done
    mov edx, [m_x]
    mov ecx, [m_y]
    cmp byte [ist_tz_open], 0
    jne ist_tz_hit
    mov eax, ecx
    sub eax, [ist_nav_y]
    cmp eax, 36
    jae .choices
    cmp byte [ist_single], 0
    je .pair
    mov eax, edx
    sub eax, [ist_single_x]
    cmp eax, [ist_nav_w]
    jae .none
    mov al, [ist_single]
    ret
.pair:
    mov eax, edx
    sub eax, [ist_back_x]
    cmp eax, 160
    jae .next
    call ist_back_allowed
    jz .none
    mov al, 129
    ret
.next:
    mov eax, edx
    sub eax, [ist_next_x]
    cmp eax, 160
    jae .none
    cmp byte [ist_answered], 0
    je .none
    mov al, 128
    ret
.choices:
    cmp byte [ist_st], 11
    jne .radios
    sub edx, [ist_combo_x]
    cmp edx, 320
    jae .none
    sub ecx, [ist_option_y]
    cmp ecx, 36
    jae .none
    mov al, 130
    ret
.radios:
    mov eax, [ist_choice_x]
    cmp edx, eax
    jb .none
    add eax, [ist_choice_w]
    cmp edx, eax
    jae .none
    sub ecx, [ist_option_y]
    jb .none
    mov eax, ecx
    xor edx, edx
    mov ecx, 40
    div ecx
    cmp edx, 36
    jae .none
    mov edi, eax
    call ist_nopt
    cmp edi, eax
    jae .none
    lea eax, [edi+1]
    ret
.none:
    xor eax, eax
.done:
    ret

ist_mouse:
    pushad
    call ist_tz_mouse
    jc .done
    mov dword [mouse_wheel_delta], 0
    call ist_mouse_hit
    mov dl, [ist_hover]
    mov [ist_hover], al
    mov byte [cu_kind], 0
    test al, al
    jz .button
    cmp al, 132
    jae .button
    mov byte [cu_kind], 1
.button:
    test byte [m_btn], 1
    jz .released
    cmp byte [ist_held], 0
    jne .moving
    mov byte [ist_held], 1
    mov [ist_press], al
    test al, al
    jz .done
    jmp .draw
.moving:
    cmp dl, al
    je .done
    cmp byte [ist_press], 0
    je .done
    jmp .draw
.released:
    cmp byte [ist_held], 0
    je .done
    mov byte [ist_held], 0
    mov bl, [ist_press]
    mov byte [ist_press], 0
    test bl, bl
    jz .done
    cmp al, bl
    jne .draw
    cmp al, 128
    je .next
    cmp al, 129
    je .back
    cmp al, 130
    je .combo
    cmp al, 131
    je .scroll
    cmp al, 132
    je .close_list
    dec al
    mov [ist_sel], al
    call ist_select_current
    mov byte [ist_tz_open], 0
    jmp .draw
.combo:
    xor byte [ist_tz_open], 1
    call ist_tz_reveal
    jmp .draw
.close_list:
    mov byte [ist_tz_open], 0
    jmp .draw
.scroll:
    call ist_tz_page
    jmp .draw
.next:
    cmp byte [ist_st], 5
    je .reboot
    cmp byte [ist_st], 8
    jne .confirm
.reboot:
    call ist_reboot
.confirm:
    mov byte [ist_hover], 0
    call ist_confirm
    jmp .draw
.back:
    call ist_back
.draw:
    ; Profile rows move vertically to the shorter footer on other steps.
    ; Recompute hover for the destination step.
    call ist_mouse_hit
    mov [ist_hover], al
    mov byte [cu_kind], 0
    test al, al
    jz .redraw
    cmp al, 132
    jae .redraw
    mov byte [cu_kind], 1
.redraw:
    call ist_draw
.done:
    popad
    ret

ist_next_en db "Next",0
ist_next_ru db 0xC4,0xE0,0xEB,0xE5,0xE5,0
ist_press db 0
ist_hover db 0
ist_held db 0
ist_answered db 0
ist_chosen times 14 db 0
ist_saved times 14 db 0
; Back is unavailable during/after copying and on the welcome screen.
ist_previous db 0,0,1,13,0,0,2,13,0,2,9,10,11,12
ist_button_enabled db 0
ist_button_x dd 0
ist_button_y dd 0

ist_x dd 80
ist_y dd 120
ist_w dd 640
ist_h dd 360
ist_body_y dd 180
ist_option_y dd 300
ist_nav_y dd 432
ist_nav_w dd 160
ist_back_x dd 104
ist_next_x dd 536
ist_single_x dd 320
ist_single db 0
ist_lines_count dd 0
ist_combo_x dd 240
ist_drop_y dd 338
ist_tz_open db 0
ist_tz_drag db 0
ist_tz_focus db 15
ist_tz_first dd 12
ist_tz_offset dd 0

; Read-only time-zone field and the shared Main scrollbar in its popup.
IST_TZ_ROWS equ 7
IST_TZ_ROW equ 34
IST_TZ_HEIGHT equ IST_TZ_ROWS*IST_TZ_ROW+4

ist_combo_draw:
    pushad
    mov eax, [ist_combo_x]
    mov ebx, [ist_option_y]
    mov ecx, 320
    mov edx, 36
    mov dword [r_c], C_BLACK
    call power_box
    add eax, 2
    add ebx, 2
    sub ecx, 4
    sub edx, 4
    mov dword [r_c], C_WHITE
    mov ebp, C_BLACK
    cmp byte [ist_press], 130
    jne .fill
    cmp byte [ist_hover], 130
    jne .fill
    mov dword [r_c], C_BLACK
    mov ebp, C_WHITE
.fill:
    call power_box
    movzx edi, byte [ist_sel]
    call ist_optname
    mov eax, [ist_combo_x]
    add eax, 8
    mov ebx, [ist_option_y]
    add ebx, 2
    mov ecx, ebp
    call ist_txt
    mov eax, [ist_combo_x]
    add eax, 284
    mov ebx, [ist_option_y]
    add ebx, 2
    mov ecx, 2
    mov edx, 32
    mov [r_c], ebp
    call power_box
    add eax, 10
    add ebx, 11
    mov ecx, 14
    mov edx, 2
.arrow:
    call power_box
    add eax, 2
    add ebx, 2
    sub ecx, 4
    jns .arrow
    popad
    ret

ist_tz_reveal:
    mov al, [ist_sel]
    mov [ist_tz_focus], al
    movzx eax, al
    sub eax, 3
    jns .clamp
    xor eax, eax
.clamp:
    cmp eax, 20
    jbe .save
    mov eax, 20
.save:
    mov [ist_tz_first], eax
    ret

ist_tz_list_draw:
    pushad
    mov eax, [ist_combo_x]
    add eax, 6
    mov ebx, [ist_drop_y]
    add ebx, 6
    mov ecx, 320
    mov edx, IST_TZ_HEIGHT
    mov dword [r_c], C_BLACK
    call power_box
    sub eax, 6
    sub ebx, 6
    call power_box
    add eax, 2
    add ebx, 2
    sub ecx, 4
    sub edx, 4
    mov dword [r_c], C_WHITE
    call power_box
    xor ebp, ebp
.row:
    mov edi, [ist_tz_first]
    add edi, ebp
    mov eax, [ist_combo_x]
    add eax, 2
    imul ebx, ebp, IST_TZ_ROW
    add ebx, [ist_drop_y]
    add ebx, 2
    mov ecx, 298
    mov edx, IST_TZ_ROW
    mov dword [r_c], C_WHITE
    movzx esi, byte [ist_tz_focus]
    cmp esi, edi
    jne .background
    mov dword [r_c], C_BLACK
.background:
    call power_box
    push ebx
    call ist_optname
    pop ebx
    mov ecx, C_BLACK
    movzx eax, byte [ist_tz_focus]
    cmp eax, edi
    jne .text
    mov ecx, C_WHITE
.text:
    mov eax, [ist_combo_x]
    add eax, 8
    add ebx, 1
    call ist_txt
    inc ebp
    cmp ebp, IST_TZ_ROWS
    jb .row
    mov eax, [ist_combo_x]
    add eax, 302
    mov ebx, [ist_drop_y]
    add ebx, 2
    mov ecx, IST_TZ_HEIGHT-4
    xor edx, edx
    mov esi, IST_TZ_ROWS
    mov edi, 27
    mov ebp, [ist_tz_first]
    call sbar
    popad
    ret

ist_tz_hit:
    sub edx, [ist_combo_x]
    cmp edx, 320
    jae .outside
    mov eax, ecx
    sub eax, [ist_option_y]
    cmp eax, 36
    jb .field
    sub ecx, [ist_drop_y]
    sub ecx, 2
    cmp ecx, IST_TZ_ROWS*IST_TZ_ROW
    jae .outside
    cmp edx, 302
    jae .scroll
    mov eax, ecx
    xor edx, edx
    mov ecx, IST_TZ_ROW
    div ecx
    add eax, [ist_tz_first]
    inc eax
    ret
.field:
    mov al, 130
    ret
.scroll:
    mov al, 131
    ret
.outside:
    mov al, 132
    ret

; Existing key codes; Space opens the field, Enter chooses, Esc cancels.
ist_tz_key:
    pushad
    cmp al, 27
    je .close
    cmp al, 32
    je .toggle
    cmp al, 13
    jne .arrow
    cmp byte [ist_tz_open], 0
    je .next
    mov al, [ist_tz_focus]
    mov [ist_sel], al
    call ist_select_current
    jmp .close
.next:
    call ist_confirm
    jmp .draw
.toggle:
    xor byte [ist_tz_open], 1
    call ist_tz_reveal
    jmp .draw
.arrow:
    cmp al, 0x90
    je .up
    cmp al, 0x91
    jne .done
    movzx ebx, byte [ist_tz_focus]
    cmp byte [ist_tz_open], 0
    jne .down_value
    movzx ebx, byte [ist_sel]
.down_value:
    cmp ebx, 26
    jae .done
    inc ebx
    jmp .selection
.up:
    movzx ebx, byte [ist_tz_focus]
    cmp byte [ist_tz_open], 0
    jne .up_value
    movzx ebx, byte [ist_sel]
.up_value:
    test ebx, ebx
    jz .done
    dec ebx
.selection:
    mov [ist_tz_focus], bl
    cmp byte [ist_tz_open], 0
    jne .visible
    mov [ist_sel], bl
    call ist_select_current
.visible:
    cmp ebx, [ist_tz_first]
    jae .bottom
    mov [ist_tz_first], ebx
.bottom:
    mov eax, [ist_tz_first]
    add eax, IST_TZ_ROWS
    cmp ebx, eax
    jb .draw
    sub ebx, IST_TZ_ROWS-1
    mov [ist_tz_first], ebx
    jmp .draw
.close:
    mov byte [ist_tz_open], 0
.draw:
    mov byte [ist_press], 0
    mov byte [ist_hover], 0
    call ist_draw
.done:
    popad
    ret

; Shared scrollbar thumb geometry, returned in EAX (top) and ECX (travel).
ist_tz_thumb:
    mov ecx, IST_TZ_HEIGHT-8
    sub ecx, [sb_n]
    mov eax, [ist_tz_first]
    imul eax, ecx
    xor edx, edx
    mov ebx, 20
    div ebx
    add eax, [ist_drop_y]
    add eax, 4
    ret

ist_tz_page:
    call ist_tz_thumb
    mov ebx, [ist_tz_first]
    cmp [m_y], eax
    jae .down
    sub ebx, IST_TZ_ROWS
    jmp .clamp
.down:
    add ebx, IST_TZ_ROWS
.clamp:
    test ebx, ebx
    jns .max
    xor ebx, ebx
.max:
    cmp ebx, 20
    jbe .save
    mov ebx, 20
.save:
    mov [ist_tz_first], ebx
    ret

; CF=1 means the popup consumed this event (wheel or captured thumb).
ist_tz_mouse:
    cmp byte [ist_tz_open], 0
    je .pass
    xor eax, eax
    xchg eax, [mouse_wheel_delta]
    test eax, eax
    jz .drag
    mov ebx, [ist_tz_first]
    add ebx, eax
    call ist_tz_page.clamp
    call ist_draw
    stc
    ret
.drag:
    cmp byte [ist_tz_drag], 0
    je .grab
    test byte [m_btn], 1
    jnz .move
    mov byte [ist_tz_drag], 0
    mov byte [ist_held], 0
    mov byte [ist_press], 0
    clc
    ret
.move:
    call ist_tz_thumb
    mov eax, [m_y]
    sub eax, [ist_tz_offset]
    sub eax, [ist_drop_y]
    sub eax, 4
    jns .positive
    xor eax, eax
.positive:
    cmp eax, ecx
    jbe .position
    mov eax, ecx
.position:
    imul eax, 20
    xor edx, edx
    div ecx
    cmp eax, [ist_tz_first]
    je .consumed
    mov [ist_tz_first], eax
    call ist_draw
.consumed:
    stc
    ret
.grab:
    test byte [m_btn], 1
    jz .pass
    cmp byte [ist_held], 0
    jne .pass
    call ist_mouse_hit
    cmp al, 131
    jne .pass
    call ist_tz_thumb
    mov ebx, [m_y]
    sub ebx, eax
    cmp ebx, [sb_n]
    jae .pass
    mov [ist_tz_offset], ebx
    mov byte [ist_tz_drag], 1
    mov byte [ist_held], 1
    mov byte [cu_kind], 1
    stc
    ret
.pass:
    clc
    ret

; Read-only traversal of the installation source snapshot.
ist_catalog_live:
    pushad
    mov edi, esi
    mov ecx, 1024
.walk:
    cmp byte [edi+25], 0
    jne .hidden
    movzx eax, word [edi+26]
    test eax, eax
    jz .live
    dec eax
    shl eax, 6
    lea edi, [IST_DIR+eax]
    loop .walk
.hidden:popad
    stc
    ret
.live:popad
    clc
    ret
