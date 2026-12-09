; Keep large-document memory above the old 16 MiB memory map.
; Buffer ends at 29 MiB; the BIOS reports memory above the first MiB.
TXL_MAX     equ 0x400000
TXL_DATA    equ 0x1000000
TXL_STAGE   equ 0x1400000
TXL_LINES   equ 0x1800000
TXL_LONG_CLIP equ 0x1900000
TXL_MEMORY_KB equ 28 * 1024
TXL_COLS    equ 48
TXL_CLIP    equ 0x10000               ; shared clipboard ends at the terminal buffer

txl_size    dd 0
txl_rows    dd 1
txl_pos     dd 0
txl_anchor  dd -1
txl_row     dd 0
txl_start   dd 0
txl_long_len dd 0
txl_dirty   db 0
txl_byte    db 0
txl_newline db 13, 10

; Open into staging first so a failed read preserves the current document.
txl_load:
    pushad
    call fs3sr_open
    jc .bad
    xor ebp, ebp
    mov ebx, TXL_STAGE
.read:
    call fs3sr_next
    jc .end
    add ebp, eax
    add ebx, 512
    jmp .read
.end:
    test eax, eax
    jnz .bad
    mov [txl_size], ebp
    mov ecx, ebp
    mov esi, TXL_STAGE
    mov edi, TXL_DATA
    cld
    rep movsb
    mov dword [txl_top], 0
    mov dword [txl_pos], 0
    mov dword [txl_anchor], -1
    mov byte [txl_dirty], 0
    mov byte [txl_mode], 1
    call txl_index
    popad
    clc
    ret
.bad:
    popad
    stc
    ret

; EAX is visual line start; EDX is content end; EAX returns next start.
; CRLF is one line ending. Wrapping affects display only.
txl_line:
    mov edx,eax
    add edx,[txl_columns]
.scan:
    cmp eax, [txl_size]
    jae .end
    cmp byte [TXL_DATA + eax], 10
    je .lf
    cmp byte [TXL_DATA + eax], 13
    je .cr
    cmp eax, edx
    jae .end
    inc eax
    jmp .scan
.cr:
    mov edx, eax
    inc eax
    cmp eax, [txl_size]
    jae .return
    cmp byte [TXL_DATA + eax], 10
    jne .return
    inc eax
    ret
.lf:
    mov edx, eax
    inc eax
    ret
.end:
    mov edx, eax
.return:
    ret

; Index one offset every 64 visual lines, even for a file full of LF bytes.
txl_index:
    pushad
    xor eax, eax
    xor ecx, ecx
    mov edi, TXL_LINES
.row:
    test cl, 63
    jnz .scan
    stosd
.scan:
    inc ecx
    call txl_line
    cmp eax, [txl_size]
    jb .row
    cmp eax, edx
    jne .row                        ; a final newline leaves an empty row
    mov [txl_rows], ecx
    sub ecx,[txl_visible]
    jnc .clamp
    xor ecx, ecx
.clamp:
    cmp [txl_top], ecx
    jbe .ready
    mov [txl_top], ecx
.ready:
    popad
    ret

; EAX=row -> EAX=byte offset. Preserve the caller's other registers.
txl_at_row:
    push ecx
    push edx
    mov ecx, eax
    shr eax, 6
    mov eax, [TXL_LINES + eax*4]
    and ecx, 63
    jz .done
.next:
    call txl_line
    loop .next
.done:
    pop edx
    pop ecx
    ret

; Locate the caret using binary search on the sparse index.
txl_locate:
    pushad
    xor ebx, ebx
    mov ecx, [txl_rows]
    dec ecx
    shr ecx, 6
    inc ecx
    mov esi, [txl_pos]
.search:
    lea eax, [ebx + ecx]
    shr eax, 1
    cmp eax, ebx
    je .found
    cmp [TXL_LINES + eax*4], esi
    ja .higher
    mov ebx, eax
    jmp .search
.higher:
    mov ecx, eax
    jmp .search
.found:
    mov eax, [TXL_LINES + ebx*4]
    shl ebx, 6
.row:
    mov [txl_start], eax
    mov [txl_row], ebx
    inc ebx
    cmp ebx, [txl_rows]
    jae .done
    call txl_line
    cmp eax, esi
    jbe .row
.done:
    popad
    ret

; EAX/EDX hold the selected range [start,end), or one caret offset.
txl_selection:
    mov eax, [txl_pos]
    mov edx, [txl_anchor]
    cmp edx, -1
    jne .order
    mov edx, eax
.order:
    cmp eax, edx
    jbe .done
    xchg eax, edx
.done:
    ret

txl_render:
    pushad
    call txl_layout
    call txl_locate
    call txl_selection
    push edx
    push eax
    mov eax, [txl_top]
    call txl_at_row
    mov ebp, eax
    mov ebx, [txl_top]
    mov dword [t_y], 86
.row:
    cmp ebx, [txl_rows]
    jae .bar
    mov eax,[txl_bottom]
    cmp [t_y],eax
    jae .bar
    mov eax, ebp
    call txl_line
    push eax
    push edx
    mov dword [t_x], 0
.char:
    cmp ebp, [esp]
    jae .next
    mov dword [r_c], C_BLACK
    cmp ebp, [esp+8]
    jb .glyph
    cmp ebp, [esp+12]
    jae .glyph
    mov eax, [t_x]
    mov [r_x], eax
    mov eax, [t_y]
    mov [r_y], eax
    push dword [VID_GLYPH_W]
    pop dword [r_w]
    push dword [VID_GLYPH_H]
    pop dword [r_h]
    call fill_rect
    mov dword [r_c], C_WHITE
.glyph:
    mov al, [TXL_DATA + ebp]
    cmp al, 32
    jb .space
    CHKHI al, .space
    jmp .show
.space:
    mov al, ' '
.show:
    mov [t2_tmp], al
    mov esi, t2_tmp
    call draw_big
    inc ebp
    mov eax,[VID_GLYPH_W]
    add [t_x],eax
    jmp .char
.next:
    add esp, 4
    pop ebp
    inc ebx
    mov eax,[VID_GLYPH_H]
    add [t_y],eax
    jmp .row
.bar:
    add esp, 8
    mov eax,[txl_rows]
    cmp eax,[txl_visible]
    jbe .caret
    mov eax,[txl_edge_x]
    mov ebx, 86
    mov ecx,[txl_height]
    xor edx, edx
    mov esi,[txl_visible]
    mov edi, [txl_rows]
    mov ebp, [txl_top]
    mov dword [sb_w], 20
    call sbar
    mov dword [sb_w], 16
.caret:
    cmp byte [t_menu], 0
    jne .done
    call txl_selection
    cmp eax, edx
    jne .done
    sub eax, [txl_start]
    imul eax,[VID_GLYPH_W]
    mov [r_x], eax
    mov eax, [txl_row]
    sub eax, [txl_top]
    cmp eax,[txl_visible]
    jae .done
    imul eax,[VID_GLYPH_H]
    add eax, 86
    mov [r_y], eax
    mov dword [r_w], 2
    push dword [VID_GLYPH_H]
    pop dword [r_h]
    mov dword [r_c], C_BLACK
    call fill_rect
.done:
    popad
    ret

; Convert the pointed row and column to a byte position.
txl_mouse:
    mov eax, [m_y]
    sub eax, 86
    jns .row
    xor eax, eax
.row:
    xor edx,edx
    div dword [VID_GLYPH_H]
    mov edx,[txl_visible]
    dec edx
    cmp eax,edx
    cmova eax,edx
.visible:
    add eax, [txl_top]
    cmp eax, [txl_rows]
    jb .inside
    mov eax, [txl_rows]
    dec eax
.inside:
    call txl_at_row
    mov ebx, eax
    call txl_line
    push edx
    mov eax,[m_x]
    xor edx,edx
    test eax,eax
    cmovs eax,edx
    div dword [VID_GLYPH_W]
    pop edx
    add eax,ebx
    cmp eax, edx
    jbe .done
    mov eax, edx
.done:
    ret

; Invert only the selection delta in VGA. Glyphs and the document do not
; change while dragging, so drawing them again would only delay the pointer.
; EAX/EDX are the old and new ends; line endings have no visible cells.
txl_invert:
    pushad
    cmp eax, edx
    jbe .ordered
    xchg eax, edx
.ordered:
    cmp eax, edx
    je .done
    mov esi, eax
    mov edi, edx
    push dword [r_fn]
    mov dword [r_fn], 0x18
    mov eax, [txl_top]
    call txl_at_row
    mov ebp, eax
    mov ebx, 86
.row:
    cmp ebx,[txl_bottom]
    jae .finish
    cmp ebp, edi
    jae .finish
    mov eax, ebp
    call txl_line
    mov ecx, eax
    mov eax, esi
    cmp eax, ebp
    cmovb eax, ebp
    cmp edx, edi
    cmova edx, edi
    cmp eax, edx
    jae .next
    sub eax, ebp
    imul eax,[VID_GLYPH_W]
    cmp eax,[txl_edge_x]
    jae .next
    mov [r_x], eax
    sub edx, ebp
    imul edx,[VID_GLYPH_W]
    cmp edx,[txl_edge_x]
    jbe .right
    mov edx,[txl_edge_x]
.right:
    sub edx, eax
    mov [r_w], edx
    mov [r_y], ebx
    push dword [VID_GLYPH_H]
    pop dword [r_h]
    mov dword [r_c], C_WHITE
    call fill_rect
.next:
    cmp ecx, ebp
    jbe .finish
    mov ebp, ecx
    add ebx,[VID_GLYPH_H]
    jmp .row
.finish:
    pop dword [r_fn]
.done:
    popad
    ret

; Restore the character under the old caret, then draw the new caret
; only when the selection is empty. Caret pixels are not an XOR overlay.
txl_erase_caret:
    pushad
    xor ebp, ebp
    jmp txl_caret

txl_draw_caret:
    pushad
    mov ebp, 1

txl_caret:
    call txl_selection
    cmp eax, edx
    jne .done
    call txl_locate
    mov eax, [txl_row]
    sub eax, [txl_top]
    cmp eax,[txl_visible]
    jae .done
    imul eax,[VID_GLYPH_H]
    add eax, 86
    mov [r_y], eax
    mov [t_y], eax
    mov eax, [txl_pos]
    sub eax, [txl_start]
    imul eax,[VID_GLYPH_W]
    cmp eax,[txl_edge_x]
    jae .done
    mov [r_x], eax
    mov [t_x], eax
    push dword [VID_GLYPH_H]
    pop dword [r_h]
    test ebp, ebp
    jz .restore
    mov dword [r_w], 2
    mov dword [r_c], C_BLACK
    call fill_rect
    jmp .done
.restore:
    mov ecx,[txl_edge_x]
    sub ecx, eax
    cmp ecx,[VID_GLYPH_W]
    jbe .width
    mov ecx,[VID_GLYPH_W]
.width:
    mov [r_w], ecx
    mov dword [r_c], C_WHITE
    call fill_rect
    mov eax, [txl_pos]
    cmp eax, [txl_size]
    jae .done
    mov al, [TXL_DATA+eax]
    cmp al, 32
    jb .done
    CHKHI al, .done
    mov [t2_tmp], al
    mov esi, t2_tmp
    mov dword [r_c], C_BLACK
    call draw_big
.done:
    popad
    ret

txl_click:
    call txl_erase_caret
    call txl_selection
    call txl_invert
    call txl_mouse
    mov [txl_pos], eax
    mov [txl_anchor], eax
    mov byte [sel_drag], 1
    call txl_draw_caret
    jmp mn_over

txl_drag:
    call txl_mouse
    cmp eax, [txl_pos]
    je .done
    push eax
    call txl_erase_caret
    pop eax
    mov edx, [txl_pos]
    mov [txl_pos], eax
    call txl_invert
    call txl_draw_caret
    call mn_over
.done:
    ret

txl_reveal:
    call txl_locate
    mov eax, [txl_row]
    cmp eax, [txl_top]
    jb .top
    sub eax,[txl_visible]
    inc eax
    jc .done
    cmp eax, [txl_top]
    jbe .done
.top:
    mov [txl_top], eax
.done:
    jmp text_draw

; Move one logical character. Preserve CRLF as a pair.
txl_left:
    test eax, eax
    jz .done
    dec eax
    jz .done
    cmp word [TXL_DATA + eax - 1], 0x0A0D
    jne .done
    dec eax
.done:
    ret

txl_right:
    cmp eax, [txl_size]
    jae .done
    inc eax
    cmp eax, [txl_size]
    jae .done
    cmp word [TXL_DATA + eax - 1], 0x0A0D
    jne .done
    inc eax
.done:
    ret

; Replace [EAX, EDX) with ECX bytes from ESI, after checking capacity.
txl_replace:
    mov ebx, [txl_size]
    sub ebx, edx
    lea edi, [eax + ecx]
    lea ebp, [edi + ebx]
    cmp ebp,TXL_MAX
    ja .bad
    cmp byte [tx_note_mode],0
    je .not_note
    cmp ebp,TX_N
    ja .bad
.not_note:
    test ebx, ebx
    jz .insert
    push esi
    push ecx
    push edi
    mov ecx, ebx
    lea esi, [TXL_DATA + edx]
    add edi, TXL_DATA
    cmp edi, esi
    jbe .move
    lea edi, [edi + ecx - 1]
    lea esi, [esi + ecx - 1]
    std
.move:
    rep movsb
    cld
    pop edi
    pop ecx
    pop esi
.insert:
    mov [txl_pos], edi
    add eax, TXL_DATA
    mov edi, eax
    rep movsb
    mov [txl_size], ebp
    mov dword [txl_anchor], -1
    mov byte [txl_dirty], 1
    call txl_index
    ; An edit can remove rows above the viewport as well as below it.
    jmp txl_reveal
.bad:
    mov al, 0x36
    jmp core_err_raise

txl_key:
    cmp al, 1
    je .all
    cmp al, 3
    je .copy
    cmp al, 0x18
    je .copy
    cmp al, 0x16
    je .paste
    cmp al, 8
    je .backspace
    cmp al, 0x97
    je .delete
    cmp al, 13
    je .newline
    cmp al, 0x93
    jb .other
    cmp al, 0x99
    jbe .nav
.other:
    cmp al, 0x90
    je .nav
    cmp al, 0x91
    je .nav
    cmp al, 32
    jb .done
    CHKHI al, .done
    mov [txl_byte], al
    mov esi, txl_byte
    mov ecx, 1
    jmp .insert
.newline:
    mov esi, txl_newline
    mov ecx, 2
    jmp .insert
.paste:
    mov ecx, [clip_len]
    test ecx, ecx
    jz .done
    mov esi, clip_buf
    cmp ecx, TXL_CLIP
    jne .insert
    cmp dword [txl_long_len], TXL_CLIP
    jbe .insert
    mov ecx, [txl_long_len]
    mov esi, TXL_LONG_CLIP
.insert:
    call txl_selection
    jmp txl_replace
.copy:
    mov bl, al
    call txl_selection
    mov ecx, edx
    sub ecx, eax
    jz .done
    mov dword [txl_long_len], 0
    lea esi, [TXL_DATA + eax]
    cmp ecx, TXL_CLIP
    jbe .shared
    mov [txl_long_len], ecx
    mov edi, TXL_LONG_CLIP
    rep movsb
    lea esi, [TXL_DATA + eax]
    mov ecx, TXL_CLIP
.shared:
    ; Legacy apps read at most the first 64 KiB. Only this editor can
    ; publish a clipboard of that size, so a later legacy copy clears it.
    mov [clip_len], ecx
    mov edi, clip_buf
    rep movsb
    cmp bl, 0x18
    jne .done
    jmp txl_replace
.all:
    mov dword [txl_anchor], 0
    mov eax, [txl_size]
    mov [txl_pos], eax
    jmp text_draw
.backspace:
    call txl_selection
    cmp eax, edx
    jne .erase
    call txl_left
    jmp .erase
.delete:
    call txl_selection
    cmp eax, edx
    jne .erase
    call txl_right
    xchg eax, edx
.erase:
    cmp eax, edx
    je .done
    xor ecx, ecx
    jmp txl_replace
.nav:
    mov bl, al
    mov dword [txl_anchor], -1
    mov eax, [txl_pos]
    cmp bl, 0x93
    jne .right
    call txl_left
    jmp .move
.right:
    cmp bl, 0x94
    jne .rows
    call txl_right
    jmp .move
.rows:
    call txl_locate
    cmp bl, 0x95
    je .home
    cmp bl, 0x96
    je .end
    mov eax, [txl_row]
    cmp bl, 0x90
    je .up
    cmp bl, 0x91
    je .down
    cmp bl, 0x98
    jne .page_down
    sub eax, 15
    jnc .row
    xor eax, eax
    jmp .row
.page_down:
    add eax, 14
.down:
    inc eax
    cmp eax, [txl_rows]
    jb .row
    mov eax, [txl_rows]
.up:
    test eax, eax
    jz .row
    dec eax
.row:
    call txl_at_row
    mov ebx, eax
    call txl_line
    mov eax, [txl_pos]
    sub eax, [txl_start]
    add eax, ebx
    cmp eax, edx
    jbe .move
    mov eax, edx
    jmp .move
.home:
    mov eax, [txl_start]
    jmp .move
.end:
    mov eax, [txl_start]
    call txl_line
    mov eax, edx
.move:
    mov [txl_pos], eax
    jmp txl_reveal
.done:
    ret

; Native viewport dimensions, shared by fullscreen and ordinary windows.
txl_layout:
    pushad
    mov eax,[native_client_w]
    sub eax,20
    mov [txl_edge_x],eax
    xor edx,edx
    div dword [VID_GLYPH_W]
    mov ebx,eax
    mov eax,[native_doc_h]
    sub eax,8
    xor edx,edx
    div dword [VID_GLYPH_H]
    mov [txl_visible],eax
    imul eax,[VID_GLYPH_H]
    mov [txl_height],eax
    add eax,86
    mov [txl_bottom],eax
    cmp ebx,[txl_columns]
    je .done
    mov [txl_columns],ebx
    call txl_index
.done:
    popad
    ret
txl_columns dd 48
txl_visible dd 16
txl_edge_x dd 780
txl_bottom dd 598
txl_height dd 512
