; Retained indexed-colour screen and committed pixels. Separate from app buffers.
; All drawing completes in RAM; only changed groups of eight pixels reach VGA.
RENDER_CANVAS equ 0xD00000
RENDER_FRONT  equ 0xD80000
RENDER_LEFT   equ 0xE00000
RENDER_RIGHT  equ RENDER_LEFT + 600 * 4
RENDER_MIN_KB equ 14 * 1024

frame_available:
    cmp byte [render_ready], 0
    je .no
    stc
    ret
.no:clc
    ret

render_init:
    pushad
    cmp word [BOOT_EXT_KB], RENDER_MIN_KB
    jb .done
    mov byte [render_ready], 1
    mov edi, RENDER_CANVAS
    xor eax, eax
    mov ecx, 800 * 600 / 4
    rep stosd
    call render_reset
.done:
    popad
    ret

; VGA is reset on resume even though the saved RAM screen remains intact.
render_reset:
    pushad
    mov dword [aw_valid], 0
    cmp byte [render_ready], 0
    je .done
    mov edi, RENDER_FRONT
    mov eax, -1
    mov ecx, 800 * 600 / 4
    rep stosd
    mov edi, RENDER_LEFT
    xor eax, eax
    mov ecx, 600
    rep stosd
    mov eax, 100
    mov ecx, 600
    rep stosd
    mov dword [render_first], 0
    mov dword [render_after], 600
    mov byte [render_pending], 1
.done:
    popad
    ret

; r_* are already clipped by fill_rect. Byte ranges are merged per scanline.
render_mark:
    pushad
    mov esi, [r_y]
    mov edi, esi
    add edi, [r_h]
    cmp esi, [render_first]
    jae .last
    mov [render_first], esi
.last:
    cmp edi, [render_after]
    jbe .range
    mov [render_after], edi
.range:
    mov eax, [r_x]
    shr eax, 3
    mov edx, [r_x]
    add edx, [r_w]
    add edx, 7
    shr edx, 3
.row:
    cmp eax, [RENDER_LEFT + esi * 4]
    jae .right
    mov [RENDER_LEFT + esi * 4], eax
.right:
    cmp edx, [RENDER_RIGHT + esi * 4]
    jbe .next
    mov [RENDER_RIGHT + esi * 4], edx
.next:
    inc esi
    cmp esi, edi
    jb .row
    mov byte [render_pending], 1
    popad
    ret

render_rect:
    pushad
    call render_mark
    imul edi, [r_y], 800
    add edi, [r_x]
    add edi, RENDER_CANVAS
    mov ebp, [r_h]
    mov ebx, 800
    sub ebx, [r_w]
    mov eax, [r_c]
    and eax, 15
    imul eax, 0x01010101
    cmp dword [r_fn], 0x18
    je .xor_row
.row:
    mov ecx, [r_w]
    shr ecx, 2
    rep stosd
    mov ecx, [r_w]
    and ecx, 3
    rep stosb
    add edi, ebx
    dec ebp
    jnz .row
    jmp .done
.xor_row:
    mov ecx, [r_w]
    shr ecx, 2
    jz .tail
.words:
    xor [edi], eax
    add edi, 4
    loop .words
.tail:
    mov ecx, [r_w]
    and ecx, 3
    jz .next_xor
.bytes:
    xor [edi], al
    inc edi
    loop .bytes
.next_xor:
    add edi, ebx
    dec ebp
    jnz .xor_row
.done:
    popad
    ret

; EAX=source, EBX=pitch, ESI=x, EDI=y, ECX=w, EDX=h. CF=handled.
frame_copy:
    cmp byte [render_ready], 0
    je .fallback
    pushad
    push dword [r_x]
    push dword [r_y]
    push dword [r_w]
    push dword [r_h]
    mov [render_source], eax
    mov [render_pitch], ebx
    mov eax, esi
    cmp eax, [clp_x0]
    cmovl eax, [clp_x0]
    mov [r_x], eax
    sub eax, esi
    add [render_source], eax
    add ecx, esi
    cmp ecx, [clp_x1]
    cmovg ecx, [clp_x1]
    sub ecx, [r_x]
    jle .done
    mov [r_w], ecx
    mov eax, edi
    cmp eax, [clp_y0]
    cmovl eax, [clp_y0]
    mov [r_y], eax
    sub eax, edi
    imul eax, [render_pitch]
    add [render_source], eax
    add edx, edi
    cmp edx, [clp_y1]
    cmovg edx, [clp_y1]
    sub edx, [r_y]
    jle .done
    mov [r_h], edx
    call render_mark
    imul edi, [r_y], 800
    add edi, [r_x]
    add edi, RENDER_CANVAS
    mov esi, [render_source]
.row:
    push esi
    push edi
    mov ecx, [r_w]
    rep movsb
    pop edi
    pop esi
    add edi, 800
    add esi, [render_pitch]
    dec edx
    jnz .row
.done:
    pop dword [r_h]
    pop dword [r_w]
    pop dword [r_y]
    pop dword [r_x]
    popad
    stc
    ret
.fallback:
    clc
    ret

aw_busy_flush:
    ret
render_flush:
    cmp byte [aw_ctx], 0
    jne aw_busy_flush
    pushad
    cmp byte [render_ready], 0
    je .done
    cmp byte [frame_depth], 0
    jne .done
    cmp byte [render_pending], 0
    je .done
    ; Keep the paused COM restore control above partial native app updates.
    cmp byte [com_active], 0
    je .no_com_overlay
    cmp byte [com_paused], 0
    je .no_com_overlay
    call com_badge
.no_com_overlay:
    mov al, [cu_on]
    mov [render_pointer], al
    ; Leave the pointer visible unless a changed VGA byte overlaps it.
    mov byte [render_pending], 0
    mov dx, 0x3CE
    mov ax, 0x0005
    out dx, ax
    mov ax, 0x0003
    out dx, ax
    mov ax, 0x0001
    out dx, ax
    mov ax, 0xFF08
    out dx, ax
    mov eax, [render_first]
    mov [render_y], eax
.row:
    mov eax, [render_y]
    cmp eax, [render_after]
    jae .finish
    mov ecx, [RENDER_LEFT + eax * 4]
    mov ebx, [RENDER_RIGHT + eax * 4]
    mov dword [RENDER_LEFT + eax * 4], 100
    mov dword [RENDER_RIGHT + eax * 4], 0
    cmp ecx, ebx
    jae .next_row
    mov [render_l], ecx
    mov [render_r], ebx
    mov byte [render_changed], 0
    imul esi, eax, 800
    lea edi, [RENDER_FRONT + esi]
    add esi, RENDER_CANVAS
    lea esi, [esi + ecx * 8]
    lea edi, [edi + ecx * 8]
.pack:
    mov byte [render_mask + ecx], 0
    mov eax, [esi]
    cmp eax, [edi]
    jne .changed
    mov eax, [esi+4]
    cmp eax, [edi+4]
    je .unchanged
.changed:
    cmp byte [cu_on], 0
    je .pointer_ready
    mov eax, [render_y]
    cmp eax, [cu_y]
    jb .pointer_ready
    sub eax, [cu_y]
    cmp eax, [cu_h]
    jae .pointer_ready
    mov eax, [cu_x]
    shr eax, 3
    cmp ecx, eax
    jb .pointer_ready
    add eax, [cu_b]
    cmp ecx, eax
    jae .pointer_ready
    pushad
    call cursor_hide
    ; cursor_restore uses VGA write mode 1; resume retained write mode 0.
    mov dx, 0x3CE
    mov ax, 0x0005
    out dx, ax
    popad
.pointer_ready:
    mov eax, [esi]
    mov [edi], eax
    mov eax, [esi+4]
    mov [edi+4], eax
    mov byte [render_mask + ecx], 1
    mov byte [render_changed], 1
    push ecx
    xor edx, edx
    mov ecx, 8
.pixels:
    movzx eax, byte [esi]
    inc esi
    and eax, 15
    shl edx, 1
    or edx, [scroll_spread + eax * 4]
    loop .pixels
    pop ecx
    mov [render_row + ecx], dl
    shr edx, 8
    mov [render_row + 100 + ecx], dl
    shr edx, 8
    mov [render_row + 200 + ecx], dl
    shr edx, 8
    mov [render_row + 300 + ecx], dl
    jmp .packed
.unchanged:
    add esi, 8
.packed:
    add edi, 8
    inc ecx
    cmp ecx, [render_r]
    jb .pack
    cmp byte [render_changed], 0
    je .next_row
    xor ebx, ebx
.plane:
    mov ecx, ebx
    mov ah, 1
    shl ah, cl
    mov al, 2
    mov dx, 0x3C4
    out dx, ax
    imul esi, ebx, 100
    add esi, render_row
    imul edi, [render_y], 100
    add edi, VGA
    mov ecx, [render_l]
.write:
    cmp byte [render_mask + ecx], 0
    je .skip
    mov al, [esi + ecx]
    mov [edi + ecx], al
.skip:
    inc ecx
    cmp ecx, [render_r]
    jb .write
    inc ebx
    cmp ebx, 4
    jb .plane
.next_row:
    inc dword [render_y]
    jmp .row
.finish:
    mov dx, 0x3C4
    mov ax, 0x0F02
    out dx, ax
    mov dword [render_first], 600
    mov dword [render_after], 0
    cmp byte [render_pointer], 0
    je .done
    call cursor_show
.done:
    popad
    ret

; Direct RAM glyph rendering: mark one clipped glyph, not every 2x2 dot.
render_big:
    pushad
    call ui_tr
    mov eax, [t_x]
    mov [render_gx], eax
.char:
    lodsb
    test al, al
    jz .done
    movzx ebp, al
    shl ebp, 4
    add ebp, [0x500]
    mov eax, [render_gx]
    mov ecx, eax
    add ecx, 16
    mov [render_gendx], ecx
    cmp eax, [clp_x0]
    cmovl eax, [clp_x0]
    cmp ecx, [clp_x1]
    cmovg ecx, [clp_x1]
    sub ecx, eax
    jle .next
    mov [r_x], eax
    mov [render_gx0], eax
    mov [r_w], ecx
    add eax, ecx
    mov [render_gx1], eax
    mov eax, [t_y]
    mov ecx, eax
    add ecx, 32
    mov [render_gendy], ecx
    cmp eax, [clp_y0]
    cmovl eax, [clp_y0]
    cmp ecx, [clp_y1]
    cmovg ecx, [clp_y1]
    sub ecx, eax
    jle .next
    mov [r_y], eax
    mov [render_gy0], eax
    dec eax
    mov [render_gy0b], eax
    mov [r_h], ecx
    inc eax
    add eax, ecx
    mov [render_gy1], eax
    dec eax
    mov [render_gy1b], eax
    call render_mark
    mov edx, [t_y]
    imul ebx, edx, 800
    add ebx, RENDER_CANVAS
.row:
    movzx eax, byte [ebp]
    inc ebp
    mov ecx, [render_gx]
.bit:
    test al, 0x80
    jz .next_bit
    push eax
    mov eax, [r_c]
    and eax, 15
    imul eax, 0x0101
    cmp ecx, [render_gx0]
    jl .edge
    lea edi, [ecx+1]
    cmp edi, [render_gx1]
    jge .edge
    cmp edx, [render_gy0]
    jl .edge
    cmp edx, [render_gy1b]
    jge .edge
    mov [ebx+ecx], ax
    mov [ebx+ecx+800], ax
    jmp .painted
.edge:
    mov edi, ecx
    call .column
    inc edi
    call .column
.painted:
    pop eax
.next_bit:
    add ecx, 2
    shl al, 1
    cmp ecx, [render_gendx]
    jl .bit
    add edx, 2
    add ebx, 1600
    cmp edx, [render_gendy]
    jl .row
.next:
    add dword [render_gx], 16
    jmp .char
.column:
    cmp edi, [render_gx0]
    jl .return
    cmp edi, [render_gx1]
    jge .return
    cmp edx, [render_gy0]
    jl .lower
    cmp edx, [render_gy1]
    jge .lower
    mov [ebx+edi], al
.lower:
    cmp edx, [render_gy0b]
    jl .return
    cmp edx, [render_gy1b]
    jge .return
    mov [ebx+edi+800], al
.return:
    ret
.done:
    popad
    ret

render_gx dd 0
render_gendx dd 0
render_gendy dd 0
render_gx0 dd 0
render_gx1 dd 0
render_gy0 dd 0
render_gy1 dd 0
render_gy0b dd 0
render_gy1b dd 0
RENDER_DESKTOP equ 0xE10000
render_desktop_valid db 0
render_ready db 0
render_pending db 0
render_pointer db 0
render_changed db 0
render_first dd 600
render_after dd 0
render_source dd 0
render_pitch dd 0
render_y dd 0
render_l dd 0
render_r dd 0
render_mask times 100 db 0
render_row times 400 db 0
