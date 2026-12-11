; Snapshot the desktop at a point where no app or filesystem operation is
; running. The boot loader and stack stay live; resume enters the event loop.
%include "src/include/hibernate_layout.inc"

HB_LOW        equ 0x10000
HB_PALETTE    equ 0x61400                ; above KBSS, inside the saved region
HB_LOW_END    equ 0x62000
HB_HIGH       equ 0x100000
HB_HIGH_END   equ 0x1D00000              ; includes FloText's long-document buffers
HB_PAINT      equ VID_WALLPAPER
HB_PAINT_END  equ VID_PAINT_END
HB_STAGE      equ VID_CANVAS
HB_BYTES      equ HB_LOW_END - HB_LOW + HB_HIGH_END - HB_HIGH + HB_PAINT_END - HB_PAINT
HB_RAM_KB     equ (HB_STAGE + HB_BYTES) / 1024
HB_BUILD_CRC  equ 0x62000                ; scratch outside both saved regions
HB_DISKS      equ HB_BUILD_CRC + 4
HB_ENABLED    equ HB_BUILD_CRC + 8
HB_HEADER     equ 0x62200
HB_MAGIC      equ 'FH01'
HB_VGA_BYTES  equ 256 * 3

%if HB_DATA_LBA + HB_BYTES / 512 > HB_DISK_BYTES / 512
    %error "Hibernation snapshot does not fit on the system image"
%endif

; Before any kernel variables or loaded modules are changed, fingerprint the
; executable image. Skip the boot menu because it has already used its RAM.
hibernate_init:
    mov dword [HB_DISKS], 0
    mov byte [HB_ENABLED], 0
    cmp dword [BOOT_RAM_KB], HB_RAM_KB
    jb .done
    mov dword [HB_BUILD_CRC], -1
    mov edi, HB_BUILD_CRC
    mov esi, HB_LOW
    mov ecx, 0x1F400
    call fs3cp_crc_update
    mov ebx, hb_modules
.next:
    mov esi, [ebx]
    mov ecx, [ebx + 4]
    call fs3cp_crc_update
    add ebx, 8
    cmp ebx, hb_modules_end
    jb .next
.done:
    ret

hb_modules:
    dd 0x941000,29*512-4096
    dd 0x30000, 8 * 512
    dd 0x34000, 16 * 512
    dd 0x38000, 32 * 512
    dd 0x42000, 48 * 512
    dd 0x3C000, 12 * 512
    dd 0x48000, 64 * 512
    dd 0x50000, 16 * 512
    dd dlg_key, dlg_keys_end - dlg_key
    dd input_fields_start, input_fields_end - input_fields_start
    dd aw_layout_start, aw_layout_end-aw_layout_start
hb_modules_end:

; EAX = ATA sector count, EBX = physical disk. Only provisioned images
; have their filesystem/installer view capped at 64 MiB.
hibernate_disk_geometry:
    cmp eax, (HB_DISK_BYTES+VIDUI_BYTES) / 512
    jne .done
    push ebx
    mov eax, HB_LAYOUT_LBA
    mov ebx, HB_HEADER
    call lba_read
    pop ebx
    mov eax, (HB_DISK_BYTES+VIDUI_BYTES) / 512
    jc .done
    cmp dword [HB_HEADER], HB_LAYOUT_MAGIC
    jne .done
    bts dword [HB_DISKS], ebx
    mov eax, HB_LAYOUT_LBA
.done:
    ret

hibernate_boot:
    cmp dword [BOOT_RAM_KB], HB_RAM_KB
    jb .cold
    movzx eax, byte [sys_dsk]
    bt dword [HB_DISKS], eax
    jnc .cold
    mov byte [HB_ENABLED], 1
    mov eax, HB_COMMIT_LBA
    mov dl, [sys_dsk]
    mov ebx, HB_HEADER
    call ist_rd
    jc .cold
    cmp dword [HB_HEADER], HB_MAGIC
    jne .cold
    mov eax, [HB_BUILD_CRC]
    cmp eax, [HB_HEADER + 4]
    jne .discard
    cmp dword [HB_HEADER + 8], HB_BYTES
    jne .discard
    movzx eax, byte [sys_dsk]
    cmp eax, [HB_HEADER + 16]
    jne .discard
    mov esi, dk_total
    mov edi, HB_HEADER + 20
    mov ecx, 3
    repe cmpsd
    jne .discard

    mov eax, HB_DATA_LBA
    mov ebx, HB_STAGE
.read:
    call lba_read
    jc .discard
    inc eax
    add ebx, 512
    cmp ebx, HB_STAGE + HB_BYTES
    jb .read
    call hibernate_payload_crc
    cmp eax, [HB_HEADER + 12]
    jne .discard
    call hibernate_clear_commit
    jc .cold

    mov esi, HB_STAGE
    mov edi, HB_LOW
    mov ecx, (HB_LOW_END - HB_LOW) / 4
    rep movsd
    mov edi, HB_HIGH
    mov ecx, (HB_HIGH_END - HB_HIGH) / 4
    rep movsd
    mov edi,HB_PAINT
    mov ecx,(HB_PAINT_END-HB_PAINT)/4
    rep movsd
    jmp hibernate_resume

.discard:
    call hibernate_clear_commit
.cold:
    ret

hibernate_save:
    ; Disposable view caches share the staging region, not document storage.
    ; Invalidate before snapshotting so an I/O failure also rebuilds safely.
    mov dword [aw_valid],0
    mov byte [COM_STATE+0x235],0
    ; Capture a regular desktop, with the power dialog and input released.
    mov byte [pw_open], 0
    mov byte [pw_down], 0
    call cursor_hide
    pushfd
    cli
    mov dx, 0x3C7
    xor al, al
    out dx, al
    add dx, 2
    mov edi, HB_PALETTE
    mov ecx, HB_VGA_BYTES
    rep insb
    mov esi, HB_LOW
    mov edi, HB_STAGE
    mov ecx, (HB_LOW_END - HB_LOW) / 4
    rep movsd
    mov esi, HB_HIGH
    mov ecx, (HB_HIGH_END - HB_HIGH) / 4
    rep movsd
    mov esi,HB_PAINT
    mov ecx,(HB_PAINT_END-HB_PAINT)/4
    rep movsd
    popfd
    call wait_start

    push dword [cur_base]
    push dword [cur_size]
    movzx eax, byte [cur_drive]
    push eax
    mov al, [sys_dsk]
    mov [cur_drive], al
    mov dword [cur_base], 0
    mov dword [cur_size], 0

    ; Invalidate first. Publish the commit sector only after flushing all data.
    call hibernate_clear_commit
    jc .error
    mov eax, HB_DATA_LBA
    mov ebx, HB_STAGE
.write:
    call lba_write
    jc .error
    inc eax
    add ebx, 512
    cmp ebx, HB_STAGE + HB_BYTES
    jb .write
    call ata_flush
    jc .error
    call hibernate_payload_crc
    mov [HB_HEADER + 12], eax
    mov dword [HB_HEADER], HB_MAGIC
    mov eax, [HB_BUILD_CRC]
    mov [HB_HEADER + 4], eax
    mov dword [HB_HEADER + 8], HB_BYTES
    movzx eax, byte [sys_dsk]
    mov [HB_HEADER + 16], eax
    mov esi, dk_total
    mov edi, HB_HEADER + 20
    mov ecx, 3
    rep movsd
    mov eax, HB_COMMIT_LBA
    mov ebx, HB_HEADER
    call lba_write
    jc .commit_failed
    call ata_flush
    jc .commit_failed
    add esp, 12
    call wait_end
    jmp power_off

.commit_failed:
    call hibernate_clear_commit
.error:
    pop eax
    mov [cur_drive], al
    pop dword [cur_size]
    pop dword [cur_base]
    call wait_end
    mov al, 0x44
    jmp core_err_raise

hibernate_payload_crc:
    push dword -1
    mov edi, esp
    mov esi, HB_STAGE
    mov ecx, HB_BYTES
    call fs3cp_crc_update
    pop eax
    ret

hibernate_clear_commit:
    mov edi, HB_HEADER
    mov ecx, 512 / 4
    xor eax, eax
    rep stosd
    mov eax, HB_COMMIT_LBA
    mov ebx, HB_HEADER
    call lba_write
    jc .done
    call ata_flush
.done:
    ret

hibernate_resume:
    call render_reset
    mov esp, 0x90000                    ; discard the boot call stack
    mov byte [shift], 0
    mov byte [ctrl], 0
    mov byte [ext], 0
    mov byte [kq_r], 0
    mov byte [kq_w], 0
    mov byte [mp_i], 0
    mov byte [m_btn], 0
    mov byte [m_dirty], 0
    mov byte [btn_old], 0
    mov byte [rb_old], 0
    mov byte [cu_on], 0
    mov dx, 0x3C8
    xor al, al
    out dx, al
    inc dx
    mov esi, HB_PALETTE
    mov ecx, HB_VGA_BYTES
    rep outsb
    call idt_init
    call mouse_init
    sti
    call redraw
    call cursor_show
    jmp desktop_loop
