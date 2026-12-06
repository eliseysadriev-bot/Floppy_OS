; Persisted installation profiles. Bits describe the shipped program launchers.
; Core desktop, Settings, Disks, errors and the TVOS mode remain system features.
app_profile db 0                         ; Whole, Worker, Developer, User
app_mask dd 0x3FF
app_masks dd 0x3FF, 0x7F, 0x9F, 0x27F
app_profile_names dd app_whole, app_worker, app_developer, app_user
app_whole db "Whole",0
app_worker db "Worker",0
app_developer db "Developer",0
app_user db "User",0
app_names dd si_n4, si_n5, si_n6, si_n8, si_ckn, si_isys, si_can, si_trn, si_n7, si_bsys, app_boil_legacy
app_labels dd app_text,app_file,app_calc,app_paint,app_clock,app_itge,app_calendar,app_term,app_tasks,app_boil
app_text db "FloText",0
app_file db "FloFile",0
app_calc db "FloCalc",0
app_paint db "FloPaint",0
app_clock db "FloClock",0
app_itge db "FloItge",0
app_calendar db "FloCalendar",0
app_term db "FloTerm",0
app_tasks db "FloTasks",0
app_boil db "boil",0
app_modules dd 0x34000,0x42000,0x30000,0x38000,0,0x48000,0x54000,0,0,0x3C000
app_openers dd text_open,files_open,calc_open,paint_open,ck_open,itge_open,cal_open,tr_open,tm_toggle,boil_open
app_main_ids db 0,1,2,3,4,5,6

app_apply:
    push eax
    movzx eax, byte [app_profile]
    cmp eax, 3
    jbe .valid
    xor eax, eax
    mov byte [app_profile], 0
.valid:
    mov eax, [app_masks+eax*4]
    mov [app_mask], eax
    pop eax
    ret

; AL=program ID, CF=1 if installed. Registers are preserved.
app_allowed:
    push eax
    movzx eax, al
    cmp eax, 10
    jae .no
    bt [app_mask], eax
    pop eax
    ret
.no:
    pop eax
    clc
    ret

; Public app entries also cover file associations and hotkeys.
app_require:
    call app_allowed
    jc .yes
    pushad
    mov al, 0x36                        ; existing operation-cannot-be-done error
    call core_err_raise
    popad
    stc
    ret
.yes:
    clc
    ret

; EAX=entry point; used before a shell changes its return/focus state.
app_open_allowed:
    push ecx
    xor ecx, ecx
.find:
    cmp eax, [app_openers+ecx*4]
    je .found
    inc ecx
    cmp ecx, 10
    jb .find
    pop ecx
    stc                                 ; not a package-controlled entry
    ret
.found:
    push eax
    mov eax, ecx
    call app_allowed
    pop eax
    pop ecx
    ret

; ESI=filename, AL=known app ID or 255. Case-insensitive ASCII names.
app_name_id:
    pushad
    xor ebx, ebx
.next:
    push esi
    mov edi, [app_names+ebx*4]
.compare:
    mov al, [esi]
    mov dl, [edi]
    or al, 0x20
    or dl, 0x20
    cmp al, dl
    jne .different
    cmp byte [esi], 0
    je .match
    inc esi
    inc edi
    jmp .compare
.different:
    pop esi
    inc ebx
    cmp ebx, 11
    jb .next
    mov ebx, 255
    jmp .return
.match:
    pop esi
    cmp ebx, 10
    jne .return
    mov ebx, 9
.return:
    mov [esp+28], ebx
    popad
    ret

; ESI=catalog record in IST_DIR. Filter only standard system .sys files;
; other files retain their normal copy path; the excluded game branch is skipped.
; CF=1 if the record belongs in the selected target installation.
app_catalog_allowed:
    pushad
    mov al, 9
    call app_allowed
    jc .standard
    call app_catalog_boil
    jnc .standard
    popad
    clc
    ret
.standard:
    cmp byte [esi+24], 1
    jne .yes
    call app_name_id
    cmp al, 255
    je .yes
    movzx ebp, al
    movzx eax, word [esi+26]
    test eax, eax
    jz .yes
    dec eax
    shl eax, 6
    lea edi, [IST_DIR+eax]
    cmp byte [edi+24], 2
    jne .yes
    cmp ebp, 9
    je .game
    cmp dword [edi], 'prog'
    jne .yes
    cmp dword [edi+4], 'rams'
    jne .yes
    cmp byte [edi+8], 0
    jne .yes
    jmp .root
.game:
    cmp dword [edi], 'boil'
    jne .yes
    cmp byte [edi+4], 0
    jne .yes
    call .parent
    jc .yes
    cmp dword [edi], 'game'
    jne .yes
    cmp word [edi+4], 's'
    jne .yes
.root:
    call .parent
    jc .yes
    cmp dword [edi], 'flop'
    jne .yes
    cmp dword [edi+4], 'sys'
    jne .yes
    cmp word [edi+26], 0
    jne .yes
    mov eax, ebp
    call app_allowed
    popad
    ret
.yes:
    popad
    stc
    ret
.parent:
    movzx eax, word [edi+26]
    test eax, eax
    jz .bad_parent
    dec eax
    shl eax, 6
    lea edi, [IST_DIR+eax]
    cmp byte [edi+24], 2
    jne .bad_parent
    clc
    ret
.bad_parent:
    stc
    ret

; Find/create a system folder under fs3_folder_id. EAX=folder ID.
app_folder:
    push esi
    call dir_find
    jc .create
    call dir_last_id
    pop esi
    clc
    ret
.create:
    pop esi
    jmp si_mkdir

; Synchronize shipped launchers on the selected main disk only. Never delete
; other documents or custom files. Uninstalled boil removes its owned files.
app_sync_files:
    pushad
    cld
    push dword [cur_drive]
    push dword [cur_base]
    push dword [cur_size]
    push dword [fs3_folder_id]
    mov byte [app_sync_failed], 0
    movzx eax, byte [sys_dsk]
    call fs_setdisk
    jc .failed
    mov dword [fs3_folder_id], 0
    mov esi, si_flopsys
    call app_folder
    jc .failed
    mov [app_sync_root], eax
    mov [fs3_folder_id], eax
    mov esi, si_programs
    call app_folder
    jc .failed
    mov [app_sync_programs], eax
    mov dword [app_sync_index], 0
.loop:
    mov eax, [app_sync_index]
    cmp eax, 9
    je .game
    mov eax, [app_sync_programs]
    jmp .folder_ready
.game:
    mov eax, [app_sync_root]
    mov [fs3_folder_id], eax
    mov al, 9
    call app_allowed
    jnc .find_game
    mov esi, si_games
    call app_folder
    jc .failed
    mov [fs3_folder_id], eax
    mov esi, si_boild
    call app_folder
    jc .failed
    jmp .folder_ready
.find_game:
    mov esi, si_games
    call dir_find
    jc .next
    call dir_last_id
    mov [app_sync_games], eax
    mov [fs3_folder_id], eax
    mov esi, si_boild
    call dir_find
    jc .next
    call dir_last_id
    mov [fs3_folder_id], eax
    call app_remove_boil
    jmp .next
.folder_ready:
    mov [app_sync_parent], eax
    mov [fs3_folder_id], eax
    cmp dword [app_sync_index], 9
    jne .find_launcher
    call app_migrate_boil
    jc .failed
.find_launcher:
    mov ebx, [app_sync_index]
    mov esi, [app_names+ebx*4]
    call dir_find
    setnc byte [app_sync_exists]
    mov eax, [app_sync_index]
    call app_allowed
    jnc .remove
    cmp byte [app_sync_exists], 0
    jne .next
    mov ebx, [app_sync_index]
    mov esi, [app_modules+ebx*4]
    mov edi, DATA_BUF
    test esi, esi
    jz .stub
    mov ecx, [esi+4]
    shl ecx, 9
    cmp ecx, 32768
    ja .failed
    push ecx
    rep movsb
    pop ecx
    jmp .write
.stub:
    xor eax, eax
    mov ecx, 8
    rep stosd
    mov edi, DATA_BUF
    mov esi, [app_names+ebx*4]
.name:
    lodsb
    stosb
    test al, al
    jnz .name
    mov ecx, 32
.write:
    mov eax, [app_sync_parent]
    mov [fs3_folder_id], eax
    mov ebx, [app_sync_index]
    mov esi, [app_names+ebx*4]
    call file_write
    jc .failed
    jmp .next
.remove:
    cmp byte [app_sync_exists], 0
    je .next
    mov ebx, [app_sync_index]
    mov esi, [app_names+ebx*4]
    call file_delete
    jc .failed
.next:
    inc dword [app_sync_index]
    cmp dword [app_sync_index], 10
    jb .loop
    call ata_flush
    jmp .restore
.failed:
    mov byte [app_sync_failed], 1
.restore:
    pop ebp
    pop dword [cur_size]
    pop dword [cur_base]
    pop eax
    call fs_setdisk
    mov [fs3_folder_id], ebp
    popad
    cmp byte [app_sync_failed], 0
    jne .bad
    clc
    ret
.bad:
    stc
    ret

app_sync_failed db 0
app_sync_exists db 0
app_sync_root dd 0
app_sync_programs dd 0
app_sync_parent dd 0
app_sync_index dd 0

app_boil_legacy db "FloBoil.sys",0
app_sync_games dd 0

; Match only the standard flopsys/games/boil branch in a saved catalog.
; Directories and their descendants are excluded together.
app_catalog_boil:
    pushad
    mov edi, esi
    mov ebp, 1024
.ancestor:
    cmp byte [edi+24], 2
    jne .up
    cmp dword [edi], 'boil'
    jne .up
    cmp byte [edi+4], 0
    jne .up
    call .parent
    jc .no
    cmp dword [edi], 'game'
    jne .no
    cmp word [edi+4], 's'
    jne .no
    call .parent
    jc .no
    cmp dword [edi], 'flop'
    jne .no
    cmp dword [edi+4], 'sys'
    jne .no
    cmp word [edi+26], 0
    jne .no
    popad
    stc
    ret
.up:
    call .parent
    jc .no
    dec ebp
    jnz .ancestor
.no:
    popad
    clc
    ret
.parent:
    movzx eax, word [edi+26]
    test eax, eax
    jz .bad
    cmp eax, 1024
    ja .bad
    dec eax
    shl eax, 6
    lea edi, [IST_DIR+eax]
    cmp byte [edi+24], 2
    jne .bad
    clc
    ret
.bad:
    stc
    ret

; Rename the previous shipped launcher; save data remains in place.
app_migrate_boil:
    mov esi, app_boil_legacy
    call dir_find
    jc .done
    mov esi, si_bsys
    call dir_find
    jnc .duplicate
    mov esi, app_boil_legacy
    mov edx, si_bsys
    jmp dir_rename
.duplicate:
    mov esi, app_boil_legacy
    jmp file_delete
.done:
    clc
    ret

app_remove_boil:
    ; Only owned game files are removed. A user-added file prevents rmdir.
    mov esi, si_bsys
    call .remove
    mov esi, app_boil_legacy
    call .remove
    mov esi, si_brec
    call .remove
    mov eax, [app_sync_games]
    mov [fs3_folder_id], eax
    mov esi, si_boild
    call file_delete
    ret
.remove:
    call dir_find
    jc .missing
    jmp file_delete
.missing:
    ret

; Restore minimized or covered sessions before a launcher initializes a new one.
; AL=installation app ID, CF=1 restored, CF=0 no existing session.
; Explicit named-file loaders do not call this entry.
app_resume:
    pushad
    movzx ebx, al
    cmp ebx, 10
    jae .new
    movzx edx, byte [app_resume_min + ebx]
    cmp edx, 255
    je .new
    bt dword [mn_mask], edx
    jnc .covered
    call mn_restore
    jmp .restored
.covered:
    mov al, [app_resume_z + ebx]
    test al, al
    jz .new
    call z_has
    jnc .new
    call z_hide_others
    mov esi, [mn_fl + edx * 4]
    mov byte [esi], 1
.restored:
    call redraw
    popad
    stc
    ret
.new:
    popad
    clc
    ret
app_resume_min db 6, 7, 255, 8, 3, 9, 255, 4, 255, 10
app_resume_z   db 2, 1, 0,   3, 0, 5, 0,   0, 0,   4
