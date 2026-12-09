; Virtual mode 13h. Guest port accesses never reach physical hardware.
c_title equ COM_STATE+0x200
g_video equ COM_STATE+0x220
g_vdirty equ COM_STATE+0x221
g_pdirty equ COM_STATE+0x222
g_dacstate equ COM_STATE+0x223
g_pwrite equ COM_STATE+0x224
g_pread equ COM_STATE+0x228
g_status equ COM_STATE+0x22C
g_best equ COM_STATE+0x230
g_acmode equ COM_STATE+0x231
g_acsel equ COM_STATE+0x232
g_hostvalid equ COM_STATE+0x233
g_force equ COM_STATE+0x234
g_cachevalid equ COM_STATE+0x235
g_cache_y equ COM_STATE+0x238
g_cache_h equ COM_STATE+0x23C

c_display_init:
    pushad
    mov esi, c_name
    mov edi, c_title
    mov ecx, 16
    rep movsb
    mov esi, c_title
    call strlen
    cmp ecx, 4
    jb .title
    mov byte [c_title+ecx-4], 0
.title:
    mov byte [g_hostvalid], 0
    mov byte [g_cachevalid], 0
    mov dword [g_video], 3
    mov dword [g_pwrite], 0
    mov dword [g_pread], 0
    mov dword [g_status], 0
    xor eax, eax
    mov edi, COM_VRAM
    mov ecx, 65536/4
    rep stosd
    popad
    ret

g_video_mode13:
    mov byte [g_video], 0x13
    mov byte [g_vdirty], 1
    mov byte [g_pdirty], 1
    mov byte [g_changed], 1
    mov byte [c_drag], 0
    mov dword [g_col], 0
    mov dword [g_row], 0
    mov dword [g_pwrite], 0
    mov dword [g_pread], 0
    mov esi, c_vga_default
    mov edi, COM_PALETTE
    mov ecx, 768/4
    rep movsd
    test byte [G_AX], 0x80
    jnz .done
    xor eax, eax
    mov edi, COM_VRAM
    mov ecx, 65536/4
    rep stosd
.done:ret

g_video_pixel:
    cmp byte [G_BX+1], 0
    jne g_bad
    movzx eax, word [G_CX]
    cmp eax, 320
    jae .done
    movzx edx, word [G_DX]
    cmp edx, 200
    jae .done
    imul edx, 320
    add eax, edx
    cmp byte [G_AX+1], 0x0D
    je .read
    mov dl, [G_AX]
    mov [COM_VRAM+eax], dl
    mov byte [g_vdirty], 1
.done:ret
.read:mov al, [COM_VRAM+eax]
    mov [G_AX], al
    ret

; INT 10h DAC single/block set and read. Block buffers stay in guest RAM.
g_video_palette:
    cmp byte [g_video], 0x13
    jne g_bad
    movzx ebx, word [G_BX]
    cmp ebx, 256
    jae g_bad
    mov al, [G_AX]
    cmp al, 0x10
    je .single
    cmp al, 0x15
    je .single
    cmp al, 0x12
    je .block
    cmp al, 0x17
    jne g_bad
.block:
    movzx ecx, word [G_CX]
    mov eax, ebx
    add eax, ecx
    cmp eax, 256
    ja g_bad
    imul ecx, 3
    movzx eax, word [G_ES]
    shl eax, 4
    movzx edx, word [G_DX]
    add eax, edx
    sub eax, 0x10000
    cmp eax, 65536
    jae g_bad
    mov edx, eax
    add edx, ecx
    cmp edx, 65536
    ja g_bad
    lea esi, [COM_MEMORY+eax]
    imul edi, ebx, 3
    add edi, COM_PALETTE
    cmp byte [G_AX], 0x17
    je .readblock
.copy:
    test ecx, ecx
    jz .dirty
    lodsb
    and al, 63
    stosb
    dec ecx
    jmp .copy
.readblock:xchg esi, edi
    rep movsb
    ret
.single:
    imul ebx, 3
    add ebx, COM_PALETTE
    cmp byte [G_AX], 0x15
    je .readsingle
    mov al, [G_DX+1]
    and al, 63
    mov [ebx], al
    mov al, [G_CX+1]
    and al, 63
    mov [ebx+1], al
    mov al, [G_CX]
    and al, 63
    mov [ebx+2], al
.dirty:
    mov byte [g_pdirty], 1
    mov byte [g_vdirty], 1
    ret
.readsingle:
    mov al, [ebx]
    mov [G_DX+1], al
    mov al, [ebx+1]
    mov [G_CX+1], al
    mov al, [ebx+2]
    mov [G_CX], al
    ret

; Checked IN/OUT for virtual VGA/keyboard/PIC and the trusted speaker bridge.
g_video_port:
    movzx edx, word [G_DX]
    cmp byte [g_op], 0xEC
    jae .portready
    call g_fetch
    mov edx, eax
.portready:
    cmp edx, 0x42
    je .allowed
    cmp edx, 0x43
    je .allowed
    cmp edx, 0x61
    je .allowed
    cmp edx, 0x60
    je .allowed
    cmp edx, 0x20
    je .allowed
    cmp byte [g_video], 0x13
    jne g_bad
.allowed:
    mov ecx, 1
    test byte [g_op], 1
    jz .bytes
    inc ecx
.bytes:
    xor ebp, ebp
.next:
    test byte [g_op], 2
    jz .read
    mov al, [G_AX+ebp]
    call g_port_write
    jmp .advance
.read:
    call g_port_read
    mov [G_AX+ebp], al
.advance:
    inc edx
    inc ebp
    loop .next
    ret

g_port_write:
    cmp edx, 0x43
    je .speakercontrol
    cmp edx, 0x42
    je .speakerdata
    cmp edx, 0x61
    je .speakergate
    cmp edx, 0x20
    jne .dac
    cmp al, 0x20
    jne g_bad
    ret
.speakercontrol:
    cmp al, 0xB6
    jne g_bad
    mov byte [COM_STATE+0x284], 0
    ret
.speakerdata:
    cmp byte [COM_STATE+0x284], 0
    jne .high
    mov [COM_STATE+0x282], al
    mov byte [COM_STATE+0x284], 1
    ret
.high:
    mov [COM_STATE+0x283], al
    mov byte [COM_STATE+0x284], 0
    mov byte [COM_STATE+0x285], 1
    jmp comx_speaker
.speakergate:
    and al, 3
    mov [COM_STATE+0x280], al
    jmp comx_speaker
.dac:
    cmp edx, 0x3C7
    je .readindex
    cmp edx, 0x3C8
    je .writeindex
    cmp edx, 0x3C9
    jne g_bad
    mov ebx, [g_pwrite]
    and al, 63
    mov [COM_PALETTE+ebx], al
    inc ebx
    cmp ebx, 768
    jb .next
    xor ebx, ebx
.next:mov [g_pwrite], ebx
    jmp g_video_palette.dirty
.readindex:
    movzx eax, al
    imul eax, 3
    mov [g_pread], eax
    mov byte [g_dacstate], 0
    ret
.writeindex:
    movzx eax, al
    imul eax, 3
    mov [g_pwrite], eax
    mov byte [g_dacstate], 3
    ret

g_port_read:
    cmp edx, 0x61
    jne .keyboard
    mov al, [COM_STATE+0x280]
    ret
.keyboard:
    cmp edx, 0x60
    jne .video
    mov al, [x_scan]
    ret
.video:
    cmp edx, 0x3DA
    je .status
    cmp edx, 0x3C7
    je .state
    cmp edx, 0x3C8
    je .writeindex
    cmp edx, 0x3C9
    jne g_bad
    mov ebx, [g_pread]
    mov al, [COM_PALETTE+ebx]
    inc ebx
    cmp ebx, 768
    jb .next
    xor ebx, ebx
.next:mov [g_pread], ebx
    ret
.status:xor byte [g_status], 8
    mov al, [g_status]
    ret
.state:mov al, [g_dacstate]
    ret
.writeindex:
    push edx
    mov eax, [g_pwrite]
    xor edx, edx
    mov ebx, 3
    div ebx
    pop edx
    ret

; Read the actual host colors including Attribute Controller palette mapping.
; Only the host renderer uses native I/O, never an interpreted guest OUT.
c_host_palette:
    pushad
    mov dx, 0x3C7
    xor al, al
    out dx, al
    mov dx, 0x3C9
    mov edi, COM_HOST_DAC
    mov ecx, 768
.dac:in al, dx
    stosb
    loop .dac
    mov al, 0x10
    call .attribute
    mov [g_acmode], al
    mov al, 0x14
    call .attribute
    mov [g_acsel], al
    xor ecx, ecx
    mov edi, COM_HOST16
.color:
    mov al, cl
    call .attribute
    and eax, 63
    test byte [g_acmode], 0x80
    jz .low
    and eax, 15
    movzx ebx, byte [g_acsel]
    and ebx, 3
    shl ebx, 4
    or eax, ebx
.low:movzx ebx, byte [g_acsel]
    and ebx, 12
    shl ebx, 4
    or eax, ebx
    imul eax, 3
    lea esi, [COM_HOST_DAC+eax]
    movsb
    movsb
    movsb
    inc ecx
    cmp ecx, 16
    jb .color
    popad
    ret
.attribute:
    push eax
    mov dx, 0x3DA
    in al, dx
    pop eax
    or al, 0x20
    mov dx, 0x3C0
    out dx, al
    inc dx
    in al, dx
    movzx eax, al
    ret

c_map_palette:
    pushad
    mov esi, COM_PALETTE
    xor ebp, ebp
.color:
    mov ebx, 0x7FFFFFFF
    mov edi, COM_HOST16
    mov ecx, 16
.candidate:
    call .distance
    cmp eax, ebx
    ja .next
    mov ebx, eax
    mov eax, 16
    sub eax, ecx
    mov [g_best], al
.next:add edi, 3
    loop .candidate
    mov al, [g_best]
    mov [COM_MAP+ebp], al
    add esi, 3
    inc ebp
    cmp ebp, 256
    jb .color
    mov byte [g_pdirty], 0
    popad
    ret
.distance:
    push ebx
    push ecx
    push edx
    xor ecx, ecx
    xor ebx, ebx
.channel:
    movzx eax, byte [esi+ecx]
    movzx edx, byte [edi+ecx]
    sub eax, edx
    imul eax, eax
    add ebx, eax
    inc ecx
    cmp ecx, 3
    jb .channel
    mov eax, ebx
    pop edx
    pop ecx
    pop ebx
    ret

; Fill the native content area (800x520 below the toolbar), nearest neighbour.
; Only changed retained pixels are committed; the pointer stays visible in RAM work.
c_graphics_draw:
    pushad
    cmp byte [g_pdirty], 0
    je .mapped
    call c_map_palette
    mov byte [g_cachevalid], 0
.mapped:
    xor ebp, ebp
.row:
    imul eax, ebp, 320
    lea esi, [COM_VRAM+eax]
    lea edi, [COM_PREVIOUS+eax]
    cmp byte [g_cachevalid], 0
    je .changed
    mov ecx, 80
    repe cmpsd
    je .next
.changed:
    imul eax, ebp, 320
    lea esi, [COM_VRAM+eax]
    lea edi, [COM_PREVIOUS+eax]
    mov ecx, 80
    rep movsd
    mov eax,ebp
    imul eax,[native_doc_h]
    add eax,199
    xor edx, edx
    mov ecx,200
    div ecx
    mov [g_cache_y], eax
    imul edi,eax,VID_MAX_W
    add edi, COM_SURFACE
    lea eax,[ebp+1]
    imul eax,[native_doc_h]
    add eax,199
    xor edx, edx
    div ecx
    sub eax, [g_cache_y]
    mov [g_cache_h], eax
    imul esi, ebp, 320
    add esi, COM_VRAM
    xor ebx, ebx
    mov ecx,[VID_SW]
.pixel:
    movzx eax, byte [esi]
    mov al, [COM_MAP+eax]
    stosb
    add ebx, 320
    cmp ebx,[VID_SW]
    jb .same
    sub ebx,[VID_SW]
    inc esi
.same:
    loop .pixel
    mov edx, [g_cache_h]
    dec edx
.duplicate:
    mov esi,edi
    sub esi,[VID_SW]
    add edi,VID_MAX_W
    sub edi,[VID_SW]
    mov ecx,[VID_SW]
    rep movsb
    dec edx
    jnz .duplicate
    cmp byte [g_force], 0
    jne .next
    mov edi, [g_cache_y]
    imul eax,edi,VID_MAX_W
    add eax, COM_SURFACE
    add edi, 80
    mov edx, [g_cache_h]
    call .copy
.next:
    inc ebp
    cmp ebp, 200
    jb .row
    mov byte [g_cachevalid], 1
    cmp byte [g_force], 0
    je .done
    mov eax, COM_SURFACE
    mov edi, 80
    mov edx,[native_doc_h]
    call .copy
.done:
    mov byte [g_force], 0
    mov byte [g_vdirty], 0
    popad
    ret
.copy:
    mov ebx,VID_MAX_W
    mov ecx,[VID_SW]
    xor esi, esi
    call frame_copy
    jc .copied
    ; Legacy framebuffer fallback, still bounded and clipped.
    mov esi, eax
    mov [r_y], edi
    mov dword [r_w], 1
    mov dword [r_h], 1
.legacyrow:
    mov dword [r_x], 0
    mov ecx,[VID_SW]
.legacypixel:
    movzx eax, byte [esi]
    inc esi
    mov [r_c], eax
    pushad
    call fill_rect
    popad
    inc dword [r_x]
    loop .legacypixel
    inc dword [r_y]
    dec edx
    jnz .legacyrow
.copied:
    ret

%include "src/apps/doscom/vga_palette.inc"
