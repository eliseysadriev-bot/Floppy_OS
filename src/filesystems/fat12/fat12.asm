; Reserved physical boot prefix, after CMAN/SETG, before FSM3 sector 512.
section .fat12 start=23552 vstart=0x940000 align=1
%include "src/include/fat12abi.inc"
db 'F12R'
dd 1
times 0x10-($-$$) db 0
jmp near f12_mount
jmp near f12_snapshot
jmp near f12_find
jmp near f12_open
jmp near f12_next
jmp near f12_read
jmp near f12_record

f12_base equ F12_STATE+24
f12_total equ F12_STATE+28
f12_capacity equ F12_STATE+32
f12_spc equ F12_STATE+36
f12_fatstart equ F12_STATE+40
f12_fatsectors equ F12_STATE+44
f12_fatcopies equ F12_STATE+48
f12_root equ F12_STATE+52
f12_rootsectors equ F12_STATE+56
f12_data equ F12_STATE+60
f12_parent equ F12_STATE+64
f12_dircluster equ F12_STATE+68
f12_dirsector equ F12_STATE+72
f12_dirlimit equ F12_STATE+76
f12_scanentry equ F12_STATE+80
f12_scanend equ F12_STATE+84
f12_queue equ F12_STATE+88
f12_rootentries equ F12_STATE+92
f12_readcluster equ F12_STATE+96
f12_readsector equ F12_STATE+100
f12_stream_base equ F12_STATE+104
f12_size equ F12_STATE+108
f12_recordptr equ F12_STATE+112
f12_nameptr equ F12_STATE+116
f12_found equ F12_STATE+120
f12_copy_active equ F12_STATE+124

; Physical 512-byte sectors only. Both superfloppy BPB and type-01 MBR.
; Unknown media returns known=0; recognized but invalid FAT returns known=1.
f12_mount:
    mov byte [f12_known], 0
    call fat12_geometry
    mov [f12_copy_active], esi
    test ebx, ebx
    jnz .notfat
    test ecx, ecx
    jnz .notfat
    cmp eax, 4
    jb .notfat
    mov [f12_capacity], eax
    mov [f12_drive], dl
    mov dword [f12_base], 0
    mov ebx, F12_BOOT
    xor eax, eax
    call lba_read
    jc .notfat
    cmp word [F12_BOOT+11], 512
    jne .label
    cmp byte [F12_BOOT], 0xEB
    je .recognize
    cmp byte [F12_BOOT], 0xE9
    jne .label
.recognize:mov byte [f12_known], 1
.label:
    cmp dword [F12_BOOT+54], 'FAT1'
    jne .signature
    mov byte [f12_known], 1
.signature:
    cmp word [F12_BOOT+510], 0xAA55
    jne .invalid
    cmp word [F12_BOOT+11], 512
    je .bpb
    ; Only one FAT12 partition is accepted; no extended partition guessing.
    mov esi, F12_BOOT+446
    xor ebp, ebp
    mov ecx, 4
.partition:
    cmp byte [esi+4], 1
    jne .partnext
    test ebp, ebp
    jnz .invalid
    mov ebp, esi
    mov byte [f12_known], 1
.partnext:add esi, 16
    loop .partition
    test ebp, ebp
    jz .notfat
    mov byte [f12_known], 1
    mov eax, [ebp+8]
    test eax, eax
    jz .invalid
    mov [f12_base], eax
    mov edx, [ebp+12]
    test edx, edx
    jz .invalid
    add eax, edx
    jc .invalid
    cmp eax, [f12_capacity]
    ja .invalid
    mov [f12_capacity], edx
    mov eax, [f12_base]
    mov ebx, F12_BOOT
    call lba_read
    jc .invalid
.bpb:
    ; Recognize a BPB before accepting/rejecting its remaining geometry.
    mov byte [f12_known], 1
    cmp word [F12_BOOT+510], 0xAA55
    jne .invalid
    cmp word [F12_BOOT+11], 512
    jne .invalid
    cmp dword [f12_copy_active], 1
    jne .refresh
    cmp byte [f12_stream], 1
    jne .refresh
    mov al, [f12_drive]
    cmp al, [f12_stream_drive]
    jne .refresh
    mov eax, [f12_base]
    cmp eax, [f12_stream_base]
    jne .refresh
    cmp byte [f12_ready], 1
    je .valid
.refresh:
    mov byte [f12_ready], 0
    mov byte [f12_stream], 0
    movzx eax, byte [F12_BOOT+13]
    test eax, eax
    jz .invalid
    cmp eax, 64
    ja .invalid
    lea edx, [eax-1]
    test eax, edx
    jnz .invalid
    mov [f12_spc], eax
    movzx eax, word [F12_BOOT+14]
    test eax, eax
    jz .invalid
    mov [f12_fatstart], eax
    movzx eax, byte [F12_BOOT+16]
    cmp eax, 1
    jb .invalid
    cmp eax, 2
    ja .invalid
    mov [f12_fatcopies], eax
    movzx eax, word [F12_BOOT+22]
    test eax, eax
    jz .invalid
    cmp eax, 32
    ja .invalid
    mov [f12_fatsectors], eax
    imul eax, [f12_fatcopies]
    add eax, [f12_fatstart]
    jc .invalid
    mov [f12_root], eax
    movzx eax, word [F12_BOOT+17]
    test eax, eax
    jz .invalid
    cmp eax, 4096
    ja .invalid
    mov [f12_rootentries], eax
    add eax, 15
    shr eax, 4
    mov [f12_rootsectors], eax
    add eax, [f12_root]
    jc .invalid
    mov [f12_data], eax
    movzx eax, word [F12_BOOT+19]
    test eax, eax
    jnz .total
    mov eax, [F12_BOOT+32]
.total:
    cmp eax, [f12_capacity]
    ja .invalid
    mov [f12_total], eax
    sub eax, [f12_data]
    jbe .invalid
    xor edx, edx
    div dword [f12_spc]
    test eax, eax
    jz .invalid
    cmp eax, 4085
    jae .invalid
    mov [f12_clusters], eax
    add eax, 2
    imul eax, 3
    inc eax
    shr eax, 1
    mov edx, [f12_fatsectors]
    shl edx, 9
    cmp eax, edx
    ja .invalid
    xor ebp, ebp
.fat:
    mov eax, [f12_fatstart]
    add eax, ebp
    mov ebx, ebp
    shl ebx, 9
    add ebx, F12_FAT
    call f12_sector
    jc .invalid
    cmp dword [f12_fatcopies], 2
    jne .fatnext
    add eax, [f12_fatsectors]
    mov ebx, F12_SECTOR
    call f12_sector
    jc .invalid
    mov esi, ebp
    shl esi, 9
    add esi, F12_FAT
    mov edi, F12_SECTOR
    mov ecx, 128
    repe cmpsd
    jne .invalid
.fatnext:
    inc ebp
    cmp ebp, [f12_fatsectors]
    jb .fat
    mov al, [F12_BOOT+21]
    cmp al, [F12_FAT]
    jne .invalid
    cmp word [F12_FAT+1], 0xFFFF
    jne .invalid
    mov dword [f12_free], 0
    mov ebp, 2
.checkfat:
    mov eax, ebp
    call f12_link
    test eax, eax
    jnz .allocated
    inc dword [f12_free]
    jmp .checknext
.allocated:
    cmp eax, 0xFF7
    jae .checknext
    call f12_cluster_ok
    jc .invalid
.checknext:
    inc ebp
    mov eax, [f12_clusters]
    add eax, 2
    cmp ebp, eax
    jb .checkfat
    mov edi, F12_MAP
    xor eax, eax
    mov ecx, 512/4
    rep stosd
    mov edi, F12_CAT
    mov ecx, 65536/4
    rep stosd
    mov dword [f12_count], 0
    mov dword [f12_parent], 0
    mov dword [f12_dircluster], 0
    call f12_directory
    jc .invalid
    mov dword [f12_queue], 0
.queue:
    mov eax, [f12_queue]
    cmp eax, [f12_count]
    jae .catalogdone
    call f12_record
    inc dword [f12_queue]
    cmp byte [edi+24], 2
    jne .queue
    mov eax, [edi+20]
    mov [f12_dircluster], eax
    mov eax, [f12_queue]
    mov [f12_parent], eax
    call f12_directory
    jc .invalid
    jmp .queue
.catalogdone:
    cmp byte [f12_drive], 2
    jne .ready
    ; I: exposes host input under one native-length display directory.
    cmp dword [f12_count], 1023
    ja .invalid
    call f12_input_root
.ready:
    mov byte [f12_ready], 1
.valid:clc
    ret
.notfat:
.invalid:
    mov byte [f12_ready], 0
    stc
    ret

 ; Wrap only the reserved input disk; other FAT12 disks retain their roots.
; Raw FAT validation finishes before this synthetic read-only directory exists.
f12_input_root:
    mov ecx, [f12_count]
    shl ecx, 4
    lea esi, [F12_CAT+ecx*4-4]
    lea edi, [esi+64]
    std
    rep movsd
    cld
    mov edi, F12_CAT
    xor eax, eax
    mov ecx, 16
    rep stosd
    mov dword [F12_CAT], 'down'
    mov dword [F12_CAT+4], 'load'
    mov byte [F12_CAT+8], 's'
    mov byte [F12_CAT+24], 2
    mov ecx, [f12_count]
    mov edi, F12_CAT+64
.parents:
    test ecx, ecx
    jz .done
    inc word [edi+26]
    add edi, 64
    dec ecx
    jmp .parents
.done:
    inc dword [f12_count]
    ret

; Checked logical sector -> current physical volume. Does not write any media.
f12_sector:
    push eax
    cmp eax, [f12_total]
    jae .bad
    add eax, [f12_base]
    jc .bad
    call lba_read
    pop eax
    ret
.bad:pop eax
    stc
    ret
f12_cluster_ok:
    cmp eax, 2
    jb .bad
    mov edx, [f12_clusters]
    inc edx
    cmp eax, edx
    ja .bad
    cmp eax, 0xFF0
    jae .bad
    clc
    ret
.bad:stc
    ret
f12_link:
    push ebx
    mov ebx, eax
    shr ebx, 1
    add ebx, eax
    movzx ebx, word [F12_FAT+ebx]
    test eax, 1
    jz .even
    shr ebx, 4
.even:mov eax, ebx
    and eax, 0xFFF
    pop ebx
    ret
f12_claim:
    call f12_cluster_ok
    jc .bad
    bts dword [F12_MAP], eax
    jc .bad
    clc
    ret
.bad:stc
    ret

; Validate exact file chain length and forbid crosslinks with any parsed object.
; EAX first cluster, ECX byte count. Directories are claimed while traversing.
f12_file_chain:
    test ecx, ecx
    jnz .nonempty
    test eax, eax
    jnz .bad
    clc
    ret
.nonempty:
    mov ebx, [f12_spc]
    shl ebx, 9
    dec ebx
    add ecx, ebx
    jc .bad
    inc ebx
    push eax
    mov eax, ecx
    xor edx, edx
    div ebx
    mov ecx, eax
    pop eax
    cmp ecx, [f12_clusters]
    ja .bad
.next:
    call f12_claim
    jc .bad
    call f12_link
    dec ecx
    jnz .next
    cmp eax, 0xFF8
    jb .bad
    clc
    ret
.bad:stc
    ret

f12_directory:
    mov dword [f12_dirsector], 0
    mov dword [f12_scanend], 0
    mov byte [F12_STATE+0x190], 0
    cmp dword [f12_dircluster], 0
    jne .cluster
    mov eax, [f12_rootsectors]
    mov [f12_dirlimit], eax
    jmp .read
.cluster:
    mov eax, [f12_dircluster]
    call f12_claim
    jc .bad
    mov eax, [f12_spc]
    mov [f12_dirlimit], eax
.read:
    mov eax, [f12_dircluster]
    test eax, eax
    jz .rootsector
    sub eax, 2
    imul eax, [f12_spc]
    add eax, [f12_data]
    jmp .sector
.rootsector:mov eax, [f12_root]
.sector:
    add eax, [f12_dirsector]
    mov ebx, F12_SECTOR
    call f12_sector
    jc .bad
    mov dword [f12_scanentry], 0
.entry:
    cmp dword [f12_dircluster], 0
    jne .entrylimit
    mov eax, [f12_dirsector]
    shl eax, 4
    add eax, [f12_scanentry]
    cmp eax, [f12_rootentries]
    jae .ok
.entrylimit:
    cmp dword [f12_scanend], 1
    je .nextsector
    mov esi, [f12_scanentry]
    shl esi, 5
    add esi, F12_SECTOR
    cmp byte [esi], 0
    je .endmarker
    cmp byte [esi], 0xE5
    je .entrynext
    cmp byte [esi], '.'
    je .entrynext
    cmp byte [esi+11], 0x0F
    je .longname
    test byte [esi+11], 8
    jnz .entrynext
    test byte [esi+11], 0xC0
    jnz .bad
    cmp word [esi+20], 0
    jne .bad
    mov eax, [f12_count]
    cmp eax, 1024
    jae .bad
    call f12_record
    mov [f12_recordptr], edi
    call f12_name
    jc .bad
    call x_namecase
    mov edi, [f12_recordptr]
    mov eax, [esi+28]
    mov [edi+16], eax
    movzx eax, word [esi+26]
    mov [edi+20], eax
    mov ax, [f12_parent]
    mov [edi+26], ax
    mov eax, [esi+22]
    call f12_date
    mov [edi+28], eax
    mov [edi+32], eax
    mov byte [edi+24], 1
    test byte [esi+11], 0x10
    jz .file
    mov byte [edi+24], 2
    cmp dword [edi+16], 0
    jne .bad
    mov eax, [edi+20]
    call f12_cluster_ok
    jc .bad
    jmp .registered
.file:
    push esi
    mov eax, [edi+20]
    mov ecx, [edi+16]
    call f12_file_chain
    pop esi
    jc .bad
.registered:
    ; Duplicate short names in a directory are ambiguous and fail closed.
    xor ebp, ebp
.duplicates:
    cmp ebp, [f12_count]
    jae .unique
    mov eax, ebp
    call f12_record
    mov ax, [f12_parent]
    cmp ax, [edi+26]
    jne .dupnext
    push esi
    mov esi, [f12_recordptr]
    mov ecx, 16
    repe cmpsb
    pop esi
    je .bad
.dupnext:inc ebp
    jmp .duplicates
.unique:inc dword [f12_count]
    jmp .entrynext
.longname:
    call x_lfn
    jmp .advanceentry
.entrynext:
    mov byte [F12_STATE+0x190], 0
.advanceentry:
    inc dword [f12_scanentry]
    cmp dword [f12_scanentry], 16
    jb .entry
    jmp .nextsector
.endmarker:
    mov dword [f12_scanend], 1
.nextsector:
    inc dword [f12_dirsector]
    mov eax, [f12_dirsector]
    cmp eax, [f12_dirlimit]
    jb .read
    cmp dword [f12_dircluster], 0
    je .ok
    mov eax, [f12_dircluster]
    call f12_link
    cmp eax, 0xFF8
    jae .ok
    mov [f12_dircluster], eax
    mov dword [f12_dirsector], 0
    jmp .cluster
.ok:clc
    ret
.bad:stc
    ret

 ; DOS date/time -> native year-2020/month/day/hour/minute bit fields.
; Native metadata represents years 2020..2035; clamp only that field.
f12_date:
    push ebx
    push ecx
    mov ebx, eax
    shr eax, 25
    add eax, 1980
    sub eax, 2020
    jns .lower
    xor eax, eax
.lower:cmp eax, 15
    jbe .year
    mov eax, 15
.year:shl eax, 4
    mov ecx, ebx
    shr ecx, 21
    and ecx, 15
    or eax, ecx
    shl eax, 5
    mov ecx, ebx
    shr ecx, 16
    and ecx, 31
    or eax, ecx
    shl eax, 5
    mov ecx, ebx
    shr ecx, 11
    and ecx, 31
    or eax, ecx
    shl eax, 6
    shr ebx, 5
    and ebx, 63
    or eax, ebx
    pop ecx
    pop ebx
    ret

; ESI raw entry -> EDI NUL-terminated 8.3 alias, fits native 15-byte names.
f12_name:
    push esi
    xor ecx, ecx
.base:
    mov al, [esi+ecx]
    cmp al, ' '
    je .basepad
    call f12_char
    jc .bad
    stosb
    inc ecx
    cmp ecx, 8
    jb .base
    jmp .extension
.basepad:
    test ecx, ecx
    jz .bad
.pad:
    cmp byte [esi+ecx], ' '
    jne .bad
    inc ecx
    cmp ecx, 8
    jb .pad
.extension:
    cmp byte [esi+8], ' '
    je .extpad
    mov al, '.'
    stosb
.ext:
    mov al, [esi+ecx]
    cmp al, ' '
    je .extpad
    call f12_char
    jc .bad
    stosb
    inc ecx
    cmp ecx, 11
    jb .ext
    jmp .done
.extpad:
    cmp byte [esi+ecx], ' '
    jne .bad
    inc ecx
    cmp ecx, 11
    jb .extpad
.done:mov byte [edi], 0
    pop esi
    clc
    ret
.bad:pop esi
    stc
    ret
f12_char:
    cmp al, 32
    jbe .bad
    cmp al, '/'
    je .bad
    cmp al, 92
    je .bad
    cmp al, '.'
    je .bad
    cmp al, ':'
    je .bad
    cmp al, 0x7F
    je .bad
    push ecx
    push edi
    mov edi, f12_forbidden
    mov ecx, 12
    repne scasb
    pop edi
    pop ecx
    je .bad
    clc
    ret
.bad:stc
    ret

f12_forbidden db 34,42,43,44,59,60,61,62,63,91,93,124

; Canonical 1-based directory IDs match the read-only catalog snapshot.
f12_record:
    shl eax, 6
    lea edi, [F12_CAT+eax]
    ret
f12_snapshot:
    pushad
    cmp byte [f12_ready], 1
    jne .bad
    mov esi, F12_CAT
    mov ecx, 65536/4
    rep movsd
    popad
    clc
    ret
.bad:popad
    stc
    ret
f12_find:
    push ebx
    push ecx
    push edx
    push esi
    mov [f12_nameptr], esi
    xor ebx, ebx
.next:
    cmp ebx, [f12_count]
    jae .missing
    mov eax, ebx
    call f12_record
    mov ax, [fs3_folder_id]
    cmp ax, [edi+26]
    jne .advance
    xor ecx, ecx
.name:
    mov esi, [f12_nameptr]
    mov al, [esi+ecx]
    call f12_fold
    mov dl, al
    mov al, [edi+ecx]
    call f12_fold
    cmp al, dl
    jne .advance
    test al, al
    jz .found
    inc ecx
    cmp ecx, 16
    jb .name
.advance:inc ebx
    jmp .next
.found:mov eax, ebx
    pop esi
    pop edx
    pop ecx
    pop ebx
    clc
    ret
.missing:pop esi
    pop edx
    pop ecx
    pop ebx
    stc
    ret
f12_fold:
    cmp al, 'A'
    jb .r
    cmp al, 'Z'
    ja .r
    or al, 0x20
.r:ret
f12_open:
    mov byte [f12_stream], 0
    call f12_find
    jc .bad
    cmp byte [edi+24], 1
    jne .bad
    mov eax, [edi+16]
    cmp eax, 4194304
    ja .bad
    mov [f12_left], eax
    mov eax, [edi+20]
    mov [f12_readcluster], eax
    mov dword [f12_readsector], 0
    mov al, [f12_drive]
    mov [f12_stream_drive], al
    mov eax, [f12_base]
    mov [f12_stream_base], eax
    mov byte [f12_stream], 1
    mov eax, [f12_left]
    clc
    ret
.bad:stc
    ret
f12_next:
    push ebx
    push ecx
    push edx
    push esi
    cmp dword [f12_left], 0
    je .eof
    cmp byte [f12_stream], 1
    jne .bad
    call fat12_geometry
    cmp dl, [f12_stream_drive]
    jne .bad
    test ebx, ebx
    jnz .bad
    test ecx, ecx
    jnz .bad
    mov ebx, [esp+12]
    mov eax, [f12_readcluster]
    call f12_cluster_ok
    jc .bad
    sub eax, 2
    imul eax, [f12_spc]
    add eax, [f12_data]
    add eax, [f12_readsector]
    call f12_sector
    jc .bad
    inc dword [f12_readsector]
    mov eax, [f12_readsector]
    cmp eax, [f12_spc]
    jb .size
    mov dword [f12_readsector], 0
    mov eax, [f12_readcluster]
    call f12_link
    mov [f12_readcluster], eax
.size:mov eax, [f12_left]
    cmp eax, 512
    jbe .last
    mov eax, 512
.last:sub [f12_left], eax
    jnz .more
    mov byte [f12_stream], 0
.more:
    pop esi
    pop edx
    pop ecx
    pop ebx
    clc
    ret
.eof:xor eax, eax
    jmp .end
.bad:mov eax, -1
.end:mov byte [f12_stream], 0
    pop esi
    pop edx
    pop ecx
    pop ebx
    stc
    ret
f12_read:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    call f12_open
    jc .bad
    cmp eax, 4194303
    ja .bad
    mov [f12_size], eax
    mov edi, DATA_BUF
.next:
    mov ebx, F12_SECTOR
    call f12_next
    jc .end
    mov ecx, eax
    mov esi, F12_SECTOR
    rep movsb
    jmp .next
.end:
    test eax, eax
    jnz .bad
    mov byte [edi], 0
    mov eax, [f12_size]
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    clc
    ret
.bad:mov byte [f12_stream], 0
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    stc
    ret
times 4096-($-$$) db 0
