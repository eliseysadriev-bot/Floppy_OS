; TVOS mutations use the current, already mounted directory. Names can be
; quoted; paths are navigated with cd and disk before operating on an entry.
tv_token:
    push edx
    mov edx, 15
    call tv_token_limited
    pop edx
    ret

; EDX is the maximum name length, excluding the terminating NUL.
tv_token_limited:
    push ecx
    xor ecx, ecx
    xor ah, ah
    cmp byte [esi], '"'
    jne .scan
    mov ah, '"'
    inc esi
.scan:
    mov al, [esi]
    test al, al
    jz .end
    cmp al, ah
    je .quoted
    cmp al, ' '
    jne .store
    test ah, ah
    jz .finish
.store:
    cmp ecx, edx
    jae .bad
    mov [edi + ecx], al
    inc ecx
    inc esi
    jmp .scan
.quoted:
    inc esi
    cmp byte [esi], 0
    je .finish
    cmp byte [esi], ' '
    jne .bad
    jmp .finish
.end:
    test ah, ah
    jnz .bad
.finish:
    mov byte [edi + ecx], 0
.spaces:
    cmp byte [esi], ' '
    jne .result
    inc esi
    jmp .spaces
.result:
    cmp ecx, 1
    pop ecx
    ret
.bad:
    pop ecx
    stc
    ret

tv_one_name:
    push edx
    mov edx, 15
    call tv_one_name_limited
    pop edx
    ret

tv_one_name_limited:
    mov edi, tr_t1
    call tv_token_limited
    jc tv_name_bad
    cmp byte [esi], 0
    jne tv_name_bad
    mov esi, tr_t1
    clc
    ret
tv_name_bad:
    stc
    ret

tv_two_names:
    mov edi, tr_t1
    call tv_token
    jc tv_name_bad
    mov edi, tr_t2
    call tv_token
    jc tv_name_bad
    cmp byte [esi], 0
    jne tv_name_bad
    mov esi, tr_t1
    ret

tv_cd:
    cmp byte [esi], 0
    je cmd_cd
    call tv_one_name
    jc tv_bad_args
    mov [tr_arg], esi
    cmp word [esi], 92
    je cmd_cd
    cmp word [esi], '/'
    je cmd_cd
    cmp word [esi], '..'
    jne cmd_cd.name_token
    cmp byte [esi + 2], 0
    je cmd_cd
    jmp cmd_cd.name_token

; Reject reserved characters and the two special directory names, then
; protect the system tree and .sys files regardless of extension case.
tv_name_ok:
    pushad
    cmp word [esi], '.'
    je .bad
    cmp word [esi], '..'
    jne .scan
    cmp byte [esi + 2], 0
    je .bad
.scan:
    mov edi, esi
.next:
    lodsb
    test al, al
    jz .end
    cmp al, ' '
    jb .bad
    cmp al, '/'
    je .bad
    cmp al, 92
    je .bad
    cmp al, ':'
    je .bad
    cmp al, '"'
    jne .next
    jmp .bad
.end:
    lea edx, [esi - 5]             ; four-byte extension before the NUL
    mov esi, edi
    call tr_prot
    jc .bad
    cmp esi, edx
    ja .good
    cmp byte [edx], '.'
    jne .good
    mov eax, [edx]
    or eax, 0x20202000
    cmp eax, '.sys'
    je .bad
.good:
    popad
    clc
    ret
.bad:
    popad
    stc
    ret

tv_writable:
    call tr_mount
    jc .result
    pushad
    call fs3o_guard
    popad
    jnc .ready
    mov al, 4
    call tv_message
    stc
    ret
.ready:
    clc
.result:
    ret

tv_create:
    call tv_one_name
    jc tv_bad_args
    xor ecx, ecx
    jmp tv_create_data

tv_echo:
    mov edi, esi
.scan:
    cmp byte [edi], '>'
    je .redirect
    cmp byte [edi], 0
    je tr_say
    inc edi
    jmp .scan
.redirect:
    mov ebx, esi
    mov ecx, edi
    sub ecx, esi
.trim:
    test ecx, ecx
    jz .name
    cmp byte [ebx + ecx - 1], ' '
    jne .name
    dec ecx
    jmp .trim
.name:
    lea esi, [edi + 1]
.spaces:
    cmp byte [esi], ' '
    jne .parse
    inc esi
    jmp .spaces
.parse:
    call tv_one_name
    jc tv_bad_args
    push esi
    push ecx
    mov esi, ebx
    mov edi, DATA_BUF
    rep movsb
    pop ecx
    pop esi
tv_create_data:
    call tv_name_ok
    jc tr_den
    push ecx
    call tv_writable
    pop ecx
    jc tv_done
    push ecx
    call tr_find_current
    pop ecx
    jnc tv_exists
    mov edi, DATA_BUF
    xor edx, edx
    call fs3_write_buffer
    jc tv_io_error
    ret

tv_mkdir:
    call tv_one_name
    jc tv_bad_args
    call tv_name_ok
    jc tr_den
    call tv_writable
    jc tv_done
    call tr_find_current
    jnc tv_exists
    call dir_mkdir
    jc tv_io_error
    ret

tv_rename:
    call tv_two_names
    jc tv_bad_args
    call tv_name_ok
    jc tr_den
    mov esi, tr_t2
    call tv_name_ok
    jc tr_den
    call tv_writable
    jc tv_done
    mov esi, tr_t1
    call tv_find
    jc tv_missing
    mov esi, tr_t2
    call tr_find_current
    jnc tv_exists
    mov esi, tr_t1
    mov edx, tr_t2
    call dir_rename
    jc tv_io_error
    ret

; EAX = one-based slot ID, CL = kind, EDI = record, CF=1 if missing.
; Virtual disk descriptors are filtered by fs3o_find.
tv_find:
    call tr_find_current
    jc .done
    mov cl, [edi + 24]
    inc eax
.kind:
    cmp cl, 1
    jb .invalid
    cmp cl, 2
    ja .invalid
    clc
.done:
    ret
.invalid:
    stc
    ret

tv_open_record:
    mov eax, [edi + 16]
    mov edx, [edi + 20]
    mov ecx, 4194304
    cmp eax, ecx
    ja tv_name_bad
    test eax, eax
    jnz .open
    cmp edx, -1
    jne tv_name_bad
.open:
    call fs3sr_prepare
    clc
    ret

tv_del_file:
    mov byte [tv_delete_kind], 1
    jmp tv_delete_prompt

tv_del_dir:
    mov byte [tv_delete_kind], 2
tv_delete_prompt:
    call tv_one_name
    jc tv_bad_args
    call tv_name_ok
    jc tr_den
    call tv_writable
    jc tv_done
    call tv_find
    jc tv_missing
    cmp cl, [tv_delete_kind]
    jne tv_missing
    mov edi, tv_delete_name
    mov ecx, 16
    rep movsb
    mov byte [tv_confirm], 1
    mov esi, s_tv_delete
    call ui_tr
    call tr_puts
    mov esi, tv_delete_name
    call tr_say
    mov esi, s_tv_answer
    jmp tv_say

tv_confirm_answer:
    cmp al, 'y'
    je .yes
    cmp al, 'Y'
    je .yes
    cmp al, 0xC4                   ; Д
    je .yes
    cmp al, 0xE4                   ; д
    je .yes
    cmp al, 'n'
    je .no
    cmp al, 'N'
    je .no
    cmp al, 0xCD                   ; Н
    je .no
    cmp al, 0xED                   ; н
    je .no
    cmp al, 27
    jne tv_done
.no:
    mov esi, s_tv_cancel
    call tv_say
    jmp .finish
.yes:
    cmp byte [tv_confirm], TV_CONFIRM_EXIT
    je power_off
    call .delete
.finish:
    mov byte [tv_confirm], 0
    mov byte [fs_par], 0
    mov dword [fs3_folder_id], 0
    call tr_prompt
    jmp tv_draw
.delete:
    mov esi, tv_delete_name
    call tv_writable
    jc tv_done
    call tv_find
    jc tv_missing
    cmp cl, [tv_delete_kind]
    jne tv_missing
    cmp cl, 2
    jne .commit
    mov edx, eax
    xor eax, eax
    call tv_next_child
    jnc .not_empty
    test eax, eax
    js tv_io_error
.commit:
    call file_delete
    jc tv_io_error
    ret
.not_empty:
    mov al, 7
    jmp tv_message

; Locate a child at or after slot index EAX for parent EDX. On success,
; EAX is the zero-based slot, EDI is the record, CL is the normalized kind.
; CF=1 gives EAX=0 at end of catalog and EAX=-1 on I/O or invalid metadata.
tv_next_child:
    push ebx
.fsm3:
    cmp eax, 1024
    jae .end
    call fs3_dir_read
    jc .error
    mov cl, [edi + 24]
    test cl, cl
    jz .next
    cmp cl, FS3_VDISK_KIND
    je .next
    cmp dx, [edi + 26]
    je .kind
.next:
    inc eax
    jmp .fsm3
.kind:
    cmp cl, 1
    jb .error
    cmp cl, 2
    ja .error
    pop ebx
    clc
    ret
.end:
    xor eax, eax
    jmp .stop
.error:
    mov eax, -1
.stop:
    pop ebx
    stc
    ret

tv_copy:
    call tv_transfer
    jc tv_done
    mov ebp, 8                     ; bounded independently of on-disk nesting
    call tv_copy_entry
    jc tv_io_error
    ret

tv_move:
    call tv_transfer
    jc tv_done
    cmp eax, edx
    je tv_bad_args                 ; move takes a directory; use ren for a new name
    mov eax, [tv_source_id]
    dec eax
    call fs3_dir_read
    jc tv_io_error
    mov [edi + 26], dx
    call fs3o_commit
    jc tv_io_error
    ret

; Parse source and destination in the current volume. Destination is a
; sibling folder, the root or the parent; copy can also take a fresh name.
; Return ESI=source, EDI=destination name, EAX=source parent, EDX=dest parent.
tv_transfer:
    call tv_two_names
    jc .bad
    call tv_name_ok
    jc .denied
    call tv_writable
    jc .fail
    call tv_find
    jc .missing
    mov [tv_source_id], eax
    mov esi, tr_t2
    cmp word [esi], 92
    je .root
    cmp word [esi], '..'
    jne .by_name
    cmp byte [esi + 2], 0
    jne .by_name
    movzx eax, byte [tr_dep]
    cmp eax, 2
    jb .root
    movzx edx, word [tr_fs3stk + eax*2 - 4]
    jmp .folder
.root:
    xor edx, edx
    jmp .folder
.by_name:
    call tv_name_ok
    jc .denied
    call tv_find
    jc .fresh
    cmp cl, 2
    jne .exists
    cmp eax, [tv_source_id]
    je .denied                     ; no copying or moving into itself
    mov edx, eax
.folder:
    mov edi, tr_t1
    call tv_current_parent
    cmp eax, edx
    je .exists
    mov esi, tr_t1
    call tv_parent
    push eax
    push edx
    push edi
    call tr_find_current
    pop edi
    pop edx
    pop eax
    jnc .exists
    clc
    ret
.fresh:
    mov edi, tr_t2
    mov esi, tr_t1
    call tv_current_parent
    mov edx, eax
    clc
    ret
.bad:
    call tv_bad_args
    jmp .fail
.missing:
    call tv_missing
    jmp .fail
.denied:
    call tr_den
    jmp .fail
.exists:
    call tv_exists
.fail:
    stc
    ret

tv_current_parent:
    movzx eax, word [tr_fs3par]
    ret

tv_parent:
    mov [fs3_folder_id], edx
    ret

; Recursively copy a tree, reusing existing writes and the FSM3 verified
; streaming copy. Failures keep the complete source and any completed
; destination entries. Source and destination are disjoint by tv_transfer.
tv_copy_entry:
    pushad
    sub esp, 16                    ; child name, stable across catalog reads
    push edx                       ; layout: dest parent, child name, pushad image
    mov edx, eax
    call tv_parent
    call tv_find
    mov edx, [esp]
    jc .fail
    cmp cl, 2
    je .directory
    mov ebx, [esp + 20]
    mov eax, [esp + 48]            ; saved source parent (EAX)
    call fs3_copy_named_file
    jmp .done
.directory:
    test ebp, ebp
    jz .fail
    dec ebp
    push eax
    call tv_parent
    mov esi, [esp + 24]
    call dir_mkdir
    jc .folder_fail
    call tv_find
    jc .folder_fail
    mov ebx, eax                  ; new directory ID
    pop edx                       ; original source directory ID
    xor eax, eax
.child:
    call tv_next_child
    jc .children_done
    push eax
    push edx
    mov esi, edi
    lea edi, [esp + 12]
    mov ecx, 16
    rep movsb
    lea esi, [esp + 12]
    mov edi, esi
    mov eax, edx
    mov edx, ebx
    call tv_copy_entry
    pop edx
    pop eax
    jc .fail
    inc eax
    jmp .child
.children_done:
    test eax, eax
    js .fail
    clc
    jmp .done
.folder_fail:
    add esp, 4
.fail:
    stc
.done:
    lea esp, [esp + 20]
    popad
    ret

tv_bad_args:
    mov esi, s_tv_bad_args
    jmp tv_say
tv_io_error:
    mov esi, s_tv_io
    jmp tv_say
tv_missing:
    mov al, 2
    jmp tv_message
tv_exists:
    mov al, 5
    jmp tv_message
tv_done:
    ret

tv_delete_kind db 0
tv_delete_name times 16 db 0
tv_source_id   dd 0

s_tv_delete    db "Delete ", 0
s_tv_answer    db "Confirm [Y/N]", 0
s_tv_cancel    db "Cancelled", 0
s_tv_bad_args  db "Check arguments. Type help.", 0
s_tv_io        db "File operation failed", 0

