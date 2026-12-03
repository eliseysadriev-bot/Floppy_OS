; FloFile tools use scratch RAM outside all persistent editor buffers.
FX_CAT equ 0x280000                 ; 1024 validated 64-byte records
FX_ROWS equ 0x290000                ; 8192 results, 32 bytes each
FX_MAP equ 0x2D0000                 ; subtree purge bitmap
FX_PATH equ 0x2D1000                ; bounded path display
FX_STREAM equ 0x2D2000              ; carry + streamed sector

; EAX zero-based slot -> EDI snapshot record.
fx_record:
    shl eax, 6
    lea edi, [FX_CAT+eax]
    ret

; EDI record -> CF set if this record or an ancestor is in trash.
fx_hidden:
    pushad
    mov ecx, 1024
.walk:
    test byte [edi+25], 1
    jnz .hidden
    movzx eax, word [edi+26]
    test eax, eax
    jz .visible
    dec eax
    call fx_record
    loop .walk
.hidden:popad
    stc
    ret
.visible:popad
    clc
    ret

; Fold ASCII and CP1251 Russian without changing punctuation.
fx_fold:
    cmp al, 'A'
    jb .ru
    cmp al, 'Z'
    jbe .lower
.ru:cmp al, 0xC0
    jb .yo
    cmp al, 0xDF
    ja .yo
.lower:add al, 32
    ret
.yo:cmp al, 0xA8
    jne .ret
    mov al, 0xB8
.ret:ret

; ESI haystack, ECX byte length; bounded case-insensitive substring.
fx_match:
    pushad
    movzx ebp, byte [fx_qlen]
    test ebp, ebp
    jz .yes
    sub ecx, ebp
    jc .no
    inc ecx
.next:
    xor edx, edx
.char:
    mov al, [esi+edx]
    call fx_fold
    mov bl, al
    mov al, [fx_query+edx]
    call fx_fold
    cmp al, bl
    jne .advance
    inc edx
    cmp edx, ebp
    jb .char
.yes:popad
    clc
    ret
.advance:
    inc esi
    loop .next
.no:popad
    stc
    ret

; Stream text contents, retaining up to 31 bytes across sector boundaries.
fx_content:
    pushad
    mov esi, edi
    call fx_extension
    mov eax, [eax]
    or eax, 0x00202020
    cmp eax, 0x00747874 ; txt
    je .text
    cmp eax, 0x00636573 ; sec
    jne .no
.text:
    mov eax, ebp
    call fs3_tools_stream
    jc .error
    xor ebp, ebp
.read:
    mov ebx, FX_STREAM+32
    call fs3sr_next
    jc .end
    mov ecx, eax
    add ecx, ebp
    mov esi, FX_STREAM+32
    sub esi, ebp
    call fx_match
    jnc .yes
    mov ecx, eax
    add ecx, ebp
    cmp ecx, 31
    jbe .carry
    mov ecx, 31
.carry:
    mov ebp, ecx
    lea esi, [FX_STREAM+32+eax]
    sub esi, ecx
    mov edi, FX_STREAM+32
    sub edi, ecx
    rep movsb
    jmp .read
.end:
    test eax, eax
    jnz .error
.no:popad
    stc
    ret
.error:mov byte [fx_ioerror], 1
    jmp .no
.yes:popad
    clc
    ret

; Build the complete result set, independent of legacy 32-entry pages.
; fx_mode 0: current directory; 1: selected-disk recursive search; 2: all trash.
fx_collect:
    pushad
    mov dword [fx_cached], -1
    mov dword [fx_count], 0
    mov dword [fx_selected], -1
    mov byte [fx_ioerror], 0
    mov al, [fl_disk]
    mov [fx_drive], al
    cmp byte [fx_mode], 2
    jne .disk
    mov byte [fx_drive], 0
.disk:
    movzx eax, byte [fx_drive]
    imul eax, DT_ESZ
    cmp byte [dtab+eax], 0
    je .nextdisk
    mov al, [fx_drive]
    call fs_setdisk
    jnc .mounted
    cmp byte [fx_mode], 2
    jne .diskerror
    cmp byte [lst_st], 2
    jbe .nextdisk
    jmp .diskerror
.mounted:
    cmp byte [fs_state], 6
    jne .snapshot
    cmp byte [fx_mode], 2
    je .nextdisk
.snapshot:
    mov edi, FX_CAT
    call fs3_tools_snapshot
    jc .diskerror
    xor ebp, ebp
.scan:
    mov eax, ebp
    call fx_record
    mov al, [edi+24]
    cmp al, 1
    jb .next
    cmp al, 2
    ja .next
    cmp byte [fx_mode], 2
    je .trash
    call fx_hidden
    jc .next
    cmp byte [fx_mode], 1
    je .search
    mov ax, [fl_fs3parent]
    cmp ax, [edi+26]
    jne .next
    jmp .include
.trash:
    test byte [edi+25], 1
    jz .next
    ; Only trash roots are shown; the root owns all its descendants.
    jmp .include
.search:
    mov esi, edi
    xor ecx, ecx
.len:cmp byte [esi+ecx], 0
    je .match
    inc ecx
    cmp ecx, 15
    jb .len
.match:
    call fx_match
    jnc .include
    cmp byte [edi+24], 1
    jne .next
    call fx_content
    jc .next
.include:
    mov eax, [fx_count]
    cmp eax, 8192
    jae .diskerror
    shl eax, 5
    lea edx, [FX_ROWS+eax]
    push edi
    mov esi, edi
    mov edi, edx
    mov ecx, 4
    rep movsd
    pop edi
    mov eax, [edi+16]
    mov [edx+16], eax
    mov eax, [edi+32]
    cmp byte [fx_mode], 2
    jne .date
    mov eax, [edi+36]
.date:mov [edx+20], eax
    mov ax, [edi+26]
    mov [edx+24], ax
    lea eax, [ebp+1]
    mov [edx+26], ax
    mov al, [fx_drive]
    mov [edx+28], al
    mov al, [edi+24]
    mov [edx+29], al
    mov byte [edx+30], 0
    inc dword [fx_count]
.next:
    inc ebp
    cmp ebp, 1024
    jb .scan
    jmp .nextdisk
.diskerror:
    mov byte [fx_ioerror], 1
.nextdisk:
    cmp byte [fx_mode], 2
    jne .sort
    inc byte [fx_drive]
    cmp byte [fx_drive], DT_N
    jb .disk
.sort:
    call fx_sort
    cmp byte [fx_ioerror], 0
    je .done
    mov byte [d2_err], 0x36
.done:
    mov dword [fs3_folder_id], 0
    popad
    ret

; Folders precede files regardless of sort direction. Shell sort is bounded
; by all 8192 possible roots; ties use names for deterministic ordering.
fx_compare:
    mov al, [esi+29]
    cmp al, [edi+29]
    je .key
    neg al
    cmp al, -2
    ret
.key:
    cmp byte [fx_sortby], 2
    je .size
    cmp byte [fx_sortby], 3
    je .date
    cmp byte [fx_sortby], 1
    jne .name
    push esi
    push edi
    call fx_extension
    mov edx, eax
    mov esi, edi
    call fx_extension
    mov esi, edx
    mov edi, eax
    call fx_names
    pop edi
    pop esi
    jne .direction
.name:call fx_names
    jmp .direction
.size:mov eax, [esi+16]
    cmp eax, [edi+16]
    jne .direction
    jmp .name
.date:mov eax, [esi+20]
    cmp eax, [edi+20]
    jne .direction
    jmp .name
.direction:
    seta al
    setb ah
    cmp byte [fx_reverse], 0
    je .cmp
    xchg al, ah
.cmp:cmp al, ah
    ret
fx_extension:
    mov eax, esi
.loop:cmp byte [esi], 0
    je .ret
    cmp byte [esi], '.'
    jne .next
    lea eax, [esi+1]
.next:inc esi
    jmp .loop
.ret:ret
fx_names:
    push esi
    push edi
.loop:mov al, [esi]
    call fx_fold
    mov dl, al
    mov al, [edi]
    call fx_fold
    cmp dl, al
    jne .out
    test al, al
    jz .out
    inc esi
    inc edi
    jmp .loop
.out:pop edi
    pop esi
    ret
fx_sort:
    pushad
    mov dword [fx_cached], -1
    mov eax, [fx_count]
    shr eax, 1
    mov [fx_gap], eax
.gap:
    cmp dword [fx_gap], 0
    je .done
    mov ebp, [fx_gap]
.outer:
    cmp ebp, [fx_count]
    jae .halve
    mov ebx, ebp
.inner:
    mov eax, ebx
    sub eax, [fx_gap]
    jc .next
    shl eax, 5
    lea esi, [FX_ROWS+eax]
    mov eax, ebx
    shl eax, 5
    lea edi, [FX_ROWS+eax]
    call fx_compare
    jbe .next
    mov ecx, 8
.swap:mov eax, [esi]
    xchg eax, [edi]
    mov [esi], eax
    add esi, 4
    add edi, 4
    loop .swap
    sub ebx, [fx_gap]
    jmp .inner
.next:inc ebp
    jmp .outer
.halve:shr dword [fx_gap], 1
    jmp .gap
.done:popad
    ret

; Return EDI -> currently selected result, CF=1 if there is none.
fx_selection:
    mov eax, [fx_selected]
    cmp eax, [fx_count]
    jae .bad
    shl eax, 5
    lea edi, [FX_ROWS+eax]
    clc
    ret
.bad:stc
    ret

; Reconstruct a bounded path from parent IDs. Long paths show their tail.
fx_path:
    pushad
    mov esi, edi
    movzx eax, byte [esi+28]
    imul eax, DT_ESZ
    mov al, [dtab+eax]
    mov [fx_pathletter], al
    mov al, [esi+28]
    call fs_setdisk
    jc .bad
    mov edi, FX_CAT
    call fs3_tools_snapshot
    jc .bad
    mov eax, FX_PATH+1023
    mov byte [eax], 0
    mov [fx_pathptr], eax
    movzx eax, word [esi+26]
    mov ecx, 1024
.walk:
    test eax, eax
    jz .drive
    dec eax
    call fx_record
    push ecx
    xor ecx, ecx
.len:cmp byte [edi+ecx], 0
    je .copy
    inc ecx
    cmp ecx, 15
    jb .len
.copy:
    mov ebx, [fx_pathptr]
    sub ebx, ecx
    cmp ebx, FX_PATH+4
    jb .truncated
    mov [fx_pathptr], ebx
    push edi
    mov esi, edi
    mov edi, ebx
    rep movsb
    pop edi
    dec dword [fx_pathptr]
    mov ebx, [fx_pathptr]
    mov byte [ebx], 92
    movzx eax, word [edi+26]
    pop ecx
    loop .walk
    jmp .bad
.truncated:
    pop ecx
.drive:
    mov ebx, [fx_pathptr]
    sub ebx, 2
    mov al, [fx_pathletter]
    mov [ebx], al
    mov byte [ebx+1], ':'
    mov [fx_pathptr], ebx
    popad
    ret
.bad:mov dword [fx_pathptr], fx_path_error
    popad
    ret

; Never recycle system objects, including ancestors/descendants of flopsys.
; EAX slot index in the current snapshot.
fx_protected:
    pushad
    mov ecx, 1024
.walk:
    call fx_record
    mov esi, edi
    push edi
    mov edi, s_system16
    call fl_streq
    pop edi
    je .yes
    movzx eax, word [edi+26]
    test eax, eax
    jz .no
    dec eax
    loop .walk
.yes:popad
    stc
    ret
.no:popad
    clc
    ret

; Trash selected normal list entry, or restore a selected trash root.
fx_recycle:
    mov byte [d2_ctx], 0
    mov byte [fx_context], 0
    movzx edx, byte [ctx_i]
    movzx eax, byte [fl_ids+edx]
    movzx ecx, byte [fl_ids_hi+edx]
    shl ecx, 8
    or eax, ecx
    dec eax
    mov [fx_target], eax
    mov al, [fl_disk]
    call fs_setdisk
    jc fx_failure
    mov edi, FX_CAT
    call fs3_tools_snapshot
    jc fx_failure
    mov eax, [fx_target]
    call fx_protected
    jc fx_failure
    mov ebx, 1
    call fs3_tools_mark
    jc fx_failure
    call files_list
    jmp redraw
fx_restore:
    mov byte [fx_context], 0
    mov byte [fx_menu], 0
    call fx_selection
    jc .ret
    mov al, [edi+28]
    movzx edx, word [edi+26]
    dec edx
    push edx
    call fs_setdisk
    pop eax
    jc fx_failure
    xor ebx, ebx
    call fs3_tools_mark
    jc fx_failure
    call fx_collect
    call fx_clamp
    jmp redraw
.ret:ret
fx_failure:
    mov byte [d2_err], 0x36
    jmp redraw

; Permanent deletion is postorder and only runs after explicit confirmation.
; Capture membership before deleting any record; never follow a reused ID.
fx_purge:
    call fx_selection
    jc .ret
    mov al, [edi+28]
    movzx edx, word [edi+26]
    dec edx
    mov [fx_target], edx
    call fs_setdisk
    jc .bad
    mov edi, FX_CAT
    call fs3_tools_snapshot
    jc .bad
    mov eax, [fx_target]
    call fx_record
    cmp byte [edi+25], 1
    jne .bad
    mov edi, FX_MAP
    mov ecx, 256
    xor eax, eax
    rep stosd
    xor ebp, ebp
.scan:
    mov eax, ebp
    call fx_record
    cmp byte [edi+24], 1
    jb .next
    cmp byte [edi+24], 2
    ja .next
    mov eax, ebp
    call fx_protected
    jc .next
    mov eax, ebp
    mov ecx, 1024
.walk:
    cmp eax, [fx_target]
    je .member
    call fx_record
    movzx eax, word [edi+26]
    test eax, eax
    jz .next
    dec eax
    loop .walk
    jmp .bad
.member:mov byte [FX_MAP+ebp], 1
.next:inc ebp
    cmp ebp, 1024
    jb .scan
.pass:
    mov byte [fx_progress], 0
    xor ebp, ebp
.leaf:
    cmp byte [FX_MAP+ebp], 1
    jne .more
    mov eax, ebp
    inc eax
    xor ecx, ecx
.child:
    cmp byte [FX_MAP+ecx], 1
    jne .childnext
    mov edx, ecx
    shl edx, 6
    cmp ax, [FX_CAT+edx+26]
    je .more
.childnext:
    inc ecx
    cmp ecx, 1024
    jb .child
    mov eax, ebp
    call fs3_tools_delete
    jc .bad
    mov byte [FX_MAP+ebp], 0
    mov byte [fx_progress], 1
.more:inc ebp
    cmp ebp, 1024
    jb .leaf
    cmp byte [fx_progress], 0
    jne .pass
    mov edi, FX_MAP
    mov ecx, 1024
    mov al, 1
    repne scasb
    je .bad
    clc
.ret:ret
.bad:stc
    ret

fx_clamp:
    mov eax, [fx_count]
    sub eax, [fx_visible]
    jnc .max
    xor eax, eax
.max:cmp [fx_scroll], eax
    jbe .ret
    mov [fx_scroll], eax
.ret:ret
fx_gap dd 0
fx_drive db 0
fx_ioerror db 0
fx_target dd 0
fx_progress db 0
fx_sortby db 0
fx_reverse db 0
fx_selected dd -1
fx_pathptr dd FX_PATH
fx_path_error db "Path unavailable",0
fx_query times 33 db 0
fx_qlen db 0

fx_pathletter db 0
