; ATA PIO and FSM3 physical and virtual volumes
; Подключается из kernel32.asm (%include)

FS_NEW      equ 512                     ; здесь начинается файловая система
FS_SMALL    equ 64                      ; header on small virtual volumes
FSM3_MAGIC  equ 0x334D5346
FS3_DIRN    equ 128                     ; 1024 entries, 64 bytes each
FS3_VDISK_MAX_SECTORS equ 65536          ; 32 MiB virtual volume
FS3_MAX_SECTORS equ 131072               ; 64 MiB physical volume
FS3_BITMAP_DWORDS equ FS3_MAX_SECTORS / 32
FS3_VDISK_KIND equ 3
FS3_EXTENT  equ 0xFFFFFFFE              ; host FAT reservation for virtual sectors
FS_HDR_BUF  equ 0x50000
FAT_BUF     equ 0x50200
DIR_BUF     equ 0x50400
IDF_BUF     equ 0x50600

; Диск cur_drive: 0 - первичный главный (C), 1 - первичный второй (O), 2 - вторичный главный (I)
ata_base_get:
    movzx eax, byte [cur_drive]
    mov edx, 0x1F0
    cmp eax, 2
    jb .r
    mov edx, 0x170
.r: ret

ata_wait_bsy:
    push ecx
    push edx
    mov edx, [ata_base]
    add edx, 7
    mov ecx, 0x8000000                  ; ждём долго: на Windows QEMU запись в файл образа бывает медленной
.l: call cu_pump
    in al, dx
    test al, 0x80
    jz .ok
    dec ecx
    jnz .l
    stc
    jmp .r
.ok:clc
.r: pop edx
    pop ecx
    ret

ata_wait_drq:
    push ecx
    push edx
    mov edx, [ata_base]
    add edx, 7
    mov ecx, 0x8000000                  ; ждём долго: на Windows QEMU запись в файл образа бывает медленной
.l: call cu_pump
    in al, dx
    test al, 0x80
    jnz .c
    test al, 0x21
    jnz .e
    test al, 8
    jnz .ok
.c: dec ecx
    jnz .l
.e: stc
    jmp .r
.ok:clc
.r: pop edx
    pop ecx
    ret

; eax = сектор, bl = команда: выбрать диск и дать команду на один сектор. CF = ошибка
ata_cmd:
    push ecx
    push esi
    mov esi, eax
    call ata_base_get
    mov [ata_base], edx
    call ata_wait_bsy
    jc .e
    mov eax, esi
    shr eax, 24
    and al, 0x0F
    or al, 0xE0
    test byte [cur_drive], 1
    jz .m
    or al, 0x10
.m: mov edx, [ata_base]
    add edx, 6
    out dx, al
    mov edx, [ata_base]
    add edx, 7
    in al, dx
    in al, dx
    in al, dx
    in al, dx
    call ata_wait_bsy
    jc .e
    mov edx, [ata_base]
    add edx, 2
    mov al, 1
    out dx, al
    inc edx
    mov eax, esi
    out dx, al
    inc edx
    mov eax, esi
    shr eax, 8
    out dx, al
    inc edx
    mov eax, esi
    shr eax, 16
    out dx, al
    mov edx, [ata_base]
    add edx, 7
    mov al, bl
    out dx, al
    clc
.e: pop esi
    pop ecx
    ret

; eax = сектор, ebx = куда положить. CF = ошибка
lba_read:
    pushad
    call lba_map
    jc .f
    mov edi, ebx
    mov bl, 0x20
    call ata_cmd
    jc .f
    call ata_wait_drq
    jc .f
    mov edx, [ata_base]
    mov ecx, 256
    cld
    rep insw
    popad
    clc
    ret
.f: popad
    stc
    ret

; eax = сектор, ebx = откуда писать. CF = ошибка
lba_write:
    pushad
    movzx edx, byte [cur_drive]
    bt dword [fat_ro_mask], edx
    jc .f
    call lba_map
    jc .f
    mov esi, ebx
    mov bl, 0x30
    call ata_cmd
    jc .f
    call ata_wait_drq
    jc .f
    mov edx, [ata_base]
    mov ecx, 256
    cld
    rep outsw
    call ata_wait_bsy
    jc .f
    test al, 0x21                    ; ATA error or device fault after transfer
    jnz .f
    popad
    clc
    ret

.f: popad
    stc
    ret

; Сбросить кэш диска cur_drive (после записи файла и форматирования, а не после каждого сектора: так в 1000 раз быстрее)
ata_flush:
    pushad
    call ata_base_get
    mov [ata_base], edx
    call ata_wait_bsy
    jc .r
    mov edx, [ata_base]
    add edx, 7
    mov al, 0xE7
    out dx, al
    call ata_wait_bsy
    jc .r
    test al, 0x21                    ; ATA error or device fault after flush
    jz .r
    stc
.r: popad
    ret

; Диск cur_drive: сколько секторов -> eax. CF = диска нет
ata_identify:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    call ata_base_get
    mov [ata_base], edx
    mov al, 0xA0
    test byte [cur_drive], 1
    jz .m
    or al, 0x10
.m: mov edx, [ata_base]
    add edx, 6
    out dx, al
    mov edx, [ata_base]
    add edx, 7
    in al, dx
    in al, dx
    in al, dx
    in al, dx
    in al, dx
    cmp al, 0
    je .no
    cmp al, 0xFF
    je .no
    call ata_wait_bsy
    jc .no
    mov edx, [ata_base]
    add edx, 2
    xor al, al
    out dx, al
    inc edx
    out dx, al
    inc edx
    out dx, al
    inc edx
    out dx, al
    mov edx, [ata_base]
    add edx, 7
    mov al, 0xEC
    out dx, al
    in al, dx
    test al, al
    jz .no
    call ata_wait_drq
    jc .no
    mov edx, [ata_base]
    mov edi, IDF_BUF
    mov ecx, 256
    cld
    rep insw
    mov eax, [IDF_BUF + 120]
    test eax, eax
    jz .no
    clc
    jmp .e
.no:stc
.e: pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret

; Узнать, какие диски есть
disk_init:
    pushad
    mov dx, 0x3F6                       ; диск не будит процессор прерываниями
    mov al, 2
    out dx, al
    mov dx, 0x376
    out dx, al
    mov edi, dtab                       ; первые три диска - настоящие: C, O, I
    mov esi, dt_letters
    xor ebx, ebx
.dt:mov al, [esi + ebx]
    mov [edi], al
    mov [edi + 1], bl
    mov dword [edi + 2], 0
    mov dword [edi + 6], 0
    add edi, DT_ESZ
    inc ebx
    cmp ebx, 3
    jb .dt
    xor ebx, ebx
.d: mov [cur_drive], bl
    call ata_identify
    jc .no
    call hibernate_disk_geometry
    mov [dk_total + ebx * 4], eax
    mov byte [dk_present + ebx], 1
    jmp .n
.no:mov dword [dk_total + ebx * 4], 0
    mov byte [dk_present + ebx], 0
.n: inc ebx
    cmp ebx, 4
    jb .d
    mov byte [cur_drive], 0
    call scan_disks                     ; найти виртуальные диски
    popad
    ret

; Mount only a checked FSM3 header on its expected sector.
; fs_state: 2 blank, 3 mounted, 4 unknown/damaged, 5 I/O error.
fs_mount:
    pushad
    mov byte [fs_ok], 0
    mov byte [fs_state], 5
    mov byte [fs3_seen], 0
    call fs_header_lba
    mov ebx, FS_HDR_BUF
    call lba_read
    jc .tryfat
    mov byte [fs_state], 4
    cmp dword [FS_HDR_BUF], FSM3_MAGIC
    je .validate
.tryfat:
    cmp dword [F12_CODE], 'F12R'
    jne .notfat
    call fat12_mount
    jc .fat_failed
    mov eax, [f12_clusters]
    imul eax, [F12_STATE+36]
    inc eax
    mov [fs_nclus], eax
    mov byte [fs_state], 6
    mov byte [fs_ok], 1
    jmp .markfat
.fat_failed:
    cmp byte [f12_known], 0
    je .notfat
    mov byte [fs_state], 4
.markfat:
    movzx eax, byte [cur_drive]
    bts dword [fat_ro_mask], eax
    jmp .out
.notfat:
    ; Re-read: probing the BPB must not replace the FSM3 header buffer.
    call fs_header_lba
    mov ebx, FS_HDR_BUF
    call lba_read
    jc .out
    mov edi, FS_HDR_BUF
    xor eax, eax
    mov ecx, 128
    cld
    repe scasd
    jne .out
    mov byte [fs_state], 2
    jmp .out
.validate:
    mov byte [fs3_seen], 1
    inc eax
    cmp eax, [FS_HDR_BUF + 44]
    jne .out
    call fs3_validate
.out:
    popad
    ret

fs_header_lba:
    mov eax, FS_NEW
    cmp dword [cur_size], 0
    je .done
    cmp dword [cur_size], FS_NEW + 2 + FS3_DIRN + 2
    jae .done
    mov eax, FS_SMALL
.done:
    ret

; Format the selected volume; callers authorize the operation.
; Write the mirror, then the primary. Sectors preceding the header are reserved.
fs3_format:
    pushad
    mov eax, [cur_size]
    test eax, eax
    jnz .virtual
    movzx ebx, byte [cur_drive]
    cmp ebx, 3
    jae .fail
    mov eax, [dk_total + ebx * 4]
    jmp .size
.virtual:
    cmp eax, FS3_VDISK_MAX_SECTORS
    ja .fail
.size:
    cmp eax, FS3_MAX_SECTORS
    ja .fail
    mov [fs_total], eax
    call fs_header_lba
    mov [fs_fmtbase], eax
    mov edx, eax
    mov eax, [fs_total]
    sub eax, edx
    jc .fail
    cmp eax, 2 + FS3_DIRN + 2
    jb .fail
    ; One 32-bit FAT entry per 512-byte data cluster.
    sub eax, 2 + FS3_DIRN
    add eax, 127
    shr eax, 7
    mov [fs_fatn], eax
    mov eax, [fs_fmtbase]
    add eax, 2
    mov [fs_fat], eax
    add eax, [fs_fatn]
    mov [fs_dir], eax
    add eax, FS3_DIRN
    cmp eax, [fs_total]
    jae .fail
    mov [fsd_start], eax
    ; Clear only the FAT and directory. The reserved prefix stays intact.
    mov edi, FS_HDR_BUF
    xor eax, eax
    mov ecx, 128
    cld
    rep stosd
    mov eax, [fs_fat]
    mov ecx, [fs_fatn]
    add ecx, FS3_DIRN
.clear:
    mov ebx, FS_HDR_BUF
    call lba_write
    jc .fail
    inc eax
    dec ecx
    jnz .clear
    mov dword [FS_HDR_BUF], FSM3_MAGIC
    mov eax, [fs_total]
    mov [FS_HDR_BUF + 4], eax
    mov eax, [fs_fat]
    mov [FS_HDR_BUF + 8], eax
    mov eax, [fs_fatn]
    mov [FS_HDR_BUF + 12], eax
    mov eax, [fs_dir]
    mov [FS_HDR_BUF + 16], eax
    mov dword [FS_HDR_BUF + 20], FS3_DIRN
    mov eax, [fsd_start]
    mov [FS_HDR_BUF + 24], eax
    mov dword [FS_HDR_BUF + 28], 1024
    mov dword [FS_HDR_BUF + 32], 64
    mov dword [FS_HDR_BUF + 36], 3
    mov eax, [fs_fmtbase]
    inc eax
    mov [FS_HDR_BUF + 44], eax
    ; XOR checksum across the first ten 32-bit header fields.
    xor eax, eax
    mov esi, FS_HDR_BUF
    mov ecx, 10
.xor:
    xor eax, [esi]
    add esi, 4
    dec ecx
    jnz .xor
    mov [FS_HDR_BUF + 40], eax
    ; Mirror first, primary last. Incomplete format is not accepted.
    mov eax, [FS_HDR_BUF + 44]
    mov ebx, FS_HDR_BUF
    call lba_write
    jc .fail
    mov eax, [fs_fmtbase]
    mov ebx, FS_HDR_BUF
    call lba_write
    jc .fail
    call ata_flush
    jc .fail
    call fs_mount
    cmp byte [fs_state], 3
    jne .fail
    popad
    clc
    ret
.fail:
    popad
    stc
    ret

; Validate FSM3 geometry and the matching checksum and mirror.
fs3_validate:
    pushad
    mov byte [fs_ok], 0
    mov dword [fs3_probe_state], 4
    mov eax, [FS_HDR_BUF + 4]
    cmp eax, FS_SMALL + 2 + FS3_DIRN + 2
    jb .bad
    cmp eax, FS3_MAX_SECTORS
    ja .bad                            ; oversized header: never touch its FAT
    movzx ebx, byte [cur_drive]
    mov edx, [dk_total + ebx * 4]
    cmp dword [cur_size], 0
    je .sz
    cmp eax, FS3_VDISK_MAX_SECTORS
    ja .bad
    mov edx, [cur_size]
.sz:cmp eax, edx
    ja .bad
    cmp dword [FS_HDR_BUF + 20], FS3_DIRN
    jne .bad
    cmp dword [FS_HDR_BUF + 28], 1024
    jne .bad
    cmp dword [FS_HDR_BUF + 32], 64
    jne .bad
    cmp dword [FS_HDR_BUF + 36], 3
    jne .bad
    mov eax, [FS_HDR_BUF + 44]
    inc eax
    cmp eax, [FS_HDR_BUF + 8]
    jne .bad                           ; mirror + 1 == FAT start
    mov ecx, [FS_HDR_BUF + 12]
    test ecx, ecx
    jz .bad
    add eax, ecx
    jc .bad
    cmp eax, [FS_HDR_BUF + 16]
    jne .bad
    add eax, FS3_DIRN
    jc .bad
    cmp eax, [FS_HDR_BUF + 24]
    jne .bad
    cmp eax, [FS_HDR_BUF + 4]
    jae .bad
    ; One 32-bit FAT entry per data cluster. Refuse headers whose FAT
    ; cannot describe the full declared data region.
    mov edx, [FS_HDR_BUF + 4]
    sub edx, [FS_HDR_BUF + 24]
    mov ecx, [FS_HDR_BUF + 12]
    cmp ecx, 0x01FFFFFF          ; avoid overflow of FAT sectors * 128
    ja .bad
    shl ecx, 7
    cmp edx, ecx
    ja .bad
    mov eax, [FS_HDR_BUF + 44]
    cmp eax, FS_SMALL + 1
    jb .bad
    cmp eax, FS_NEW + 1
    je .checksum
    cmp eax, FS_SMALL + 1
    jne .bad
.checksum:
    xor edx, edx
    mov esi, FS_HDR_BUF
    mov ecx, 10
.xor:
    xor edx, [esi]
    add esi, 4
    dec ecx
    jnz .xor
    cmp edx, [FS_HDR_BUF + 40]
    jne .bad
    mov eax, [FS_HDR_BUF + 44]
    mov ebx, FAT_BUF
    call lba_read
    jc .io
    mov esi, FS_HDR_BUF
    mov edi, FAT_BUF
    mov ecx, 12
    repe cmpsd
    jne .bad
    ; Publish geometry only when both headers match.
    mov eax, [FS_HDR_BUF + 4]
    mov [fs_total], eax
    mov eax, [FS_HDR_BUF + 8]
    mov [fs_fat], eax
    mov eax, [FS_HDR_BUF + 12]
    mov [fs_fatn], eax
    mov eax, [FS_HDR_BUF + 16]
    mov [fs_dir], eax
    mov dword [fs_dirn], FS3_DIRN
    mov eax, [FS_HDR_BUF + 24]
    mov [fsd_start], eax
    mov edx, [fs_total]
    sub edx, eax
    mov [fs_nclus], edx
    mov byte [fs_ok], 1
    mov dword [fs3_probe_state], 3
    jmp .done
.io:mov dword [fs3_probe_state], 5
.bad:
.done:
    mov eax, [fs3_probe_state]
    mov [fs_state], al
    popad
    ret
fs3_probe_state dd 4

; Выбрать диск по номеру al в таблице dtab (0 C, 1 O, 2 I, дальше виртуальные). CF = нет диска или он не форматирован (lst_st: 1 или 2)
fs_setdisk:
    push ebx
    push eax
    push edx
    mov byte [lst_st], 0
    movzx ebx, al
    cmp ebx, DT_N
    jae .nod
    imul ebx, DT_ESZ
    add ebx, dtab
    cmp byte [ebx], 0
    je .nod
    movzx eax, byte [ebx + 1]
    cmp byte [dk_present + eax], 0
    je .nod
    mov [cur_drive], al
    mov al, [ebx]
    mov [cur_letter], al
    mov eax, [ebx + 2]
    mov [cur_base], eax
    mov eax, [ebx + 6]
    mov [cur_size], eax
    call fs_mount
    mov al, [fs_state]
    mov [ebx+10], al
    cmp byte [fs_ok], 1
    jne .nofs
    mov byte [lst_st], 3
    pop edx
    pop eax
    pop ebx
    clc
    ret
.nofs:
    mov al, [fs_state]
    mov [lst_st], al
    ; Only alert on a recognized FSM3 whose header/mirror is damaged.
    ; Boot scanning remains silent until fs3_alert_ready is set.
    cmp byte [fs3_seen], 1
    jne .bad
    cmp byte [fs3_alert_ready], 1
    jne .bad
    cmp byte [fs_state], 4
    je .fs3_alert
    cmp byte [fs_state], 5
    jne .bad
.fs3_alert:
    mov byte [fs3_alert_pending], 1
    jmp .bad
.nod:
    mov byte [lst_st], 1
.bad:
    pop edx
    pop eax
    pop ebx
    stc
    ret

; таблица цепочек (FAT)
fat_get:
    push ebx
    push esi
    mov esi, eax
    shr eax, 7
    add eax, [fs_fat]
    mov ebx, FAT_BUF
    call lba_read
    jc .e
    and esi, 127
    mov eax, [FAT_BUF + esi * 4]
    pop esi
    pop ebx
    clc
    ret
.e: pop esi
    pop ebx
    stc
    ret

fat_set:
    push eax
    push ebx
    push esi
    mov esi, eax
    shr eax, 7
    add eax, [fs_fat]
    mov [f_lba], eax
    mov ebx, FAT_BUF
    call lba_read
    jc .e
    and esi, 127
    mov [FAT_BUF + esi * 4], edx
    mov eax, [f_lba]
    mov ebx, FAT_BUF
    call lba_write
    jc .e
    pop esi
    pop ebx
    pop eax
    clc
    ret
.e: pop esi
    pop ebx
    pop eax
    stc
    ret

; Занять свободный кусок -> eax. CF = нет места
fat_alloc:
    xor eax, eax
; EAX = first cluster to consider. Streams allocate in ascending order.
fat_alloc_from:
    push ebx
    push ecx
    push edx
    push esi
    cmp eax, [fs_nclus]
    jae .err
    mov edx, eax
    and edx, 127
    and eax, -128
    mov [f_base], eax
    shr eax, 7
    mov ecx, [fs_fat]
    add ecx, eax
.sec:
    mov eax, ecx
    mov ebx, FAT_BUF
    call lba_read
    jc .err
    lea esi, [FAT_BUF + edx * 4]
.ent:
    mov eax, [f_base]
    add eax, edx
    cmp eax, [fs_nclus]
    jae .err
    test eax, eax
    jz .skip
    cmp dword [esi], 0
    jne .skip
    mov dword [esi], 0xFFFFFFFF
    push eax
    mov eax, ecx
    mov ebx, FAT_BUF
    call lba_write
    pop eax
    jc .err
    pop esi
    pop edx
    pop ecx
    pop ebx
    clc
    ret
.skip:
    add esi, 4
    inc edx
    cmp edx, 128
    jb .ent
    xor edx, edx
    add dword [f_base], 128
    inc ecx
    mov eax, [f_base]
    cmp eax, [fs_nclus]
    jb .sec
.err:
    pop esi
    pop edx
    pop ecx
    pop ebx
    stc
    ret

; Освободить цепочку, начиная с куска eax
fat_free:
    push ecx
    push edx
.l: cmp eax, 0xFFFFFFFF
    je .d
    test eax, eax
    jz .d
    cmp eax, [fs_nclus]
    jae .d
    mov ecx, eax
    call fat_get
    jc .d
    push eax
    mov eax, ecx
    xor edx, edx
    call fat_set
    pop eax
    jc .d
    jmp .l
.d: pop edx
    pop ecx
    ret

; Сколько кусков свободно -> eax
fat_count_free:
    cmp byte [fs_state], 6
    jne .fsm3
    mov eax, [f12_free]
    imul eax, [F12_STATE+36]
    ret
.fsm3:
    push ebx
    push ecx
    push edx
    push esi
    mov dword [f_base], 0
    mov dword [f_cnt], 0
    mov ecx, [fs_fat]
.sec:
    mov eax, [f_base]
    cmp eax, [fs_nclus]
    jae .done
    mov eax, ecx
    mov ebx, FAT_BUF
    call lba_read
    jc .done
    mov esi, FAT_BUF
    xor edx, edx
.ent:
    mov eax, [f_base]
    add eax, edx
    cmp eax, [fs_nclus]
    jae .done
    test eax, eax
    jz .skip
    cmp dword [esi], 0
    jne .skip
    inc dword [f_cnt]
.skip:
    add esi, 4
    inc edx
    cmp edx, 128
    jb .ent
    add dword [f_base], 128
    inc ecx
    jmp .sec
.done:
    mov eax, [f_cnt]
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret

; каталог: запись 32 байта (имя 16, размер, первый кусок)
streq:                                  ; esi, edi -> al = 1, если строки одинаковы
    push esi
    push edi
.l: mov al, [esi]
    cmp al, [edi]
    jne .n
    test al, al
    jz .y
    inc esi
    inc edi
    jmp .l
.y: mov al, 1
    jmp .r
.n: xor al, al
.r: pop edi
    pop esi
    ret

; Compatibility for the KAPI directory entry used by built-in modules.
; It keeps the in-memory name/type/size layout used by their GUI.
; Disk reads and writes always use the native 64-byte FSM3 entry.
dir_last_id:
    mov eax, [dir_found_id]
    ret

dir_find:
    push eax
    push ebx
    push ecx
    push edx
    push esi
    movzx eax, byte [fs_par]
    push dword [fs3_folder_id]
    cmp dword [fs3_folder_id], 0
    jne .lookup
    mov [fs3_folder_id], eax
.lookup:
    cmp byte [fs_state], 6
    jne .fsm3
    call fat12_find
    jmp .found
.fsm3:
    call fs3o_find
.found:
    jc .done
    cmp byte [edi + 24], FS3_VDISK_KIND
    je .missing
    inc eax
    mov [dir_found_id], eax
    mov esi, edi
    mov edi, dir_view_entry
    mov ecx, 6
    cld
    rep movsd
    xor eax, eax
    stosd
    stosd
    mov edi, dir_view_entry
    cmp byte [esi], 2
    sete byte [edi + 15]
    mov ax, [esi + 4]
    mov [edi + 26], ax
    mov al, [esi + 6]
    mov [edi + 28], al
    mov ax, [esi + 8]
    mov [edi + 29], ax
    mov al, [esi + 10]
    mov [edi + 31], al
    clc
    jmp .done
.missing:
    stc
.done:
    pop dword [fs3_folder_id]
    pop esi
    pop edx
    pop ecx
    pop ebx
    pop eax
    ret

dir_view_entry: times 32 db 0
dir_found_id dd 0

%macro FS_PARENT_CALL 2
%1:
    push dword [fs3_folder_id]
    push eax
    cmp dword [fs3_folder_id], 0
    jne %%ready
    movzx eax, byte [fs_par]
    mov [fs3_folder_id], eax
%%ready:
    pop eax
    call %2
    pop dword [fs3_folder_id]
    ret
%endmacro

FS_PARENT_CALL file_delete, fs3_delete_root
file_read:
    cmp byte [fs_state], 6
    je fat12_read
    jmp file_read_fsm3
FS_PARENT_CALL file_read_fsm3, fs3_file_read
FS_PARENT_CALL file_write, fs_write_data
FS_PARENT_CALL dir_mkdir, fs3_mkdir_root
FS_PARENT_CALL dir_rename, fs3_rename_root

fs_write_data:
    pushad
    cmp ecx, 4194303
    ja .bad
    mov ebp, ecx
    call fs3o_find
    setnc dl
    jnc .write
    cmp eax, -1
    jne .bad
.write:
    mov ecx, ebp
    mov edi, DATA_BUF
    call fs3_write_buffer
    popad
    ret
.bad:
    popad
    stc
    ret

dir_has_child:
    pushad
    movzx ebp, al
    xor eax, eax
.loop:
    call fs3_dir_read
    jc .has
    cmp byte [edi + 24], 0
    je .next
    cmp [edi + 26], bp
    je .has
.next:
    inc eax
    cmp eax, 1024
    jb .loop
    popad
    clc
    ret
.has:
    popad
    stc
    ret

; List 32 visible entries and their full 16-bit directory IDs.
fs_list:
    pushad
    mov [f_lbuf], edi
    mov byte [lst_n], 0
    call fs_setdisk
    jc .done
    call fs3_preview_root
.done:
    popad
    ret

; Inspect present disks and initialize only blank physical disk images.
fs_pc_scan:
    pushad
    xor ebp, ebp
.disk:
    mov eax, ebp
    call fs_setdisk
    jnc .count
    cmp byte [lst_st], 2
    jne .unavailable
    cmp ebp, 3
    jae .unavailable
    cmp byte [sys_dsk], 0
    jne .unavailable
    cmp ebp, 0
    je .blank_c
    xor eax, eax
    mov ebx, FS_HDR_BUF
    call lba_read
    jc .unavailable
    mov edi, FS_HDR_BUF
    xor eax, eax
    mov ecx, 128
    cld
    repe scasd
    jne .unavailable
    mov eax, FS_SMALL
    mov ebx, FS_HDR_BUF
    call lba_read
    jc .unavailable
    xor eax, eax
    mov edi, FS_HDR_BUF
    mov ecx, 128
    repe scasd
    jne .unavailable
.blank_c:
    call fs3_format
    jc .unavailable
.count:
    call fs3_catalog_count
    jc .damaged
    mov byte [pc_st + ebp], 0
    call fat_count_free
    mov [pc_free + ebp * 4], eax
    mov eax, [fs_nclus]
    dec eax
    mov [pc_tot + ebp * 4], eax
    jmp .next
.damaged:
    mov byte [lst_st], 4
.unavailable:
    mov al, [lst_st]
    mov [pc_st + ebp], al
    mov dword [pc_free + ebp * 4], 0
    mov dword [pc_tot + ebp * 4], 0
.next:
    inc ebp
    cmp ebp, DT_N
    jb .disk
    popad
    ret

; виртуальные диски
; Запись в таблице dtab (12 байт): буква, диск ATA, начало (сектор), размер в секторах (0 - настоящий диск)
DT_N        equ 8
DT_ESZ      equ 12

lba_map:                                ; eax = сектор на текущем диске -> сектор на диске ATA. CF = за пределами
    cmp dword [cur_size], 0
    je .r
    cmp eax, [cur_size]
    jae .bad
    add eax, [cur_base]
.r: clc
    ret
.bad:
    stc
    ret

; ecx = сколько кусков подряд нужно. Нашли: [f_start] = первый. CF = нет места
fat_find_run:
    pushad
    mov [f_cnt], ecx
    mov dword [f_base], 0
    mov dword [f_run], 0
    mov ecx, [fs_fat]
.sec:
    mov eax, ecx
    mov ebx, FAT_BUF
    call lba_read
    jc .no
    mov esi, FAT_BUF
    xor edx, edx
.ent:
    mov eax, [f_base]
    add eax, edx
    cmp eax, [fs_nclus]
    jae .no
    test eax, eax
    jz .used
    cmp dword [esi], 0
    jne .used
    cmp dword [f_run], 0
    jne .go
    mov [f_start], eax
.go:inc dword [f_run]
    mov eax, [f_run]
    cmp eax, [f_cnt]
    jae .found
    jmp .adv
.used:
    mov dword [f_run], 0
.adv:
    add esi, 4
    inc edx
    cmp edx, 128
    jb .ent
    add dword [f_base], 128
    inc ecx
    jmp .sec
.found:
    popad
    clc
    ret
.no:popad
    stc
    ret

; eax = первый кусок, ecx = сколько, edx = что записать в FAT. CF = ошибка диска
fat_mark_range:
    pushad
.l: test ecx, ecx
    jz .ok
    mov [f_cur], eax
    shr eax, 7
    add eax, [fs_fat]
    mov [f_lba], eax
    mov ebx, FAT_BUF
    call lba_read
    jc .e
    mov eax, [f_cur]
    and eax, 127
    lea edi, [FAT_BUF + eax * 4]
    mov ebx, 128
    sub ebx, eax
    cmp ebx, ecx
    jbe .part
    mov ebx, ecx
.part:
    push ecx
    mov ecx, ebx
    mov eax, edx
    cld
    rep stosd
    pop ecx
    mov eax, [f_lba]
    push ebx
    mov ebx, FAT_BUF
    call lba_write
    pop ebx
    jc .e
    mov eax, [f_cur]
    add eax, ebx
    sub ecx, ebx
    jmp .l
.ok:popad
    clc
    ret
.e: popad
    stc
    ret

; Expose validated contiguous virtual volumes from a physical host.
scan_dir:
    pushad
    call fs3_catalog_count
    jc .done
    xor ebp, ebp
.sector:
    mov eax, ebp
    call fs3_dir_read
    jc .done
    mov ecx, 8
.entry:
    cmp byte [edi + 24], FS3_VDISK_KIND
    jne .next
    mov esi, dtab
    mov edx, DT_N
.find:
    mov al, [edi]
    cmp al, [esi]
    je .next
    cmp byte [esi], 0
    je .put
    add esi, DT_ESZ
    dec edx
    jnz .find
    jmp .done
.put:
    mov [esi], al
    mov al, [cur_drive]
    mov [esi + 1], al
    mov eax, [edi + 20]
    add eax, [fsd_start]
    mov [esi + 2], eax
    mov eax, [edi + 16]
    mov [esi + 6], eax
.next:
    add edi, 64
    loop .entry
    add ebp, 8
    cmp ebp, 1024
    jb .sector
.done:
    popad
    ret

; Обойти настоящие диски и заново найти на них виртуальные
scan_disks:
    pushad
    push dword [cur_base]
    push dword [cur_size]
    movzx eax, byte [cur_drive]
    push eax
    movzx eax, byte [cur_letter]
    push eax
    mov edi, dtab + 3 * DT_ESZ
    mov ecx, (DT_N - 3) * DT_ESZ
    xor al, al
    cld
    rep stosb
    xor ebx, ebx
.disk:
    imul edx, ebx, DT_ESZ
    movzx edx, byte [dtab + edx + 1]
    cmp byte [dk_present + edx], 0
    je .next
    mov [cur_drive], dl
    mov dword [cur_base], 0
    mov dword [cur_size], 0
    call fs_mount
    cmp byte [fs_ok], 1
    jne .next
    cmp byte [fs_state], 3
    jne .next
    call scan_dir
.next:
    inc ebx
    cmp ebx, 3
    jb .disk
    cmp byte [dk_present+3], 0
    je .restore
    mov esi, dtab+3*DT_ESZ
    mov ecx, DT_N-3
.free:
    cmp byte [esi], 0
    je .letter
    add esi, DT_ESZ
    loop .free
    jmp .restore
.letter:
    mov al, 'F'
.retry:
    mov edi, dtab
    mov ecx, DT_N
.check:
    cmp al, [edi]
    je .used
    add edi, DT_ESZ
    loop .check
    mov [esi], al
    mov byte [esi+1], 3
    jmp .restore
.used:inc al
    cmp al, 'Z'
    jbe .retry
.restore:
    pop eax
    mov [cur_letter], al
    pop eax
    mov [cur_drive], al
    pop dword [cur_size]
    pop dword [cur_base]
    call fs_mount
    popad
    ret

; dl = диск. Тихо создать на нём виртуальный диск: буква в [f_name], размер в секторах в [f_vsize]. CF = не вышло
try_host:
    pushad
    movzx eax, dl
    cmp byte [dk_present + eax], 0
    je .skip
    push dword [cur_base]
    push dword [cur_size]
    movzx eax, byte [cur_drive]
    push eax
    mov [cur_drive], dl
    mov dword [cur_base], 0
    mov dword [cur_size], 0
    call fs_mount
    cmp byte [fs_ok], 1
    jne .no
    call fs3_catalog_count
    jc .no
    call fs3o_free
    jc .no
    mov [fs_vslot], eax
    mov ecx, [f_vsize]
    call fat_find_run
    jc .no
    mov eax, [f_start]
    add eax, [fsd_start]
    mov [cur_base], eax
    mov eax, [f_vsize]
    mov [cur_size], eax
    call fs3_format
    pushfd
    mov dword [cur_base], 0
    mov dword [cur_size], 0
    call fs_mount
    popfd
    jc .no
    mov eax, [f_start]
    mov ecx, [f_vsize]
    mov edx, FS3_EXTENT
    call fat_mark_range
    jc .no
    mov eax, [fs_vslot]
    call fs3_dir_read
    jc .no
    mov dl, [f_name]
    mov [edi], dl
    mov byte [edi + 24], FS3_VDISK_KIND
    mov edx, [f_vsize]
    mov [edi + 16], edx
    mov edx, [f_start]
    mov [edi + 20], edx
    call fs3o_commit
    jc .no
    jmp .back
.no:stc
.back:
    pop eax
    mov [cur_drive], al
    pop dword [cur_size]
    pop dword [cur_base]
    popad
    ret
.skip:
    popad
    stc
    ret

; Создать виртуальный диск: буква [f_name], размер [f_vsize]. CF = нет места
add_core:
    pushad
    cmp dword [cur_size], 0
    jne .others
    mov dl, [cur_drive]
    call try_host
    jnc .ok
.others:
    xor ebx, ebx
.cand:
    imul edx, ebx, DT_ESZ
    movzx edx, byte [dtab + edx + 1]
    cmp dword [cur_size], 0
    jne .try
    cmp dl, [cur_drive]
    je .nextc
.try:
    call try_host
    jnc .ok
.nextc:
    inc ebx
    cmp ebx, 3
    jb .cand
    call scan_disks
    popad
    stc
    ret
.ok:call scan_disks
    popad
    clc
    ret

; Удалить виртуальный диск: edi = его запись в dtab, буква в [f_name]. CF = не вышло
del_core:
    pushad
    mov byte [dc_ok], 0
    mov dl, [edi + 1]
    push dword [cur_base]
    push dword [cur_size]
    movzx eax, byte [cur_drive]
    push eax
    mov [cur_drive], dl
    mov dword [cur_base], 0
    mov dword [cur_size], 0
    call fs_mount
    cmp byte [fs_ok], 1
    jne .back
    call fs3_catalog_count
    jc .back
    xor eax, eax
.entry:
    call fs3_dir_read
    jc .back
    cmp byte [edi + 24], FS3_VDISK_KIND
    jne .next
    mov dl, [f_name]
    cmp [edi], dl
    je .hit
.next:
    inc eax
    cmp eax, 1024
    jb .entry
    jmp .back
.hit:
    mov edx, [edi + 20]
    mov [f_start], edx
    mov ecx, [edi + 16]
    mov [f_vsize], ecx
    xor edx, edx
    push eax
    xor eax, eax
    mov ecx, 16
    cld
    rep stosd
    pop eax
    call fs3o_commit
    jc .back
    mov eax, [f_start]
    mov ecx, [f_vsize]
    xor edx, edx
    call fat_mark_range
    jc .back
    call ata_flush
    jc .back
    mov byte [dc_ok], 1
.back:
    pop eax
    mov [cur_drive], al
    pop dword [cur_size]
    pop dword [cur_base]
    call scan_disks
    cmp byte [dc_ok], 1
    popad
    ret


; данные дисков
cur_drive   db 0
ata_base    dd 0
dk_present  db 0, 0, 0, 0
dk_total    dd 0, 0, 0, 0
fs_ok       db 0
; fs_state is exported through the append-only kernel variable ABI.
lst_dirs    db 0
lst_ext     dd 0                        ; какие файлы показывать: 0 - .txt и .pcf, иначе расширение (dword)
fs_fmtbase  dd 0
fs_total    dd 0
fs_fat      dd 0
fs_fatn     dd 0
fs_dir      dd 0
fs_dirn     dd 0
fsd_start   dd 0
fs_nclus    dd 0
f_lba       dd 0
f_base      dd 0
f_cnt       dd 0
f_i         dd 0
f_dlba      dd 0
f_first     dd 0
f_nameptr   dd 0
f_n         dd 0
f_ent       dd 0
f_prev      dd 0
f_k         dd 0
f_cur       dd 0
f_lbuf      dd 0
f_ls        dd 0
f_pass      db 0
f_pid       db 0
f_nameptr2  dd 0
dt_letters  db "COIF"
cur_base    dd 0
cur_size    dd 0
cur_letter  db 'C'
dc_ok       db 0
f_run       dd 0
f_start     dd 0
f_name      db 0
f_vsize     dd 0
fs_vslot    dd 0

; Дата и время из CMOS одним числом (24 бита): год-2020 (4), месяц (4), день (5), час (5), минута (6)
fs_now:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    mov edi, tw_buf                     ; время UTC из CMOS -> местное
    call rtc_get
    mov esi, tw_buf
    movsx edx, byte [tz_off]
    call tz_apply
    mov eax, [tw_buf + 16]
    sub eax, 2020
    jns .y1
    xor eax, eax
.y1:cmp eax, 15
    jbe .y2
    mov eax, 15
.y2:mov ebx, eax
    shl ebx, 4
    mov eax, [tw_buf + 12]
    and eax, 15
    or ebx, eax
    shl ebx, 5
    mov eax, [tw_buf + 8]
    and eax, 31
    or ebx, eax
    shl ebx, 5
    mov eax, [tw_buf]
    and eax, 31
    or ebx, eax
    shl ebx, 6
    mov eax, [tw_buf + 4]
    and eax, 63
    or eax, ebx
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret
