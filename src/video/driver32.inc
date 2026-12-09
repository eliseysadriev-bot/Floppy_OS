; Linear framebuffer renderer. All retained pixels are tagged indices or RGB.
; Fixed extension entry points avoid growing the full legacy KAPI table.
bits 32
v_module_start:
    db 'VD32'
    dd 1
    times 0x10-($-v_module_start) db 0
    jmp near v_init
    jmp near v_reset
    jmp near v_mark
    jmp near v_rect
    jmp near v_copy
    jmp near v_flush
    jmp near v_glyph
    jmp near v_pointer
    jmp near v_pointer_restore
    jmp near v_color
    jmp near v_layout
    jmp near v_root
v_context equ VIDEO_STATE+0x600
v_pending equ VIDEO_STATE+0x604
v_y equ VIDEO_STATE+0x608
v_x equ VIDEO_STATE+0x60C
v_end equ VIDEO_STATE+0x610
v_rgb equ VIDEO_STATE+0x614
v_index equ VIDEO_STATE+0x618
v_source equ VIDEO_STATE+0x61C
v_source_pitch equ VIDEO_STATE+0x620
v_source_rgb equ VIDEO_STATE+0x624
v_dest equ VIDEO_STATE+0x628
v_copy_w equ VIDEO_STATE+0x62C
v_copy_h equ VIDEO_STATE+0x630
v_char_x equ VIDEO_STATE+0x634
v_font equ VIDEO_STATE+0x638
v_character equ VIDEO_STATE+0x63C
v_gx equ VIDEO_STATE+0x640
v_gy equ VIDEO_STATE+0x644
v_pointer_old equ VIDEO_STATE+0x648
v_init:
    pushad
    push esi
    mov edi,VIDEO_STATE
    xor eax,eax
    mov ecx,0x800/4
    rep stosd
    pop esi
    mov [v_context],esi
    cmp dword [VIDEO_BOOT_INFO],'VDSP'
    jne .no
    mov byte [VID_ACTIVE],1
    mov eax,[VIDEO_BOOT_INFO+16]
    mov [VID_FB],eax
    movzx eax,word [VIDEO_BOOT_INFO+8]
    mov [VID_PW],eax
    mov ecx,800
    cmp eax,ecx
    cmovb eax,ecx
    mov [VID_SW],eax
    mov [VID_DRAW_W],eax
    mov [clp_x1],eax
    movzx eax,word [VIDEO_BOOT_INFO+10]
    mov [VID_PH],eax
    mov ecx,600
    cmp eax,ecx
    cmovb eax,ecx
    mov [VID_SH],eax
    mov [VID_DRAW_H],eax
    mov [clp_y1],eax
    movzx eax,word [VIDEO_BOOT_INFO+12]
    mov [VID_PITCH],eax
    movzx eax,byte [VIDEO_BOOT_INFO+7]
    mov [VID_BPP],eax
    movzx eax,byte [VIDEO_BOOT_INFO+6]
    mov [VID_COLORS],eax
    movzx eax,word [VIDEO_BOOT_INFO+20]
    mov [VID_UI_SCALE],eax
    movzx eax,word [VIDEO_BOOT_INFO+22]
    mov [VID_TEXT_SCALE],eax
    movzx eax,byte [VIDEO_BOOT_INFO+24]
    mov [VID_CFG_TRIAL],eax
    call v_layout
    mov esi,v_legacy_palette
    mov edi,VID_PALETTE
    mov ecx,16
    rep movsd
    call v_palette_extended
    mov edi,VID_CANVAS
    mov eax,VID_INDEX_FLAG
    mov ecx,VID_FRAME_BYTES/4
    rep stosd
    call v_reset
    popad
    stc
    ret
.no:
    mov dword [VID_SW],800
    mov dword [VID_SH],600
    mov dword [VID_DRAW_W],800
    mov dword [VID_DRAW_H],600
    mov dword [VID_GLYPH_W],16
    mov dword [VID_GLYPH_H],32
    mov dword [VID_EN_X],640
    mov dword [VID_EN_Y],508
    mov dword [VID_CLOCK_X],668
    popad
    clc
    ret
v_reset:
    pushad
    mov edi,VID_FRONT
    mov eax,-1
    mov ecx,VID_FRAME_BYTES/4
    rep stosd
    mov edi,VID_DIRTY
    xor eax,eax
    mov ecx,VID_MAX_H
    rep stosd
    mov eax,[VID_SW]
    mov ecx,VID_MAX_H
    rep stosd
    mov byte [v_pending],1
    mov byte [VID_PTR_ON],0
    popad
    ret
v_mark:
    pushad
    mov esi,[r_y]
    mov edi,esi
    add edi,[r_h]
    mov eax,[r_x]
    mov edx,eax
    add edx,[r_w]
.row:
    cmp eax,[VID_DIRTY+esi*4]
    jae .right
    mov [VID_DIRTY+esi*4],eax
.right:
    cmp edx,[VID_DIRTY+VID_MAX_H*4+esi*4]
    jbe .next
    mov [VID_DIRTY+VID_MAX_H*4+esi*4],edx
.next:
    inc esi
    cmp esi,edi
    jb .row
    mov byte [v_pending],1
    popad
    ret
; R_C keeps the legacy index ABI; bit 24 marks a literal 24-bit RGB color.
v_encode:
    test eax,VID_RGB_FLAG
    jnz .rgb
    and eax,255
    or eax,VID_INDEX_FLAG
    ret
.rgb:and eax,0xFFFFFF
    ret
v_rect:
    pushad
    call v_mark
    imul edi,[r_y],VID_ROW
    mov eax,[r_x]
    lea edi,[VID_CANVAS+edi+eax*4]
    mov ebp,[r_h]
    mov ebx,VID_ROW
    mov ecx,[r_w]
    shl ecx,2
    sub ebx,ecx
    mov eax,[r_c]
    call v_encode
.row:
    mov ecx,[r_w]
    cmp dword [r_fn],0x18
    je .xor
    rep stosd
    jmp .advance
.xor:
    test dword [edi],VID_INDEX_FLAG
    jz .raw_xor
    xor dword [edi],15
    jmp .xnext
.raw_xor:xor dword [edi],0xFFFFFF
.xnext:add edi,4
    loop .xor
.advance:
    add edi,ebx
    dec ebp
    jnz .row
    popad
    ret
; Existing bitmap sources are indexed bytes. Retained/paint regions use dwords.
v_copy:
    pushad
    push dword [r_x]
    push dword [r_y]
    push dword [r_w]
    push dword [r_h]
    mov [v_source],eax
    mov [v_source_pitch],ebx
    mov byte [v_source_rgb],0
    cmp eax,VID_WALLPAPER
    jb .clip
    cmp eax,VID_AW_BACK+VID_FRAME_BYTES
    jae .clip
    mov byte [v_source_rgb],1
.clip:
    mov eax,esi
    cmp eax,[clp_x0]
    cmovl eax,[clp_x0]
    mov [r_x],eax
    sub eax,esi
    cmp byte [v_source_rgb],0
    je .xoffset
    shl eax,2
.xoffset:add [v_source],eax
    add ecx,esi
    cmp ecx,[clp_x1]
    cmovg ecx,[clp_x1]
    sub ecx,[r_x]
    jle .done
    mov [v_copy_w],ecx
    mov [r_w],ecx
    mov eax,edi
    cmp eax,[clp_y0]
    cmovl eax,[clp_y0]
    mov [r_y],eax
    sub eax,edi
    imul eax,[v_source_pitch]
    add [v_source],eax
    add edx,edi
    cmp edx,[clp_y1]
    cmovg edx,[clp_y1]
    sub edx,[r_y]
    jle .done
    mov [v_copy_h],edx
    mov [r_h],edx
    call v_mark
    imul edi,[r_y],VID_ROW
    mov eax,[r_x]
    lea edi,[VID_CANVAS+edi+eax*4]
.row:
    mov esi,[v_source]
    push edi
    mov ecx,[v_copy_w]
    cmp byte [v_source_rgb],0
    jne .dwords
.bytes:
    movzx eax,byte [esi]
    inc esi
    or eax,VID_INDEX_FLAG
    stosd
    loop .bytes
    jmp .next
.dwords:rep movsd
.next:
    pop edi
    add edi,VID_ROW
    mov eax,[v_source_pitch]
    add [v_source],eax
    dec dword [v_copy_h]
    jnz .row
.done:
    pop dword [r_h]
    pop dword [r_w]
    pop dword [r_y]
    pop dword [r_x]
    popad
    stc
    ret
; Resolve a tagged pixel. EAX=display RGB, EDX=index for an 8-bit adapter mode.
v_color:
    test eax,VID_INDEX_FLAG
    jz .raw
    and eax,255
    mov edx,eax
    mov eax,[VID_PALETTE+eax*4]
    cmp dword [VID_COLORS],2
    jae .ret
.raw:
    and eax,0xFFFFFF
    cmp dword [VID_COLORS],4
    je .ret
    cmp dword [VID_COLORS],0
    jne .not_bw
    mov edx,eax
    shr edx,16
    imul edx,77
    mov ecx,eax
    shr ecx,8
    and ecx,255
    imul ecx,150
    add edx,ecx
    and eax,255
    imul eax,29
    add eax,edx
    cmp eax,32768
    sbb eax,eax
    not eax
    and eax,0xFFFFFF
    xor edx,edx
    test eax,eax
    jz .ret
    mov edx,15
    ret
.not_bw:
    cmp dword [VID_COLORS],3
    je .cube
    ; Nearest native 4/16-color entry; keep literal image data unchanged.
    mov [v_rgb],eax
    push ebx
    push esi
    push edi
    push ebp
    mov ebp,0x7FFFFFFF
    xor ebx,ebx
    xor edi,edi
.nearest:
    cmp dword [VID_COLORS],1
    jne .index
    movzx esi,byte [v_four+ebx]
    jmp .distance
.index:mov esi,ebx
.distance:
    mov eax,[v_rgb]
    and eax,255
    mov ecx,[VID_PALETTE+esi*4]
    and ecx,255
    sub eax,ecx
    imul eax,eax
    mov edx,eax
    mov eax,[v_rgb]
    shr eax,8
    and eax,255
    mov ecx,[VID_PALETTE+esi*4]
    shr ecx,8
    and ecx,255
    sub eax,ecx
    imul eax,eax
    add edx,eax
    mov eax,[v_rgb]
    shr eax,16
    mov ecx,[VID_PALETTE+esi*4]
    shr ecx,16
    sub eax,ecx
    imul eax,eax
    add edx,eax
    cmp edx,ebp
    jae .more
    mov ebp,edx
    mov edi,esi
.more:
    inc ebx
    mov ecx,16
    cmp dword [VID_COLORS],1
    jne .limit
    mov ecx,4
.limit:
    cmp ebx,ecx
    jb .nearest
    mov edx,edi
    mov eax,[VID_PALETTE+edi*4]
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.cube:
    push eax
    and eax,255
    imul eax,5
    add eax,127
    xor edx,edx
    mov ecx,255
    div ecx
    mov ebx,eax
    pop eax
    push eax
    shr eax,8
    and eax,255
    imul eax,5
    add eax,127
    xor edx,edx
    div ecx
    imul eax,6
    add ebx,eax
    pop eax
    shr eax,16
    imul eax,5
    add eax,127
    xor edx,edx
    div ecx
    imul eax,36
    lea edx,[ebx+eax+16]
    mov eax,[VID_PALETTE+edx*4]
.ret:ret
v_flush:
    pushad
    mov esi,[v_context]
    test esi,esi
    jz .done
    mov eax,[esi+4]
    cmp byte [eax],0
    jne .done
    mov eax,[esi+8]
    cmp byte [eax],0
    jne .done
    cmp byte [v_pending],0
    je .done
    mov byte [v_pending],0
    mov al,[VID_PTR_ON]
    mov [v_pointer_old],al
    call v_pointer_restore
    call v_palette_read
    mov dword [v_y],0
.row:
    mov ebp,[v_y]
    cmp ebp,[VID_SH]
    jae .finish
    mov eax,[VID_DIRTY+ebp*4]
    mov [v_x],eax
    mov eax,[VID_DIRTY+VID_MAX_H*4+ebp*4]
    mov [v_end],eax
    mov eax,[VID_SW]
    mov [VID_DIRTY+ebp*4],eax
    mov dword [VID_DIRTY+VID_MAX_H*4+ebp*4],0
.pixel:
    mov ebx,[v_x]
    cmp ebx,[v_end]
    jae .next_row
    imul esi,ebp,VID_ROW
    lea esi,[esi+ebx*4]
    mov eax,[VID_CANVAS+esi]
    push esi
    call v_color
    pop esi
    cmp eax,[VID_FRONT+esi]
    je .next_pixel
    mov [VID_FRONT+esi],eax
    mov [v_rgb],eax
    mov [v_index],edx
    mov ecx,[VID_PW]
    cmp ecx,[VID_SW]
    jne .scaled
    mov ecx,[VID_PH]
    cmp ecx,[VID_SH]
    jne .scaled
    mov edi,[v_y]
    imul edi,[VID_PITCH]
    mov ebx,[v_x]
    mov ecx,[VID_BPP]
    shr ecx,3
    imul ebx,ecx
    add edi,ebx
    add edi,[VID_FB]
    cmp ecx,1
    jne .rgb
    mov [edi],dl
    jmp .present
.rgb:
    mov [edi],ax
    shr eax,16
    mov [edi+2],al
    cmp ecx,4
    jne .present
    mov byte [edi+3],0
.present:
    imul edi,[v_y],VID_ROW
    mov eax,[v_x]
    lea edi,[VID_PRESENT+edi+eax*4]
    mov eax,[v_rgb]
    cmp dword [VID_BPP],8
    jne .store_present
    mov eax,[v_index]
.store_present:
    stosd
    jmp .next_pixel
.scaled:
    mov eax,[v_rgb]
    cmp dword [VID_BPP],8
    jne .scaled_color
    mov eax,[v_index]
.scaled_color:
    mov esi,[v_x]
    mov edi,[v_y]
    mov edx,1
    call v_cell
.next_pixel:
    inc dword [v_x]
    jmp .pixel
.next_row:
    inc dword [v_y]
    jmp .row
.finish:
    cmp byte [v_pointer_old],0
    je .done
    call v_pointer_current
.done:
    popad
    ret
v_glyph:
    pushad
    call ui_tr
    mov eax,[t_x]
    mov [v_char_x],eax
    mov eax,[r_c]
    call v_encode
    mov [v_char_color],eax
.character:
    lodsb
    test al,al
    jz .done
    mov [v_source],esi
    movzx eax,al
    imul edx,eax,160
    add edx,VID_FONT_ATLAS
    mov [v_glyph_atlas],edx
    shl eax,4
    add eax,[0x500]
    mov [v_font],eax
    mov eax,[v_char_x]
    mov ebx,eax
    add ebx,[VID_GLYPH_W]
    cmp eax,[clp_x0]
    cmovl eax,[clp_x0]
    cmp ebx,[clp_x1]
    cmovg ebx,[clp_x1]
    sub ebx,eax
    jle .advance
    mov [r_x],eax
    mov [r_w],ebx
    mov eax,[t_y]
    mov ebx,eax
    add ebx,[VID_GLYPH_H]
    cmp eax,[clp_y0]
    cmovl eax,[clp_y0]
    cmp ebx,[clp_y1]
    cmovg ebx,[clp_y1]
    sub ebx,eax
    jle .advance
    mov [r_y],eax
    mov [r_h],ebx
    call v_mark
    cmp dword [VID_FONT_RADIUS],0
    jne .generic
    cmp dword [VID_GLYPH_W],16
    jne .generic
    cmp dword [VID_GLYPH_H],32
    jne .generic
    cmp dword [r_fn],0
    jne .generic
    mov eax,[v_char_x]
    cmp eax,[r_x]
    jne .generic
    mov eax,[t_y]
    cmp eax,[r_y]
    jne .generic
    cmp dword [r_w],16
    jne .generic
    cmp dword [r_h],32
    jne .generic
    call v_glyph_fast
    jmp .advance
.generic:
    mov dword [v_gy],0
.row:
    mov eax,[v_gy]
    imul eax,[VID_UI_SCALE]
    xor edx,edx
    mov ecx,100
    div ecx
    mov esi,[v_glyph_atlas]
    mov eax,[esi+eax*4]
    mov [v_character],eax
    mov eax,[v_gy]
    add eax,[t_y]
    cmp eax,[clp_y0]
    jl .next_row
    cmp eax,[clp_y1]
    jge .next_row
    imul ebp,eax,VID_ROW
    add ebp,VID_CANVAS
    mov dword [v_gx],0
.bit:
    mov eax,[v_gx]
    imul eax,[VID_UI_SCALE]
    xor edx,edx
    mov ecx,100
    div ecx
    mov ecx,31
    sub ecx,eax
    mov eax,[v_character]
    bt eax,ecx
    jnc .next_bit
    mov eax,[v_gx]
    add eax,[v_char_x]
    cmp eax,[clp_x0]
    jl .next_bit
    cmp eax,[clp_x1]
    jge .next_bit
    mov edx,[v_char_color]
    cmp dword [r_fn],0x18
    je .xor
    mov [ebp+eax*4],edx
    jmp .next_bit
.xor:
    test dword [ebp+eax*4],VID_INDEX_FLAG
    jz .rgb_xor
    xor dword [ebp+eax*4],15
    jmp .next_bit
.rgb_xor:xor dword [ebp+eax*4],0xFFFFFF
.next_bit:
    inc dword [v_gx]
    mov eax,[v_gx]
    cmp eax,[VID_GLYPH_W]
    jb .bit
.next_row:
    inc dword [v_gy]
    mov eax,[v_gy]
    cmp eax,[VID_GLYPH_H]
    jb .row
.advance:
    mov eax,[VID_GLYPH_W]
    add [v_char_x],eax
    mov esi,[v_source]
    jmp .character
.done:popad
    ret
v_char_color equ VIDEO_STATE+0x680
v_palette_read:
    pushad
    mov dx,0x3C7
    xor al,al
    out dx,al
    mov dx,0x3C9
    mov edi,VID_PALETTE
    mov ecx,256
    xor ebp,ebp
.next:
    xor ebx,ebx
    in al,dx
    mov bl,al
    shl bl,2
    mov ah,al
    shr ah,4
    or bl,ah
    shl ebx,8
    in al,dx
    mov bl,al
    shl bl,2
    mov ah,al
    shr ah,4
    or bl,ah
    shl ebx,8
    in al,dx
    mov bl,al
    shl bl,2
    mov ah,al
    shr ah,4
    or bl,ah
    mov eax,ebx
    cmp eax,[edi]
    je .same
    mov ebp,1
.same:
    stosd
    loop .next
    test ebp,ebp
    jz .unchanged
    ; RGB equality does not imply equality of stored 8-bit palette indices.
    ; Re-present the retained scene when the hardware DAC changes.
    call v_reset
    mov byte [v_pending],0
.unchanged:
    popad
    ret
v_palette_extended:
    pushad
    mov ebp,16
    xor ebx,ebx
.cube:
    mov eax,ebx
    xor edx,edx
    mov ecx,36
    div ecx
    imul eax,51
    shl eax,16
    push eax
    mov eax,edx
    xor edx,edx
    mov ecx,6
    div ecx
    imul eax,51
    shl eax,8
    mov esi,eax
    imul edx,51
    or esi,edx
    pop eax
    or eax,esi
    mov [VID_PALETTE+ebp*4],eax
    inc ebp
    inc ebx
    cmp ebx,216
    jb .cube
.gray:
    mov eax,ebp
    sub eax,232
    imul eax,255
    xor edx,edx
    mov ecx,23
    div ecx
    imul eax,0x010101
    mov [VID_PALETTE+ebp*4],eax
    inc ebp
    cmp ebp,256
    jb .gray
    mov dx,0x3C8
    xor al,al
    out dx,al
    inc dx
    mov esi,VID_PALETTE
    mov ecx,256
.write:
    lodsd
    mov ebx,eax
    shr eax,18
    out dx,al
    mov eax,ebx
    shr eax,10
    and al,63
    out dx,al
    mov eax,ebx
    shr eax,2
    and al,63
    out dx,al
    loop .write
    popad
    ret
v_pointer:
v_pointer_current:
    pushad
    call v_pointer_restore
    mov esi,[v_context]
    mov eax,[esi+20]
    movzx ebx,byte [eax]
    mov [v_p_kind],ebx
    imul ebx,24
    add ebx,[esi+28]
    mov eax,[esi+24]
    mov ecx,[eax]
    mov [v_p_scale],ecx
    mov eax,[ebx+4]
    imul eax,ecx
    sar eax,1
    add eax,[m_x]
    xor edx,edx
    cmp eax,edx
    cmovl eax,edx
    mov [v_p_origin_x],eax
    mov eax,[ebx+8]
    imul eax,ecx
    sar eax,1
    add eax,[m_y]
    cmp eax,edx
    cmovl eax,edx
    mov [v_p_origin_y],eax
    mov eax,[ebx]
    mov [VID_PTR_DESC],eax
    mov eax,[ebx+12]
    mov [v_p_layers],eax
    mov dword [v_p_rows],17
    cmp dword [v_p_kind],11
    jne .height
    mov dword [v_p_rows],19
.height:
    mov eax,16
    imul eax,ecx
    mov [VID_SAVED_W],eax
    mov eax,[v_p_rows]
    imul eax,ecx
    mov [VID_SAVED_H],eax
    mov ebx,[v_p_origin_x]
    mov edx,[VID_XMAP+ebx*4]
    mov [VID_SAVED_X],edx
    add ebx,[VID_SAVED_W]
    cmp ebx,[VID_SW]
    cmova ebx,[VID_SW]
    mov eax,[VID_XMAP+ebx*4]
    sub eax,edx
    mov [VID_SAVED_W],eax
    mov ebx,[v_p_origin_y]
    mov edx,[VID_YMAP+ebx*4]
    mov [VID_SAVED_Y],edx
    add ebx,[VID_SAVED_H]
    cmp ebx,[VID_SH]
    cmova ebx,[VID_SH]
    mov eax,[VID_YMAP+ebx*4]
    sub eax,edx
    mov [VID_SAVED_H],eax
    mov dword [v_p_layer],0
.layer:
    mov dword [v_p_y],0
.row:
    mov eax,[v_p_layer]
    imul eax,[v_p_rows]
    add eax,[v_p_y]
    mov esi,[VID_PTR_DESC]
    mov eax,[esi+eax*4]
    mov [v_p_mask],eax
    mov dword [v_p_x],0
.bit:
    mov ecx,[v_p_x]
    shl ecx,1
    mov eax,31
    sub eax,ecx
    mov ecx,eax
    mov eax,[v_p_mask]
    shr eax,cl
    test al,1
    jz .next
    mov eax,[v_p_layer]
    mov esi,[v_context]
    mov esi,[esi+44]
    movzx eax,byte [esi+eax]
    or eax,VID_INDEX_FLAG
    call v_color
    cmp dword [VID_BPP],8
    jne .color_ready
    mov eax,edx
.color_ready:
    mov [v_p_color],eax
    mov dword [v_p_dy],0
.block_y:
    mov eax,[v_p_y]
    imul eax,[v_p_scale]
    add eax,[v_p_origin_y]
    add eax,[v_p_dy]
    cmp eax,[VID_SH]
    jae .advance_y
    mov [v_p_py],eax
    mov dword [v_p_dx],0
.block_x:
    mov eax,[v_p_x]
    imul eax,[v_p_scale]
    add eax,[v_p_origin_x]
    add eax,[v_p_dx]
    cmp eax,[VID_SW]
    jae .advance_x
    mov esi,eax
    mov edi,[v_p_py]
    mov eax,[v_p_color]
    xor edx,edx
    call v_cell
.advance_x:
    inc dword [v_p_dx]
    mov eax,[v_p_dx]
    cmp eax,[v_p_scale]
    jb .block_x
.advance_y:
    inc dword [v_p_dy]
    mov eax,[v_p_dy]
    cmp eax,[v_p_scale]
    jb .block_y
.next:
    inc dword [v_p_x]
    cmp dword [v_p_x],16
    jb .bit
    inc dword [v_p_y]
    mov eax,[v_p_y]
    cmp eax,[v_p_rows]
    jb .row
    inc dword [v_p_layer]
    mov eax,[v_p_layer]
    cmp eax,[v_p_layers]
    jb .layer
    mov byte [VID_PTR_ON],1
    popad
    ret
v_pointer_restore:
    cmp byte [VID_PTR_ON],0
    je .done
    pushad
    mov edi,[VID_SAVED_Y]
.row:
    mov esi,[VID_SAVED_X]
.pixel:
    cmp edi,[VID_PH]
    jae .end
    cmp esi,[VID_PW]
    jae .next_row
    imul eax,edi,VID_ROW
    lea eax,[VID_PRESENT+eax+esi*4]
    mov eax,[eax]
    call v_device_pixel
    inc esi
    mov eax,esi
    sub eax,[VID_SAVED_X]
    cmp eax,[VID_SAVED_W]
    jb .pixel
.next_row:
    inc edi
    mov eax,edi
    sub eax,[VID_SAVED_Y]
    cmp eax,[VID_SAVED_H]
    jb .row
.end:
    mov byte [VID_PTR_ON],0
    popad
.done:ret
; ESI/EDI physical position, EAX packed RGB or palette index.
v_device_pixel:
    pushad
    imul edi,[VID_PITCH]
    mov ecx,[VID_BPP]
    shr ecx,3
    imul esi,ecx
    add edi,esi
    add edi,[VID_FB]
    cmp ecx,1
    jne .rgb
    mov [edi],al
    jmp .done
.rgb:
    mov [edi],ax
    shr eax,16
    mov [edi+2],al
    cmp ecx,4
    jne .done
    mov byte [edi+3],0
.done:popad
    ret
v_p_colors db 0,5,8,1
v_p_kind equ VIDEO_STATE+0x64C
v_p_scale equ VIDEO_STATE+0x650
v_p_layers equ VIDEO_STATE+0x654
v_p_layer equ VIDEO_STATE+0x658
v_p_rows equ VIDEO_STATE+0x65C
v_p_mask equ VIDEO_STATE+0x660
v_p_x equ VIDEO_STATE+0x664
v_p_y equ VIDEO_STATE+0x668
v_p_dx equ VIDEO_STATE+0x66C
v_p_dy equ VIDEO_STATE+0x670
v_p_py equ VIDEO_STATE+0x674
v_p_color equ VIDEO_STATE+0x678
v_four db 0,1,7,15
align 4
v_legacy_palette:
    dd 0x000000,0x2828FF,0x080894,0x00AAAA
    dd 0xAA0000,0xAA00AA,0xAA5500,0xAAAAAA
    dd 0x555555,0x5555FF,0x55FF55,0x55FFFF
    dd 0xFF5555,0xFF55FF,0xFFFF55,0xFFFFFF

v_layout:
    pushad
    mov eax,[VID_PW]
    imul eax,100
    xor edx,edx
    mov ecx,800
    div ecx
    mov ebx,eax
    mov eax,[VID_PH]
    imul eax,100
    xor edx,edx
    mov ecx,600
    div ecx
    cmp ebx,eax
    cmova ebx,eax
    mov ecx,100
    cmp ebx,ecx
    cmovb ebx,ecx
    mov [VID_UI_MAX],ebx
    mov eax,[VID_UI_SCALE]
    cmp eax,ecx
    cmovb eax,ecx
    cmp eax,ebx
    cmova eax,ebx
    mov [VID_UI_SCALE],eax
    mov ebx,[VID_TEXT_SCALE]
    cmp ebx,ecx
    cmovb ebx,ecx
    cmp ebx,eax
    cmova ebx,eax
    mov [VID_TEXT_SCALE],ebx
    mov ecx,[VID_UI_SCALE]
    mov eax,[VID_PW]
    imul eax,100
    xor edx,edx
    div ecx
    mov ebx,800
    cmp eax,ebx
    cmovb eax,ebx
    mov [VID_SW],eax
    mov [VID_DRAW_W],eax
    mov [native_client_w],eax
    mov eax,[VID_PH]
    imul eax,100
    xor edx,edx
    div ecx
    mov ebx,600
    cmp eax,ebx
    cmovb eax,ebx
    mov [VID_SH],eax
    mov [VID_DRAW_H],eax
    sub eax,80
    mov [native_doc_h],eax
    sub eax,6
    shr eax,5
    mov [native_doc_rows],eax
    mov eax,[native_doc_h]
    sub eax,50
    shr eax,5
    mov [native_file_rows],eax
    ; Pixel dilation preserves the original font; no interpolated outlines.
    mov eax,[VID_TEXT_SCALE]
    sub eax,100
    add eax,13
    xor edx,edx
    mov ebx,14
    div ebx
    mov ebx,eax
    mov eax,[VID_UI_SCALE]
    sub eax,100
    shl eax,4
    xor edx,edx
    mov ecx,200
    div ecx
    cmp ebx,eax
    cmova ebx,eax
    mov [VID_FONT_RADIUS],ebx
    lea eax,[ebx*2+16]
    imul eax,100
    xor edx,edx
    div dword [VID_UI_SCALE]
    mov [VID_GLYPH_W],eax
    lea eax,[ebx*2+32]
    imul eax,100
    xor edx,edx
    div dword [VID_UI_SCALE]
    mov [VID_GLYPH_H],eax
    call v_font_build
    mov eax,[VID_SW]
    sub eax,160
    mov [VID_EN_X],eax
    add eax,28
    mov [VID_CLOCK_X],eax
    mov eax,[VID_SH]
    sub eax,92
    mov [VID_EN_Y],eax
    xor ebx,ebx
.x:
    mov eax,ebx
    imul eax,[VID_PW]
    xor edx,edx
    div dword [VID_SW]
    mov [VID_XMAP+ebx*4],eax
    inc ebx
    cmp ebx,[VID_SW]
    jbe .x
    xor ebx,ebx
.y:
    mov eax,ebx
    imul eax,[VID_PH]
    xor edx,edx
    div dword [VID_SH]
    mov [VID_YMAP+ebx*4],eax
    inc ebx
    cmp ebx,[VID_SH]
    jbe .y
    popad
    ret

; Cheap context restore: the mapping tables do not change during a hover.
v_root:
    pushad
    mov dword [native_doc_dx],0
    mov eax,[VID_SW]
    mov [VID_DRAW_W],eax
    mov [native_client_w],eax
    mov eax,[VID_SH]
    mov [VID_DRAW_H],eax
    sub eax,80
    mov [native_doc_h],eax
    sub eax,6
    shr eax,5
    mov [native_doc_rows],eax
    mov eax,[native_doc_h]
    sub eax,50
    shr eax,5
    mov [native_file_rows],eax
    popad
    ret

; EAX output value, ESI/EDI logical position, EDX backing-store flag.
v_cell:
    pushad
    mov [v_cell_color],eax
    mov [v_cell_shadow],edx
    mov eax,[VID_XMAP+esi*4]
    mov [v_cell_x0],eax
    mov eax,[VID_XMAP+esi*4+4]
    mov [v_cell_x1],eax
    mov eax,[VID_YMAP+edi*4]
    mov [v_cell_y],eax
    mov eax,[VID_YMAP+edi*4+4]
    mov [v_cell_y1],eax
.row:
    mov edi,[v_cell_y]
    cmp edi,[v_cell_y1]
    jae .done
    mov esi,[v_cell_x0]
.pixel:
    cmp esi,[v_cell_x1]
    jae .next_row
    mov eax,[v_cell_color]
    call v_device_pixel
    cmp dword [v_cell_shadow],0
    je .next_pixel
    imul ebx,edi,VID_ROW
    lea ebx,[VID_PRESENT+ebx+esi*4]
    mov [ebx],eax
.next_pixel:
    inc esi
    jmp .pixel
.next_row:
    inc dword [v_cell_y]
    jmp .row
.done:
    popad
    ret
v_p_origin_x equ VIDEO_STATE+0x684
v_p_origin_y equ VIDEO_STATE+0x688
v_cell_color equ VIDEO_STATE+0x68C
v_cell_shadow equ VIDEO_STATE+0x690
v_cell_x0 equ VIDEO_STATE+0x694
v_cell_x1 equ VIDEO_STATE+0x698
v_cell_y equ VIDEO_STATE+0x69C
v_cell_y1 equ VIDEO_STATE+0x6A0

; Default glyphs use four dword stores per set bitmap bit, with no division.
v_glyph_fast:
    pushad
    mov esi,[v_font]
    imul edi,[t_y],VID_ROW
    mov eax,[v_char_x]
    lea edi,[VID_CANVAS+edi+eax*4]
    mov edx,[v_char_color]
    mov ebp,16
.row:
    lodsb
    mov ecx,8
.bit:
    test al,0x80
    jz .next
    mov [edi],edx
    mov [edi+4],edx
    mov [edi+VID_ROW],edx
    mov [edi+VID_ROW+4],edx
.next:
    add edi,8
    shl al,1
    loop .bit
    add edi,VID_ROW*2-64
    dec ebp
    jnz .row
    popad
    ret

; Cache binary masks once at boot. Dilation adds exactly one pixel per step
; to outside edges and removes one pixel from internal counters.
v_font_build:
    pushad
    mov dword [v_fc],0
.char:
    mov dword [v_fy],0
.row:
    xor ebp,ebp
    mov eax,[VID_FONT_RADIUS]
    neg eax
    mov [v_fdy],eax
.vertical:
    mov eax,[v_fy]
    sub eax,[VID_FONT_RADIUS]
    add eax,[v_fdy]
    cmp eax,32
    jae .vertical_next
    shr eax,1
    mov esi,[v_fc]
    shl esi,4
    add esi,[0x500]
    movzx edx,byte [esi+eax]
    xor ebx,ebx
    mov ecx,8
.expand:
    shl ebx,2
    shl dl,1
    jnc .blank
    or ebx,3
.blank:
    loop .expand
    mov ecx,16
    sub ecx,[VID_FONT_RADIUS]
    shl ebx,cl
    mov ecx,[VID_FONT_RADIUS]
.horizontal:
    test ecx,ecx
    jz .merged
    mov eax,ebx
    shl eax,1
    mov edx,ebx
    shr edx,1
    or ebx,eax
    or ebx,edx
    dec ecx
    jmp .horizontal
.merged:
    or ebp,ebx
.vertical_next:
    inc dword [v_fdy]
    mov eax,[v_fdy]
    cmp eax,[VID_FONT_RADIUS]
    jle .vertical
    mov eax,[v_fc]
    imul eax,160
    mov edx,[v_fy]
    lea edi,[VID_FONT_ATLAS+eax+edx*4]
    mov [edi],ebp
    inc dword [v_fy]
    cmp dword [v_fy],40
    jb .row
    inc dword [v_fc]
    cmp dword [v_fc],256
    jb .char
    popad
    ret
v_fc equ VIDEO_STATE+0x6A4
v_fy equ VIDEO_STATE+0x6A8
v_fdy equ VIDEO_STATE+0x6AC
v_glyph_atlas equ VIDEO_STATE+0x6B0
