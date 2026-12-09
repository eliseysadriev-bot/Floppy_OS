; Shared boot extension: fixed native COM compatibility services.
section .com_compat start=27648 vstart=0x941000 align=1
bits 32
db 'FCX1'
dd 1
times 0x10-($-$$) db 0
jmp near x_init
jmp near x_tick
jmp near x_key
jmp near x_imul
jmp near x_farload
jmp near x_pushall
jmp near x_popall
jmp near x_iret
jmp near x_dos
jmp near x_block
jmp near x_dialog_draw
jmp near x_speaker

x_vec09 equ COM_STATE+0x240
x_vec1c equ COM_STATE+0x244
x_active equ COM_STATE+0x248
x_last equ COM_STATE+0x24C
x_timer equ COM_STATE+0x250
x_pressed equ COM_STATE+0x254
x_release equ COM_STATE+0x258
x_head equ COM_STATE+0x25C
x_tail equ COM_STATE+0x260
x_scan equ COM_STATE+0x264
x_original_sp equ COM_STATE+0x268
x_clock equ COM_STATE+0x2C0
x_ring equ COM_STATE+0x300

x_init:
    pushad
    xor eax, eax
    mov edi, x_vec09
    mov ecx, 0x100/4
    rep stosd
    mov edi, COM_EXTRA
    mov ecx, 65536/4
    rep stosd
    mov esi, 0xFFA6E
    mov edi, COM_FONT
    mov ecx, 1024/4
    rep movsd
    mov dword [x_vec09], 0x10000050
    mov dword [x_vec1c], 0x10000050
    mov byte [COM_MEMORY+0x50], 0xCF
    mov eax, [ticks]
    mov [x_last], eax
    popad
    ret

; Keyboard make/break scancodes stay entirely inside the interpreted guest.
x_key:
    pushad
    cmp dword [x_vec09], 0x10000050
    je .done
    movzx edx, ah
    test edx, edx
    jz .done
    mov eax, [x_pressed]
    test eax, eax
    jz .make
    or eax, 0x80
    call x_enqueue
.make:mov eax, edx
    call x_enqueue
    mov [x_pressed], edx
    mov eax, [ticks]
    add eax, 6
    mov [x_release], eax
.done:popad
    ret
x_enqueue:
    mov ebx, [x_head]
    mov [x_ring+ebx], al
    inc ebx
    and ebx, 15
    cmp ebx, [x_tail]
    jne .store
    inc dword [x_tail]
    and dword [x_tail], 15
.store:mov [x_head], ebx
    ret

; The host PIT already runs at the PC BIOS tick rate (about 18.2 Hz).
; Coalesce overdue timer events, bound IRQ nesting to one handler.
x_tick:
    mov eax, [ticks]
    cmp eax, [x_last]
    je .release
    mov [x_last], eax
    mov byte [x_timer], 1
.release:
    cmp dword [x_pressed], 0
    je .deliver
    sub eax, [x_release]
    js .deliver
    mov eax, [x_pressed]
    or eax, 0x80
    call x_enqueue
    mov dword [x_pressed], 0
.deliver:
    cmp byte [x_active], 0
    jne .done
    cmp byte [g_wait], 0
    jne .done
    test word [G_FL], 0x200
    jz .done
    mov ebx, [x_tail]
    cmp ebx, [x_head]
    je .timer
    mov al, [x_ring+ebx]
    mov [x_scan], al
    inc ebx
    and ebx, 15
    mov [x_tail], ebx
    mov ebp, [x_vec09]
    jmp .vector
.timer:
    cmp byte [x_timer], 0
    je .done
    mov byte [x_timer], 0
    mov ebp, [x_vec1c]
.vector:
    cmp ebp, 0x10000050
    je .done
    movzx eax, word [G_FL]
    call g_push
    movzx eax, word [G_CS]
    call g_push
    movzx eax, word [G_IP]
    call g_push
    mov [G_IP], bp
    shr ebp, 16
    mov [G_CS], bp
    and word [G_FL], ~0x300
    mov byte [x_active], 1
.done:ret

x_iret:
    cmp byte [x_active], 0
    je g_bad
    call g_pop
    mov [G_IP], ax
    call g_pop
    mov [G_CS], ax
    call g_pop
    and ax, 0xED5
    or ax, 2
    mov [G_FL], ax
    mov byte [x_active], 0
    ret

x_imul:
    mov byte [g_width], 1
    call g_decode
    mov edi, [g_rm]
    movsx esi, word [edi]
    cmp byte [g_op], 0x69
    jne .byte
    call g_word
    movsx edx, ax
    jmp .multiply
.byte:call g_fetch
    movsx edx, al
.multiply:
    imul esi, edx
    mov edi, [g_src]
    mov [edi], si
    movsx eax, si
    and word [G_FL], ~0x801
    cmp eax, esi
    je .done
    or word [G_FL], 0x801
.done:ret

x_farload:
    mov byte [g_width], 1
    call g_decode
    mov eax, [g_modrm]
    and eax, 0xC0
    cmp eax, 0xC0
    je g_bad
    mov edi, [g_rm]
    mov edx, COM_MEMORY+65536
    cmp edi, COM_VRAM
    jb .bound
    mov edx, COM_VRAM+65536
    cmp edi, COM_EXTRA
    jb .bound
    mov edx, COM_EXTRA+65536
.bound:lea eax, [edi+4]
    cmp eax, edx
    ja g_bad
    mov ax, [edi]
    mov dx, [edi+2]
    mov edi, [g_src]
    mov [edi], ax
    cmp byte [g_op], 0xC4
    je .es
    mov [G_DS], dx
    ret
.es:mov [G_ES], dx
    ret

x_pushall:
    movzx eax, word [G_SP]
    mov [x_original_sp], eax
    xor ebp, ebp
.next:
    movzx eax, word [G_AX+ebp*2]
    cmp ebp, 4
    jne .push
    mov eax, [x_original_sp]
.push:call g_push
    inc ebp
    cmp ebp, 8
    jb .next
    ret
x_popall:
    mov ebp, 7
.next:
    call g_pop
    cmp ebp, 4
    je .skip
    mov [G_AX+ebp*2], ax
.skip:dec ebp
    jns .next
    ret

x_dos:
    cmp byte [G_AX+1], 0x2C
    je .time
    mov al, [G_AX]
    mov esi, x_vec09
    cmp al, 9
    je .selected
    mov esi, x_vec1c
    cmp al, 0x1C
    jne .error
.selected:
    cmp byte [G_AX+1], 0x35
    je .get
    movzx eax, word [G_DS]
    shl eax, 4
    movzx edx, word [G_DX]
    add eax, edx
    sub eax, 0x10000
    cmp eax, 65536
    jae .error
    mov ax, [G_DX]
    mov [esi], ax
    mov ax, [G_DS]
    mov [esi+2], ax
    jmp .ok
.get:mov ax, [esi]
    mov [G_BX], ax
    mov ax, [esi+2]
    mov [G_ES], ax
.ok:and word [G_FL], ~1
    ret
.error:mov word [G_AX], 1
    or word [G_FL], 1
    ret
.time:
    mov edi, x_clock
    call rtc_get
    mov eax, [x_clock]
    mov [G_CX+1], al
    mov eax, [x_clock+4]
    mov [G_CX], al
    ; Seconds use the same host RTC, never a guest port access.
    mov al, 0x0B
    out 0x70, al
    in al, 0x71
    mov bl, al
    xor al, al
    out 0x70, al
    in al, 0x71
    test bl, 4
    jnz .seconds
    movzx eax, al
    mov edx, eax
    and edx, 15
    shr eax, 4
    imul eax, 10
    add eax, edx
.seconds:mov [G_DX+1], al
    mov byte [G_DX], 0
    jmp .ok

; Checked batching of common descending byte-copy/fill LOOP idioms.
; No guest code executes natively. Exact bytes, segments and bounds are checked.
; Other loops retain instruction-by-instruction interpretation.
x_block:
    cmp byte [g_video], 0x13
    jne .no
    cmp word [G_CS], 0x1000
    jne .no
    cmp dword [g_seg], -1
    jne .no
    cmp dword [g_rep], 0
    jne .no
    movzx esi, word [g_start]
    cmp esi, 65536-11
    ja .no
    lea eax, [esi+1]
    cmp ax, [G_IP]
    jne .no
    add esi, COM_MEMORY
    cmp word [esi], 0xCF89
    jne .no
    cmp byte [esi+2], 0x4F
    jne .no
    movzx ecx, word [G_CX]
    test ecx, ecx
    jz .no
    cmp ecx, 64000
    ja .no
    mov ebx, 4096
    cmp ecx, ebx
    cmovb ebx, ecx
    ; EBX bytes in this chunk; EDX length of decoded loop, EBP cost per byte.
    cmp dword [esi+3], 0x26058A3E
    jne .fill
    cmp dword [esi+7], 0xF5E20588
    jne .no
    cmp word [G_DS], 0x9000
    jne .no
    cmp word [G_ES], 0xA000
    jne .no
    mov edx, 11
    mov ebp, 5
    lea esi, [COM_EXTRA+ecx-1]
    lea edi, [COM_VRAM+ecx-1]
    sub ecx, ebx
    mov al, [COM_EXTRA+ecx]
    mov [G_AX], al
    jmp .copy
.fill:
    cmp dword [esi+3], 0xE2058826
    jne .no
    cmp byte [esi+7], 0xF8
    jne .no
    cmp word [G_ES], 0x9000
    jne .no
    mov edx, 8
    mov ebp, 4
    lea edi, [COM_EXTRA+ecx-1]
    sub ecx, ebx
    mov al, [G_AX]
.copy:
    mov [G_DI], cx
    mov [G_CX], cx
    push ecx
    mov ecx, ebx
    std
    cmp ebp, 5
    jne .fillbytes
    rep movsb
    mov byte [g_vdirty], 1
    jmp .copied
.fillbytes:
    rep stosb
.copied:
    cld
    pop eax
    ; Last DEC DI flags; CF, IF and DF retain their guest values.
    inc ax
    dec ax
    pushfd
    pop ecx
    and ecx, 0x8D4
    and word [G_FL], ~0x8D4
    or [G_FL], cx
    mov cx, [g_start]
    cmp word [G_CX], 0
    jne .repeat
    add cx, dx
.repeat:
    mov [G_IP], cx
    imul ebp, ebx
    dec ebp
    add [g_steps], ebp
    ; Charge bounded native work, while g_steps counts logical instructions.
    add ebx, 15
    shr ebx, 4
    sub [g_budget], ebx
    stc
    ret
.no:
    clc
    ret

; Preserve ASCII case from a validated single-slot VFAT spelling of the
; same 8.3 alias. Unsupported/long names retain a lowercase short alias.
x_lfn:
    pushad
    mov byte [F12_STATE+0x190], 0
    cmp byte [esi], 0x41
    jne .done
    cmp byte [esi+12], 0
    jne .done
    cmp word [esi+26], 0
    jne .done
    mov al, [esi+13]
    mov [F12_STATE+0x191], al
    mov edi, F12_STATE+0x180
    xor ebx, ebx
.next:
    movzx eax, byte [x_lfn_offsets+ebx]
    movzx eax, word [esi+eax]
    test eax, eax
    jz .end
    cmp ebx, 12
    jae .done
    cmp eax, 33
    jb .done
    cmp eax, 127
    jae .done
    stosb
    inc ebx
    cmp ebx, 13
    jb .next
    jmp .done
.end:
    test ebx, ebx
    jz .done
    mov byte [edi], 0
    mov byte [F12_STATE+0x190], 1
.done:
    popad
    ret
x_lfn_offsets db 1,3,5,7,9,14,16,18,20,22,24,28,30
x_namecase:
    pushad
    mov edi, [f12_recordptr]
    xor ecx, ecx
.lower:
    mov al, [edi+ecx]
    test al, al
    jz .candidate
    cmp al, 'A'
    jb .lowernext
    cmp al, 'Z'
    ja .lowernext
    add byte [edi+ecx], 32
.lowernext:
    inc ecx
    jmp .lower
.candidate:
    cmp byte [F12_STATE+0x190], 1
    jne .done
    xor eax, eax
    xor ecx, ecx
.checksum:
    ror al, 1
    add al, [esi+ecx]
    inc ecx
    cmp ecx, 11
    jb .checksum
    cmp al, [F12_STATE+0x191]
    jne .done
    xor ecx, ecx
.compare:
    mov al, [F12_STATE+0x180+ecx]
    cmp al, 'A'
    jb .comparebyte
    cmp al, 'Z'
    ja .comparebyte
    add al, 32
.comparebyte:
    cmp al, [edi+ecx]
    jne .done
    test al, al
    jz .copy
    inc ecx
    cmp ecx, 13
    jb .compare
    jmp .done
.copy:
    mov esi, F12_STATE+0x180
    xor ebx, ebx
.next:
    lodsb
    cmp al, '.'
    jne .case
    inc ebx
.case:
    test ebx, ebx
    jz .store
    cmp al, 'A'
    jb .store
    cmp al, 'Z'
    ja .store
    add al, 32
.store:
    stosb
    test al, al
    jnz .next
.done:
    mov byte [F12_STATE+0x190], 0
    popad
    ret

x_dialog_draw:
    pushad
    mov byte [c_modal_layer], 1
    MODRECT c_dialog_x, c_dialog_y, 8, 8, 384, 216, C_BLACK
    MODRECT c_dialog_x, c_dialog_y, 0, 0, 384, 216, C_BLACK
    MODRECT c_dialog_x, c_dialog_y, 2, 2, 380, 212, C_WHITE
    MODRECT c_dialog_x, c_dialog_y, 2, 38, 380, 2, C_BLACK
    mov esi, c_system
    mov eax, [c_dialog_x]
    mov ebx, [c_dialog_y]
    add ebx, 2
    mov edx, 384
    call sys_modal_center
    mov eax, [c_dialog_x]
    mov ebx, [c_dialog_y]
    mov ecx, 384
    xor edx, edx
    call sys_file_draw
    mov eax, [c_dialog_x]
    add eax, 4
    mov ebx, [c_dialog_y]
    add ebx, 44
    mov ecx, 80
    mov edx, 34
    mov esi, c_file
    mov edi, 1
    call c_button
    mov esi, c_question
    cmp byte [c_dialog], 1
    je .message
    mov esi, c_unsupported
    cmp byte [c_dialog], 2
    je .message
    mov esi, c_invalid
.message:
    mov eax, [c_dialog_x]
    mov ebx, [c_dialog_y]
    add ebx, 98
    mov edx, 384
    call sys_modal_center
    cmp byte [c_dialog], 1
    jne .ok
    mov eax, [c_dialog_x]
    add eax, 24
    mov ebx, [c_dialog_y]
    add ebx, 168
    mov ecx, 160
    mov edx, 34
    mov esi, c_cancel
    mov edi, 6
    call c_button
.ok:
    mov eax, [c_dialog_x]
    add eax, 216
    mov ebx, [c_dialog_y]
    add ebx, 168
    mov ecx, 144
    mov edx, 34
    mov esi, c_ok
    mov edi, 5
    call c_button
    cmp byte [c_menu], 0
    je .done
    mov eax, [c_dialog_x]
    mov ebx, [c_dialog_y]
    mov ecx, 384
    mov dl, 1
    call sys_file_draw
    cmp byte [c_press], 6
    jne .done
    call c_hit
    cmp al, 6
    jne .done
    mov eax, [m_y]
    sub eax, [c_dialog_y]
    cmp eax, 124
    jae .done
    mov eax, [c_dialog_x]
    add eax, 4
    mov ebx, [c_dialog_y]
    add ebx, 84
    mov ecx, 232
    mov edx, 44
    mov esi, c_empty
    mov edi, 6
    call c_button
    mov dword [r_c], C_WHITE
    mov eax, [c_dialog_x]
    add eax, 12
    mov [t_x], eax
    mov eax, [c_dialog_y]
    add eax, 90
    mov [t_y], eax
    mov esi, c_exit
    call draw_big
    mov eax, [c_dialog_x]
    add eax, 136
    mov [t_x], eax
    mov esi, c_exitkey
    call draw_big
.done:
    mov byte [c_modal_layer], 0
    popad
    ret

; Trusted PC Speaker bridge. Guest instructions never execute native I/O.
; Only channel 2 square-wave setup and gate bits 0/1 reach the speaker.
x_speaker:
    pushad
    cmp byte [com_active], 0
    je .stop
    cmp byte [com_paused], 0
    jne .stop
    cmp byte [c_dialog], 0
    jne .stop
    cmp byte [g_fault], 0
    jne .stop
    cmp byte [COM_STATE+0x285], 1
    jne .stop
    cmp byte [COM_STATE+0x280], 3
    jne .stop
    cmp byte [COM_STATE+0x286], 0
    je .program
    in al, 0x61
    and al, 3
    cmp al, 3
    jne .program
    mov ax, [COM_STATE+0x282]
    cmp ax, [COM_STATE+0x288]
    je .done
.program:
    mov ax, [COM_STATE+0x282]
    mov [COM_STATE+0x288], ax
    mov al, 0xB6
    out 0x43, al
    mov ax, [COM_STATE+0x282]
    out 0x42, al
    mov al, ah
    out 0x42, al
    in al, 0x61
    or al, 3
    out 0x61, al
    mov byte [COM_STATE+0x286], 1
    jmp .done
.stop:
    cmp byte [COM_STATE+0x286], 0
    je .done
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    mov byte [COM_STATE+0x286], 0
.done:
    popad
    ret

times 0xC00-($-$$) db 0
%include "src/video/driver32.inc"
times VIDEO_BOOT_OFF-($-$$) db 0
%include "src/video/boot16.inc"
times (29*512-4096)-($-$$) db 0
