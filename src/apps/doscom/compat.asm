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

times (29*512-4096)-($-$$) db 0
