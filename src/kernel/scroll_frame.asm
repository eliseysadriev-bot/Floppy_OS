; The shared scrollbar draws a complete update into RAM before touching VGA.
; 0xFF marks pixels outside the window's drawing and preserves covered areas.
SCROLL_FRAME     equ 0x100000          ; 800 * 600 bytes, below t2_buf
SCROLL_W         equ 800
SCROLL_H         equ 600
SCROLL_ROW_BYTES equ SCROLL_W / 8
SCROLL_UNTOUCHED equ 0xFF

scroll_frame_show:
    cmp word [BOOT_EXT_KB], (SCROLL_W * SCROLL_H + 1023) / 1024
    jb win_show
    call frame_begin
    call win_show
    call frame_end
    ret

frame_begin:
    cmp byte [render_ready], 0
    je .legacy
    inc byte [frame_depth]
    cmp byte [frame_depth], 1
    jne .retained_done
    cmp byte [fs3_alert_active], 0
    jne .retained_done
    pushad
    call cursor_show
    popad
.retained_done:
    ret
.legacy:
    pushad
    inc byte [frame_depth]
    cmp byte [frame_depth], 1
    jne .done
    cmp word [BOOT_EXT_KB], (SCROLL_W * SCROLL_H + 1023) / 1024
    jb .done
    mov al, [cu_on]
    mov [frame_cursor_on], al
    ; Keep the pointer on the previous image while the text update is prepared.
    cmp byte [d2_text], 0
    je .no_pointer
    call cursor_show
.no_pointer:
    mov dword [scroll_first_row], SCROLL_H
    mov dword [scroll_after_row], 0
    cld
    mov edi, SCROLL_FRAME
    mov eax, -1
    mov ecx, SCROLL_W * SCROLL_H / 4
    rep stosd
    mov byte [scroll_frame_active], 1
 .done:
    popad
    ret

frame_end:
    cmp byte [render_ready], 0
    je .legacy
    dec byte [frame_depth]
    jnz .retained_done
    call render_flush
.retained_done:
    ret
.legacy:
    pushad
    dec byte [frame_depth]
    jnz .done
    cmp byte [scroll_frame_active], 0
    je .done
    mov byte [scroll_frame_active], 0
    call cursor_hide
    call scroll_frame_blit
    cmp byte [frame_cursor_on], 0
    je .done
    call cursor_show
.done:
    popad
    ret

; Coordinates have already been clipped by fill_rect.
scroll_frame_rect:
    pushad
    mov eax, [r_y]
    cmp eax, [scroll_first_row]
    jae .bottom
    mov [scroll_first_row], eax
.bottom:
    add eax, [r_h]
    cmp eax, [scroll_after_row]
    jbe .bounds_ready
    mov [scroll_after_row], eax
.bounds_ready:
    imul edi, [r_y], SCROLL_W
    add edi, [r_x]
    add edi, SCROLL_FRAME
    mov edx, [r_h]
    mov ebx, [r_w]
    mov eax, [r_c]
    and eax, 15
    imul eax, 0x01010101
    mov esi, SCROLL_W
    sub esi, ebx
.row:
    mov ecx, ebx
    shr ecx, 2
    rep stosd
    mov ecx, ebx
    and ecx, 3
    rep stosb
    add edi, esi
    dec edx
    jnz .row
    popad
    ret

scroll_frame_blit:
    pushad
    mov eax, [scroll_first_row]
    cmp eax, [scroll_after_row]
    jae .done
    mov dx, 0x3CE
    mov ax, 0x0005                    ; write mode 0
    out dx, ax
    mov ax, 0x0003                    ; replace, no rotate
    out dx, ax
    mov ax, 0x0001                    ; CPU bytes, no set/reset
    out dx, ax
    mov ax, 0xFF08
    out dx, ax
    imul eax, [scroll_after_row], SCROLL_ROW_BYTES
    add eax, VGA
    mov [scroll_end], eax
    imul ebp, [scroll_first_row], SCROLL_ROW_BYTES
    lea esi, [ebp * 8 + SCROLL_FRAME]
    add ebp, VGA
.row:
    xor ecx, ecx
.pack:
    mov eax, [esi]
    cmp eax, [esi + 4]
    jne .pixels
    mov ebx, eax
    rol ebx, 8
    cmp eax, ebx
    jne .pixels
    add esi, 8
    cmp eax, -1
    je .untouched
    and eax, 15
    mov eax, [scroll_spread + eax * 4]
    imul eax, SCROLL_UNTOUCHED
    mov [scroll_row + ecx * 4], eax
    mov byte [scroll_mask + ecx], 0xFF
    jmp .next
.untouched:
    mov byte [scroll_mask + ecx], 0
    jmp .next
.pixels:
    push ecx
    xor ebx, ebx                      ; affected pixels in the VGA byte
    xor edi, edi                      ; one packed byte per VGA plane
    mov ecx, 8
.pixel:
    movzx eax, byte [esi]
    inc esi
    cmp al, SCROLL_UNTOUCHED
    adc ebx, ebx
    and eax, 15
    shl edi, 1
    or edi, [scroll_spread + eax * 4]
    loop .pixel
    pop ecx
    mov [scroll_row + ecx * 4], edi
    mov [scroll_mask + ecx], bl
.next:
    inc ecx
    cmp ecx, SCROLL_ROW_BYTES
    jb .pack

    xor ebx, ebx
.plane:
    mov ecx, ebx
    mov ah, 1
    shl ah, cl
    mov al, 2
    mov dx, 0x3C4
    out dx, ax
    mov edi, ebp
    lea ecx, [scroll_row + ebx]
    push esi
    mov esi, scroll_mask
    mov dx, 0x3CE
    mov byte [scroll_last_mask], 0xFF
.byte:
    mov ah, [esi]
    test ah, ah
    jz .skip_byte
    cmp ah, [scroll_last_mask]
    je .ready
    mov [scroll_last_mask], ah
    mov al, 8
    out dx, ax
.ready:
    cmp ah, 0xFF
    je .write
    mov al, [edi]                    ; load latches before masked VGA writes
.write:
    mov al, [ecx]
    mov [edi], al
.skip_byte:
    inc esi
    inc edi
    add ecx, 4
    cmp esi, scroll_mask + SCROLL_ROW_BYTES
    jb .byte
    pop esi
    mov ax, 0xFF08
    out dx, ax
    inc ebx
    cmp ebx, 4
    jb .plane
    add ebp, SCROLL_ROW_BYTES
    cmp ebp, [scroll_end]
    jb .row
    mov dx, 0x3C4
    mov ax, 0x0F02
    out dx, ax
.done:
    popad
    ret

frame_cursor_on db 0
scroll_first_row dd 0
scroll_after_row dd 0
scroll_end dd 0
frame_depth db 0
scroll_frame_active db 0
scroll_last_mask db 0
scroll_mask times SCROLL_ROW_BYTES db 0
scroll_row times SCROLL_ROW_BYTES dd 0
scroll_spread:
%assign c 0
%rep 16
    dd (c & 1) | ((c & 2) << 7) | ((c & 4) << 14) | ((c & 8) << 21)
%assign c c + 1
%endrep
