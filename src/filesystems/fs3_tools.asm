; FSM3 trash metadata: flags bit 0 is a recoverable trash root;
; +36 is its deletion timestamp (same packed clock as +28/+32).
; Parent IDs, names and data chains remain intact until permanent deletion.
fs3_tools_visible:
    pushad
    mov ecx, 1024
.walk:
    cmp byte [edi+25], 0
    jne .bad
    movzx eax, word [edi+26]
    test eax, eax
    jz .ok
    dec eax
    call fs3_dir_read
    jc .bad
    loop .walk
.bad:popad
    stc
    ret
.ok:popad
    clc
    ret

; EDI -> 64 KiB caller buffer. Mount and complete integrity scan first.
fs3_tools_snapshot:
    cmp byte [fs_state], 6
    je fat12_snapshot
    pushad
    mov [fs3_tools_dst], edi
    call fs3_catalog_count
    jc .bad
    xor ebp, ebp
.loop:
    mov eax, ebp
    call fs3_dir_read
    jc .bad
    mov esi, edi
    mov edi, [fs3_tools_dst]
    mov ecx, 128
    cld
    rep movsd
    mov [fs3_tools_dst], edi
    add ebp, 8
    cmp ebp, 1024
    jb .loop
    popad
    clc
    ret
.bad:popad
    stc
    ret
fs3_tools_dst dd 0

; EAX zero-based slot, BL=1 trash or BL=0 restore.
; All checks precede the single directory-sector commit.
fs3_tools_mark:
    pushad
    mov [fs3_tools_slot], eax
    mov [fs3_tools_flag], bl
    cmp eax, 1024
    jae .bad
    cmp bl, 1
    ja .bad
    call fs3_catalog_count
    jc .bad
    mov eax, [fs3_tools_slot]
    call fs3_dir_read
    jc .bad
    cmp byte [edi+24], 1
    jb .bad
    cmp byte [edi+24], 2
    ja .bad
    mov bl, [fs3_tools_flag]
    cmp [edi+25], bl
    je .bad
    test bl, bl
    jnz .set
    ; Restore only into a live parent and without overwriting a name.
    movzx eax, word [edi+26]
    mov [fs3_folder_id], eax
    mov esi, edi
    mov edi, fs3_tools_name
    mov ecx, 4
    rep movsd
    call fs3o_guard
    jc .bad
    mov esi, fs3_tools_name
    call fs3o_find
    jnc .bad
    cmp eax, -1
    jne .bad
    mov eax, [fs3_tools_slot]
    call fs3_dir_read
    jc .bad
.set:
    mov bl, [fs3_tools_flag]
    mov [edi+25], bl
    xor eax, eax
    test bl, bl
    jz .stamp
    call fs_now
.stamp:
    mov [edi+36], eax
    mov eax, [fs3_tools_slot]
    call fs3o_commit
    jc .bad
    popad
    clc
    ret
.bad:popad
    stc
    ret
fs3_tools_slot dd 0
fs3_tools_flag db 0
fs3_tools_name times 16 db 0

; Delete one leaf by stable slot ID. The caller walks a validated subtree
; in postorder. The existing chain validation and commit-before-free apply.
fs3_tools_delete:
    pushad
    cmp eax, 1024
    jae .bad
    mov [fs3o_slot], eax
    mov dword [fs3_folder_id], 0
    call fs3o_guard
    jc .bad
    mov eax, [fs3o_slot]
    call fs3_dir_read
    jc .bad
    cmp byte [edi+24], 1
    jb .bad
    cmp byte [edi+24], 2
    ja .bad
    jmp fs3_delete_root.loaded
.bad:popad
    stc
    ret

; Open a read stream by slot after the caller has validated its snapshot.
; Only the exact chain is checked again; the whole catalog is not rescanned
; for each search candidate. No writer runs concurrently with this call.
fs3_tools_stream:
    cmp byte [fs_state], 6
    jne .fsm3
    cmp eax, [f12_count]
    jae .fat_bad
    call fat12_record
    mov esi, edi
    call fat12_open
    jc .fat_bad
    mov [fs3sr_left], eax
    clc
    ret
.fat_bad:stc
    ret
.fsm3:
    pushad
    mov byte [fs3sr_active], 0
    call fs3_dir_read
    jc .bad
    cmp byte [edi+24], 1
    jne .bad
    cmp byte [edi+25], 0
    jne .bad
    cmp dword [edi+16], 0
    je .empty
    call fs3_check_file_chain
    jc .bad
.empty:
    mov eax, [edi+16]
    mov edx, [edi+20]
    call fs3sr_prepare
    popad
    clc
    ret
.bad:popad
    stc
    ret
