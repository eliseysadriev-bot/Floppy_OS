; Shared list population with sorting before 32-record pagination.
fx_list:
    cmp byte [fx_mode], 0
    jne fx_collect
    call fx_collect
    pushad
    mov byte [fl_sel], 255
    mov byte [fl_cnt], 0
    mov byte [fl_st], 0
    mov byte [fl_fs3view], 1
    movzx ebp, byte [fl_fs3page]
    shl ebp, 5
    cmp ebp, [fx_count]
    jb .page
    mov byte [fl_fs3page], 0
    xor ebp, ebp
.page:
    xor ebx, ebx
.loop:
    cmp ebp, [fx_count]
    jae .done
    cmp ebx, 32
    jae .done
    mov eax, ebp
    shl eax, 5
    lea esi, [FX_ROWS+eax]
    mov eax, ebx
    shl eax, 4
    lea edi, [fl_names+eax]
    mov ecx, 4
    rep movsd
    cmp byte [esi+13], 2             ; original record +29
    sete byte [edi-1]
    mov ax, [esi+10]                 ; original record +26
    mov [fl_ids+ebx], al
    mov [fl_ids_hi+ebx], ah
    inc ebx
    inc ebp
    jmp .loop
.done:
    mov [fl_cnt], bl
    movzx eax, bl
    sub eax, [native_file_rows]
    jns .max
    xor eax, eax
.max:cmp [fl_scr], al
    jbe .ret
    mov [fl_scr], al
.ret:
    call fx_navigation
    popad
    ret

; Drawing helpers preserve registers. ESI string, EAX x, EBX y, EDX color.
fx_text:
    pushad
    mov [t_x], eax
    mov [t_y], ebx
    mov [r_c], edx
    call draw_big
    popad
    ret
%macro FXTEXT 3-4 0
    mov eax, %1
    mov ebx, %2
    mov esi, %3
    mov edx, %4
    call fx_text
%endmacro
; EAX x, EBX y, ECX w, EDX h, ESI label, AL hit ID passed separately in fx_bid.
fx_button:
    pushad
    push eax
    push edx
    mov al, [fx_bid]
    mov dl, 5
    call ui_button_state
    pop edx
    pop eax
    call wbtn
    popad
    ret
fx_toolbar_x:
    mov eax, 180
    cmp byte [ui_ru], 0
    je .ret
    mov eax, 212
.ret:ret
fx_normal_draw:
    pushad
    cmp byte [fl_view], 0
    je .header_done
    movzx eax, byte [fl_disk]
    imul eax, DT_ESZ
    cmp byte [dtab+eax+10], 6
    jne .header_done
    FXTEXT 480,92,fx_fat12_s
.header_done:
    cmp byte [fl_view], 0
    je .disk_cards
    call fx_toolbar_x
    mov ebx, 42
    mov ecx, 128
    mov edx, 34
    mov esi, fx_search_s
    mov byte [fx_bid], 180
    call fx_button
.disk_cards:
    cmp byte [fl_view], 0
    jne .menu
    call fx_trash_layout
    cmp byte [fx_trash_card], 0
    jne .card
    call fx_toolbar_x
    mov ebx, 42
    mov ecx, 144
    mov edx, 34
    mov esi, fx_trash_s
    mov byte [fx_bid], 189
    call fx_button
    jmp .menu
.card:
    ; Trash takes the next empty card, preserving the existing disk grid.
    mov eax, [fx_trash_x]
    mov ebx, [fx_trash_y]
    mov [r_x], eax
    mov [r_y], ebx
    mov eax, [pc_card_w]
    mov [r_w], eax
    mov dword [r_h], 112
    mov dword [r_c], 0
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    sub dword [r_w], 4
    sub dword [r_h], 4
    mov dword [r_c], 15
    call fill_rect
    mov eax, [fx_trash_x]
    add eax, 16
    mov ebx, [fx_trash_y]
    add ebx, 12
    mov esi, fx_trash_s
    xor edx, edx
    call fx_text
.menu:call fx_menu_draw
    popad
    ret

fx_draw:
    pushad
    mov dword [fx_menu_pressed], 0
    mov dword [cw_x], 0
    mov dword [cw_y], 0
    RECT 0,0,800,600,15
    RECT 0,38,800,2,0
    RECT 0,78,800,2,0
    FXTEXT 344,2,s_files
    mov byte [fx_bid], 27
    mov eax, 4
    mov ebx, 42
    mov ecx, 80
    mov edx, 34
    mov esi, s_file
    call fx_button
    mov byte [fx_bid], 29
    mov eax, [native_client_w]
    sub eax, 100
    mov ecx, 96
    mov esi, s_back
    call fx_button
    call fx_toolbar_x
    cmp byte [fx_mode], 2
    jne .search
    mov byte [fx_bid], 184
    mov ecx, 192
    mov esi, fx_empty_s
    cmp byte [ui_ru], 0
    je .empty_width
    mov ecx, 144
    mov esi, fx_empty_short
.empty_width:
    call fx_button
    add eax, ecx
    mov [fx_empty_right], eax
    FXTEXT 24,92,fx_trash_s
    mov dword [fx_visible], 12
    mov dword [fx_list_y], 130
    mov dword [fx_list_h], 384
    mov dword [fx_step], 32
    jmp .rows
.search:
    FXTEXT 24,96,fx_search_s
    call strlen
    shl ecx, 4
    add eax, ecx
    mov esi, fx_slash_s
    call fx_text
    add eax, 48
    mov esi, s_disk_label
    call fx_text
    call strlen
    shl ecx, 4
    add eax, ecx
    movzx ecx, byte [fl_disk]
    imul ecx, DT_ESZ
    mov cl, [dtab+ecx]
    mov [fx_drive_char], cl
    mov esi, fx_drive_char
    call fx_text
    call fx_query_draw
    mov eax, 600
    mov ebx, 144
    mov ecx, 176
    mov edx, 40
    mov esi, fx_find_s
    mov byte [fx_bid], 182
    call fx_button
    FXTEXT 24,216,fx_name_s
    FXTEXT 448,216,fx_size_s
    FXTEXT 624,216,fx_modified_s
    RECT 16,256,768,2,0
    mov dword [fx_visible], 5
    mov dword [fx_list_y], 268
    mov dword [fx_list_h], 220
    mov dword [fx_step], 44
.rows:
    call fx_clamp
    xor ebp, ebp
.loop:
    cmp ebp, [fx_visible]
    jae .footer
    mov eax, [fx_scroll]
    add eax, ebp
    cmp eax, [fx_count]
    jae .footer
    mov edi, eax
    shl edi, 5
    add edi, FX_ROWS
    mov edx, ebp
    imul edx, [fx_step]
    add edx, [fx_list_y]
    mov [fx_row_y], edx
    mov esi, edi
    cmp eax, [fx_selected]
    jne .unselected
    call strlen
    shl ecx, 4
    add ecx, 12
    mov dword [r_x], 6
    mov [r_y], edx
    mov [r_w], ecx
    mov dword [r_h], 32
    mov dword [r_c], 0
    call fill_rect
    mov edx, 15
    jmp .name
.unselected:xor edx, edx
.name:mov eax, 12
    mov ebx, [fx_row_y]
    call fx_text
    cmp byte [fx_mode], 1
    jne .next
    push edi
    mov eax, [edi+16]
    call fx_size_string
    pop edi
    FXTEXT 448,[fx_row_y],fx_numbuf
    mov eax, [edi+20]
    call fx_date
    FXTEXT 624,[fx_row_y],fx_datebuf
.next:inc ebp
    jmp .loop
.footer:
    cmp dword [fx_count], 0
    jne .selected
    FXTEXT 12,[fx_list_y],st_empty
.selected:
    call fx_selection
    jc .count
    mov eax, [fx_selected]
    cmp eax, [fx_cached]
    je .cached_path
    mov [fx_cached], eax
    call fx_path
.cached_path:
    mov esi, [fx_pathptr]
    call strlen
    cmp ecx, 38
    jbe .path
    sub ecx, 38
    add esi, ecx
.path:mov eax, 12
    mov ebx, 520
    xor edx, edx
    call fx_text
    cmp byte [fx_mode], 2
    jne .count
    call fx_selection
    mov eax, [edi+20]
    call fx_date
    FXTEXT 12,560,fx_deleted_s
    FXTEXT 156,560,fx_datebuf
.count:
    mov eax, [fx_count]
    mov edi, fx_numbuf
    cmp byte [ui_ru], 0
    je .english_count
    mov esi, fx_total_ru
.copy_total:
    lodsb
    stosb
    test al, al
    jnz .copy_total
    dec edi
    mov eax, [fx_count]
    call fx_number
    jmp .count_ready
.english_count:
    call fx_number
    mov byte [edi], ' '
    inc edi
    mov esi, fx_items_s
    cmp eax, 1
    jne .items_plural
    mov esi, fx_item_s
.items_plural:
    cmp byte [fx_mode], 2
    je .suffix
    mov esi, fx_results_s
    cmp eax, 1
    jne .suffix
    mov esi, fx_result_s
.suffix:
    lodsb
    stosb
    test al, al
    jnz .suffix
.count_ready:
    mov esi, fx_numbuf
    call strlen
    shl ecx, 4
    mov eax, 788
    sub eax, ecx
    mov ebx, 560
    xor edx, edx
    call fx_text
    ; Native scrollbar, visible only when results exceed the viewport.
    mov eax, [fx_count]
    cmp eax, [fx_visible]
    jbe .menu
    mov eax, 778
    mov ebx, [fx_list_y]
    mov ecx, [fx_list_h]
    xor edx, edx
    mov esi, [fx_visible]
    shl esi, 5
    mov edi, [fx_count]
    shl edi, 5
    mov ebp, [fx_scroll]
    shl ebp, 5
    call sbar
.menu:
    call fx_context_draw
    call fx_menu_draw
    call mn_pdraw
    popad
    ret

fx_date:
    pushad
    test eax, eax
    jnz .known
    mov edi, fx_datebuf
    mov dword [edi], 'unkn'
    mov dword [edi+4], 'own'
    popad
    ret
.known:
    mov ebx, eax
    mov edi, fx_datebuf
    shr eax, 11
    and eax, 31
    call .two
    mov al, '.'
    stosb
    mov eax, ebx
    shr eax, 16
    and eax, 15
    call .two
    mov al, '.'
    stosb
    mov eax, ebx
    shr eax, 20
    add eax, 20
    call .two
    mov byte [edi], 0
    popad
    ret
.two:
    xor edx, edx
    mov ecx, 10
    div ecx
    add al, '0'
    stosb
    mov al, dl
    add al, '0'
    stosb
    ret

; Menu rows are measured and registered like the existing native File menu.
fx_menu_draw:
    cmp byte [fx_menu], 3
    jae fx_question_draw
    cmp byte [fx_menu], 0
    je .ret
    pushad
    mov dword [fx_menu_w], 396
    cmp byte [ui_ru], 0
    je .width_ready
    mov dword [fx_menu_w], 484
.width_ready:
    mov edi, fx_menu_ids
    mov esi, fx_menu_labels
    xor ecx, ecx
    cmp byte [fx_menu], 2
    je .sort
    cmp byte [fx_menu], 3
    jae .confirm
    cmp byte [fx_mode], 2
    je .trash
    mov dword [esi], fx_search_s
    mov byte [edi], 60
    mov dword [esi+4], fx_sort_s
    mov byte [edi+1], 61
    mov dword [esi+8], fx_reverse_s
    mov byte [edi+2], 62
    mov ecx, 3
    jmp .last
.trash:
    mov dword [fx_menu_w], 264
    cmp byte [ui_ru], 0
    je .trash_width
    mov dword [fx_menu_w], 288
.trash_width:
    mov dword [esi], fx_empty_s
    mov byte [edi], 65
    mov ecx, 1
    jmp .last
.sort:
    mov dword [esi], fx_name_s
    mov dword [esi+4], fx_type_s
    mov dword [esi+8], fx_size_s
    mov dword [esi+12], fx_modified_s
    mov dword [edi], 0x45444342
    mov ecx, 4
    jmp .finish
.confirm:
    mov dword [esi], fx_delete_question
    cmp byte [fx_menu], 4
    jne .question
    mov dword [esi], fx_empty_question
.question:
    mov byte [edi], 74
    mov dword [esi+4], fx_cancel_s
    mov byte [edi+1], 73
    mov dword [esi+8], fx_yes_s
    mov byte [edi+2], 72
    mov ecx, 3
    jmp .finish
.last:
    mov dword [esi+ecx*4], s_dk_t
    mov byte [edi+ecx], 70
    inc ecx
    mov dword [esi+ecx*4], s_exit
    mov byte [edi+ecx], 71
    inc ecx
.finish:
    mov [fx_menu_n], ecx
    call fx_menu_measure
    imul edx, ecx, 44
    add edx, 4
    mov [fx_menu_h], edx
    mov [r_h], edx
    mov dword [r_x], 8
    mov dword [r_y], 84
    mov eax, [fx_menu_w]
    mov [r_w], eax
    mov dword [r_c], 0
    call fill_rect
    mov dword [r_x], 4
    mov dword [r_y], 80
    call fill_rect
    mov dword [r_x], 6
    mov dword [r_y], 82
    mov eax, [fx_menu_w]
    sub eax, 4
    mov [r_w], eax
    sub dword [r_h], 4
    mov dword [r_c], 15
    call fill_rect
    RECT 4,42,80,34,0
    FXTEXT 12,44,s_file,15
    xor ebp, ebp
.row:
    mov ebx, ebp
    imul ebx, 44
    add ebx, 84
    mov dword [r_x], 6
    mov [r_y], ebx
    mov eax, [fx_menu_w]
    sub eax, 4
    mov [r_w], eax
    mov dword [r_h], 44
    mov al, [fx_menu_ids+ebp]
    mov dl, 5
    call ui_button_state
    mov [fx_menu_pressed], edi
    test edi, edi
    jz .white
    mov dword [r_c], 0
    call fill_rect
.white:
    mov eax, 12
    mov esi, [fx_menu_labels+ebp*4]
    mov edx, [fx_menu_pressed]
    neg edx
    and edx, 15
    call fx_text
    movzx eax, byte [fx_menu_ids+ebp]
    call fx_menu_key
    test esi, esi
    jz .next
    call strlen
    shl ecx, 4
    mov eax, [fx_menu_w]
    sub eax, ecx
    sub eax, 12
    call fx_text
.next:
    inc ebp
    cmp ebp, [fx_menu_n]
    jb .row
    popad
.ret:ret

; New hits are scoped to this app. Existing modal dialogs retain priority.
fx_hit:
    cmp byte [fx_menu], 3
    jae fx_question_hit
    cmp byte [fx_context], 0
    jne fx_context_hit
    mov esi, [m_x]
    mov edi, [m_y]
    cmp byte [fx_menu], 0
    je .toolbar
    cmp esi, 4
    jb .outside
    mov eax, [fx_menu_w]
    add eax, 4
    cmp esi, eax
    jae .outside
    cmp edi, 80
    jb .toolbar
    mov eax, edi
    sub eax, 80
    cmp eax, [fx_menu_h]
    jae .outside
    xor edx, edx
    mov ecx, 44
    div ecx
    cmp eax, [fx_menu_n]
    jae .outside
    mov al, [fx_menu_ids+eax]
    ret
.outside:
    mov al, 74
    ret
.toolbar:
    cmp edi, 42
    jb .body
    cmp edi, 76
    jae .body
    cmp esi, 4
    jb .zero
    cmp esi, 84
    jb .file
    cmp byte [fx_mode], 2
    je fx_trash_toolbar_hit
    call fx_toolbar_x
    cmp esi, eax
    jb .back
    mov edx, 128
    cmp byte [fx_mode], 2
    jne .hit_width
    mov edx, 144
    cmp byte [ui_ru], 0
    je .hit_width
    mov edx, 224
.hit_width:
    add eax, edx
    cmp esi, eax
    jae .back
    cmp byte [fx_mode], 0
    jne .tools_toolbar
    cmp byte [fl_view], 0
    jne .tools_toolbar
    cmp byte [fx_trash_card], 0
    jne .zero
    mov al, 189
    ret
.tools_toolbar:
    mov al, 180
    cmp byte [fx_mode], 2
    jne .ret
    mov al, 183
.ret:ret
.file:mov al, 27
    ret
.back:
    mov eax, [native_client_w]
    sub eax, 100
    cmp esi, eax
    jb .zero
    add eax, 96
    cmp esi, eax
    jae .zero
    mov al, 29
    ret
.body:
    cmp byte [fx_mode], 0
    je .card
    cmp byte [fx_mode], 1
    jne .list
    cmp edi, 144
    jb .list
    cmp edi, 184
    jae .list
    cmp esi, 24
    jb .zero
    cmp esi, 584
    jb .field
    cmp esi, 600
    jb .zero
    cmp esi, 776
    jae .zero
    mov al, 182
    ret
.field:mov al, 181
    ret
.list:
    mov eax, edi
    sub eax, [fx_list_y]
    jb .zero
    cmp eax, [fx_list_h]
    jae .zero
    cmp esi, 778
    jae .scroll
    xor edx, edx
    div dword [fx_step]
    cmp eax, [fx_visible]
    jae .zero
    add eax, [fx_scroll]
    cmp eax, [fx_count]
    jae .zero
    sub eax, [fx_scroll]
    add al, 80
    ret
.scroll:
    mov eax, [fx_count]
    cmp eax, [fx_visible]
    jbe .zero
    mov al, 99
    ret
.card:
    cmp byte [fl_view], 0
    jne .zero
    cmp byte [fx_trash_card], 0
    je .zero
    sub esi, [fx_trash_x]
    cmp esi, [pc_card_w]
    jae .zero
    sub edi, [fx_trash_y]
    cmp edi, 112
    jae .zero
    mov al, 189
    ret
.zero:xor al, al
    ret

; CF tells the existing FloFile dispatcher that the hit was consumed.
fx_press:
    cmp byte [fx_menu], 3
    jb .not_question
    cmp al, 74
    je .handled
.not_question:
    mov byte [fx_context], 0
    cmp al, 74
    je .dismiss
    cmp al, 27
    je .file
    cmp al, 29
    je .back
    cmp al, 60
    jb .normal
    cmp al, 76
    jbe .menu
.normal:
    cmp al, 180
    je .search
    cmp al, 181
    je fx_query_press
    cmp al, 182
    je .find
    cmp al, 184
    je .askempty
    cmp al, 189
    je .trash
    cmp byte [fx_mode], 0
    je .legacy
    cmp al, 99
    je .scroll
    cmp al, 80
    jb .handled
    cmp al, 93
    ja .handled
    sub al, 80
    movzx eax, al
    add eax, [fx_scroll]
    cmp eax, [fx_selected]
    jne .select
    mov edx, [ticks]
    sub edx, [fl_ct]
    cmp edx, 10
    ja .select
    cmp byte [fx_mode], 1
    je fx_open_result
.select:
    mov [fx_selected], eax
    mov eax, [ticks]
    mov [fl_ct], eax
    mov byte [fx_focus], 0
    jmp .draw
.menu:
    cmp al, 60
    je .search
    cmp al, 61
    je .sortmenu
    cmp al, 62
    je .reverse
    cmp al, 63
    je .restore
    cmp al, 64
    je .askpurge
    cmp al, 65
    je .askempty
    cmp al, 70
    je .disks
    cmp al, 71
    je .exit
    cmp al, 72
    je .confirm
    cmp al, 73
    je .dismiss
    cmp al, 75
    je .qfile
    cmp al, 76
    je .dismiss
    sub al, 66
    cmp al, 3
    ja .handled
    mov [fx_sortby], al
    jmp .resort
.reverse:
    xor byte [fx_reverse], 1
.resort:
    mov byte [fx_menu], 0
    cmp byte [fx_mode], 0
    jne .toolssort
    call files_list
    jmp .draw
.toolssort:
    call fx_sort
    mov dword [fx_selected], -1
    jmp .draw
.sortmenu:
    mov byte [fx_menu], 2
    jmp .draw
.qfile:
    xor byte [fx_qfile], 1
    jmp .draw
.file:
    xor byte [fx_menu], 1
    jmp .draw
.dismiss:
    mov byte [fx_modal], 0
    mov byte [fx_context], 0
    mov byte [fx_qfile], 0
    mov byte [fx_menu], 0
    jmp .draw
.search:
    mov byte [fx_mode], 1
    mov byte [fx_menu], 0
    mov byte [fx_focus], 1
    mov dword [fx_count], 0
    mov dword [fx_scroll], 0
    mov dword [fx_selected], -1
    mov byte [fx_qlen], 0
    mov byte [fx_query], 0
    mov byte [fx_car], 0
    mov byte [fx_anchor], 0
    jmp .draw
.find:
    mov byte [fx_focus], 0
    mov dword [fx_scroll], 0
    call wait_start
    call fx_collect
    call wait_end
    jmp .draw
.trash:
    mov byte [fx_mode], 2
    mov byte [fx_menu], 0
    mov dword [fx_scroll], 0
    call wait_start
    call fx_collect
    call wait_end
    jmp .draw
.restore:
    mov byte [fx_menu], 0
    call fx_restore
    stc
    ret
.askpurge:
    call fx_selection
    jc .handled
    mov byte [fx_menu], 3
    mov byte [fx_modal], 1
    mov byte [fx_qfile], 0
    jmp .draw
.askempty:
    mov byte [fx_menu], 4
    mov byte [fx_modal], 1
    mov byte [fx_qfile], 0
    jmp .draw
.confirm:
    call wait_start
    cmp byte [fx_menu], 4
    je .empty
    call fx_purge
    jc .failure
    jmp .refresh
.empty:
    mov dword [fx_selected], 0
.emptyloop:
    cmp dword [fx_count], 0
    je .refresh
    call fx_purge
    jc .failure
    call fx_collect
    mov dword [fx_selected], 0
    jmp .emptyloop
.refresh:
    mov byte [fx_modal], 0
    call wait_end
    mov byte [fx_menu], 0
    call fx_collect
    call fx_clamp
    jmp .draw
.failure:
    mov byte [fx_modal], 0
    call wait_end
    mov byte [fx_menu], 0
    call fx_failure
    stc
    ret
.back:
    cmp byte [fx_mode], 0
    je .legacy
    mov byte [fx_mode], 0
    mov byte [fx_menu], 0
    call files_list
    jmp .draw
.disks:
    mov byte [fx_menu], 0
    call dk_open
    stc
    ret
.exit:
    mov byte [fx_mode], 0
    mov byte [fx_menu], 0
    call files_close
    stc
    ret
.scroll:
    mov byte [sb_drag], 17
    mov byte [sb_ctx], 6
    call sb_grab
    cmp byte [sb_drag], 0
    je .handled
    call sb_set
    stc
    ret
.draw:call redraw
.handled:stc
    ret
.legacy:clc
    ret

fx_key:
    cmp byte [fx_context], 0
    je .not_context_key
    cmp al, 27
    jne .not_context_key
    mov byte [fx_context], 0
    jmp .draw
.not_context_key:
    cmp byte [fx_menu], 3
    jb .ordinary
    cmp al, 27
    je .cancel_question
    cmp al, 5
    je .cancel_question
    cmp al, 13
    jne .handled
    mov al, 72
    call fx_press
    jmp .handled
.cancel_question:
    mov al, 73
    call fx_press
    jmp .handled
.ordinary:
    cmp byte [fx_menu], 0
    je .query
    cmp al, 27
    jne .query
    mov byte [fx_menu], 0
    jmp .draw
.query:
    cmp byte [fx_mode], 2
    jne .commands
    cmp al, 0x9D
    je .empty_trash_key
    jmp .ordinary_tools_key
.commands:
    cmp al, 19                        ; Ctrl+S
    je .search_key
    cmp al, 0xB2                      ; Ctrl+Shift+S
    je .sort_key
    cmp al, 0xB1                      ; Ctrl+Shift+R
    je .reverse_key
.ordinary_tools_key:
    cmp byte [fx_mode], 0
    je .legacy
    cmp al, 5
    je .close
    cmp al, 4
    je .disks
    cmp al, 27
    je .back
    cmp byte [fx_focus], 0
    je .navigation
    cmp al, 13
    je .find
    call fx_edit
    call frame_begin
    call fx_query_draw
    call frame_end
    jmp .handled
.navigation:
    cmp al, 0x90
    je .up
    cmp al, 0x91
    je .down
    cmp al, 13
    je .open
    cmp al, 0x97                      ; Delete key
    je .delete
    jmp .handled
.up:cmp dword [fx_scroll], 0
    je .handled
    dec dword [fx_scroll]
    jmp .draw
.down:inc dword [fx_scroll]
    call fx_clamp
    jmp .draw
.open:
    cmp byte [fx_mode], 2
    je .handled
    call fx_open_result
    jmp .handled
.delete:
    mov al, 64
    call fx_press
    jmp .handled
.search_key:mov al, 60
    jmp .command_key
.sort_key:mov al, 61
    jmp .command_key
.reverse_key:mov al, 62
    jmp .command_key
.empty_trash_key:mov al, 65
.command_key:
    mov byte [d2_ctx], 0
    call fx_press
    jmp .handled
.find:mov al, 182
    call fx_press
    jmp .handled
.back:mov al, 29
    call fx_press
    jmp .handled
.disks:mov al, 70
    call fx_press
    jmp .handled
.close:call files_close
    jmp .handled
.draw:call redraw
.handled:stc
    ret
.legacy:clc
    ret
fx_rclick:
    jmp fx_trash_rclick

; Search result opens via existing app dispatch, using the original parent ID.
fx_open_result:
    call fx_selection
    jc .ret
    mov al, [edi+28]
    mov [fl_disk], al
    mov ax, [edi+24]
    mov [fl_fs3parent], ax
    cmp byte [edi+29], 2
    jne .file
    mov ax, [edi+26]
    mov [fl_fs3parent], ax
    mov byte [fx_mode], 0
    mov byte [fl_dep], 0
    mov byte [fl_view], 1
    call files_list
    call redraw
    stc
    ret
.file:
    mov esi, edi
    push esi
    call fx_path
    pop esi
    movzx eax, word [esi+24]
    mov [fs3_folder_id], eax
    mov byte [fx_focus], 0
    mov al, [fl_disk]
    xor edx, edx
    call com_try_open
    jc .notcom
    stc
    ret
.notcom:
    movzx eax, word [esi+26]
    dec eax
    call fx_protected
    jnc .regular
    call fl_istxt
    jc .regular
    call sys_run
    stc
    ret
.regular:
    call fl_issga
    jnc .not_sga
    push esi
    call itge_open
    pop esi
    mov al, [fl_disk]
    call itge_open_named
    stc
    ret
.not_sga:
    mov al, [fl_disk]
    call is_pcf
    jc .paint
    call text_open_named
    stc
    ret
.paint:call paint_open_named
    stc
    ret
.ret:stc
    ret

; Text input: full selection/copy/cut/paste, Delete, arrows and mouse drag.
fx_query_draw:
    pushad
    RECT 24,144,560,40,0
    RECT 26,146,556,36,15
    xor ebp, ebp
    movzx ecx, byte [fx_car]
    movzx edx, byte [fx_anchor]
    cmp ecx, edx
    jbe .range
    xchg ecx, edx
.range:mov [fx_from], cl
    mov [fx_to], dl
.loop:
    movzx eax, byte [fx_qlen]
    cmp ebp, eax
    jae .caret
    mov ebx, ebp
    shl ebx, 4
    add ebx, 36
    mov al, [fx_query+ebp]
    mov [fx_glyph], al
    xor edx, edx
    movzx eax, byte [fx_from]
    cmp ebp, eax
    jb .char
    movzx eax, byte [fx_to]
    cmp ebp, eax
    jae .char
    mov [r_x], ebx
    mov dword [r_y], 148
    mov dword [r_w], 16
    mov dword [r_h], 32
    mov dword [r_c], 0
    call fill_rect
    mov edx, 15
.char:
    mov eax, ebx
    mov ebx, 148
    mov esi, fx_glyph
    call fx_text
    inc ebp
    jmp .loop
.caret:
    cmp byte [fx_focus], 0
    je .ret
    mov al, [fx_from]
    cmp al, [fx_to]
    jne .ret
    movzx eax, byte [fx_car]
    shl eax, 4
    add eax, 36
    mov [r_x], eax
    mov dword [r_y], 148
    mov dword [r_w], 2
    mov dword [r_h], 32
    mov dword [r_c], 0
    call fill_rect
.ret:popad
    ret
fx_query_press:
    mov byte [fx_focus], 1
    call fx_mouse_cell
    mov [fx_car], al
    mov [fx_anchor], al
    mov byte [fx_drag], 1
    call frame_begin
    call fx_query_draw
    call frame_end
    stc
    ret
fx_mouse_cell:
    mov eax, [m_x]
    sub eax, 36
    jns .pos
    xor eax, eax
.pos:shr eax, 4
    movzx edx, byte [fx_qlen]
    cmp eax, edx
    jbe .ret
    mov eax, edx
.ret:ret
; Called by kernel on mouse motion/release. AL is the left-button state.
files_tools_motion:
    cmp byte [fx_drag], 0
    je .none
    test al, al
    jz .release
    call fx_mouse_cell
    cmp al, [fx_car]
    je .handled
    mov [fx_car], al
    call frame_begin
    call fx_query_draw
    call frame_end
.handled:stc
    ret
.release:mov byte [fx_drag], 0
.none:clc
    ret
fx_edit:
    cmp al, 1
    je .all
    cmp al, 3
    je .copy
    cmp al, 24
    je .cut
    cmp al, 22
    je .paste
    cmp al, 8
    je .backspace
    cmp al, 0x97
    je .delete
    cmp al, 0x93
    je .left
    cmp al, 0x94
    je .right
    cmp al, 0x95
    je .home
    cmp al, 0x96
    je .end
    cmp al, 32
    jb .ret
    cmp al, 0x90
    jb .insert
    cmp al, 0xA0
    jb .ret
.insert:
    push eax
    call fx_erase_selection
    pop eax
    movzx ecx, byte [fx_qlen]
    cmp ecx, 32
    jae .ret
    movzx edx, byte [fx_car]
.shift:
    mov bl, [fx_query+ecx]
    mov [fx_query+ecx+1], bl
    cmp ecx, edx
    je .put
    dec ecx
    jmp .shift
.put:
    mov [fx_query+edx], al
    inc byte [fx_qlen]
    inc byte [fx_car]
    jmp .anchor
.all:mov byte [fx_anchor], 0
    mov al, [fx_qlen]
    mov [fx_car], al
    ret
.copy:
    call fx_range
    mov [clip_len], ecx
    mov edi, clip_buf
    rep movsb
.ret:ret
.cut:
    call .copy
    jmp fx_erase_selection
.paste:
    xor ebp, ebp
.paste_loop:
    cmp ebp, [clip_len]
    jae .ret
    cmp byte [fx_qlen], 32
    jae .ret
    mov al, [clip_buf+ebp]
    cmp al, 32
    jb .paste_next
    call .insert
.paste_next:inc ebp
    jmp .paste_loop
.backspace:
    call fx_range
    test ecx, ecx
    jnz fx_erase_selection
    cmp byte [fx_car], 0
    je .ret
    dec byte [fx_car]
    jmp fx_erase_selection
.delete:
    call fx_range
    test ecx, ecx
    jnz fx_erase_selection
    mov al, [fx_car]
    cmp al, [fx_qlen]
    jae .ret
    inc byte [fx_anchor]
    jmp fx_erase_selection
.left:
    cmp byte [fx_shift], 0
    jne .left_step
    call fx_range
    test ecx, ecx
    jz .left_step
    mov [fx_car], al
    jmp .anchor
.left_step:
    cmp byte [fx_car], 0
    je .ret
    dec byte [fx_car]
    jmp .anchor
.right:
    cmp byte [fx_shift], 0
    jne .right_step
    call fx_range
    test ecx, ecx
    jz .right_step
    mov [fx_car], dl
    jmp .anchor
.right_step:
    mov al, [fx_car]
    cmp al, [fx_qlen]
    jae .ret
    inc byte [fx_car]
    jmp .anchor
.home:mov byte [fx_car], 0
    jmp .anchor
.end:mov al, [fx_qlen]
    mov [fx_car], al
.anchor:
    cmp byte [fx_shift], 0
    jne .ret
    mov al, [fx_car]
    mov [fx_anchor], al
    ret
fx_range:
    movzx eax, byte [fx_car]
    movzx edx, byte [fx_anchor]
    cmp eax, edx
    jbe .range
    xchg eax, edx
.range:mov ecx, edx
    sub ecx, eax
    lea esi, [fx_query+eax]
    ret
fx_erase_selection:
    call fx_range
    test ecx, ecx
    jz .ret
    mov ebx, ecx
    mov edi, esi
    add esi, ecx
    movzx ecx, byte [fx_qlen]
    sub ecx, edx
    inc ecx
    rep movsb
    sub [fx_qlen], bl
    mov [fx_car], al
    mov [fx_anchor], al
.ret:ret

; fx_menu in fixed header
fx_focus db 0
; fx_drag uses the fixed append-only module header byte.
fx_car db 0
fx_anchor db 0
fx_from db 0
fx_to db 0
fx_bid db 0
fx_glyph db 0,0
fx_row_y dd 0
fx_menu_w dd 396
; fx_menu_h in fixed header
fx_menu_n dd 0
fx_menu_pressed dd 0
fx_menu_ids times 8 db 0
fx_menu_labels times 8 dd 0
fx_trash_x dd 406
fx_trash_y dd 216
fx_numbuf times 16 db 0
fx_datebuf times 16 db 0
fx_search_s db 'Search',0
fx_search_title db 'Search / selected disk',0
fx_find_s db 'Find',0
fx_trash_s db 'Trash',0
fx_restore_s db 'Restore',0
fx_sort_s db 'Sort by',0
fx_reverse_s db 'Reverse order',0
fx_purge_s db 'Delete forever',0
fx_empty_s db 'Empty trash',0
fx_cancel_s db 'Cancel',0
fx_yes_s db 'Delete permanently',0
fx_name_s db 'Name',0
fx_type_s db 'Type',0
fx_size_s db 'Size',0
fx_modified_s db 'Modified',0
fx_deleted_s db 'Deleted:',0

; Navigation uses full FSM3 parent IDs instead of the former four-level UI stack.
fx_navigation:
    mov byte [fl_dep], 0
    mov byte [fl_insys], 0
    movzx eax, word [fl_fs3parent]
    test eax, eax
    jz .root
    mov byte [fl_dep], 1
    dec eax
    call fx_protected
    setc byte [fl_insys]
    inc eax
    mov [fx_navrow+26], ax
    mov al, [fl_disk]
    mov [fx_navrow+28], al
    mov edi, fx_navrow
    call fx_path
    mov esi, [fx_pathptr]
    add esi, 2
    push esi
    mov edi, fl_path
    mov esi, s_dk
.copy:lodsb
    stosb
    test al, al
    jnz .copy
    dec edi
    pop esi
    xor ecx, ecx
.tail:
    lodsb
    stosb
    test al, al
    jz .root
    inc ecx
    cmp ecx, 65
    jb .tail
    mov byte [edi], 0
.root:ret
fx_enter_folder:
    movzx edx, al
    movzx eax, byte [fl_ids+edx]
    movzx ecx, byte [fl_ids_hi+edx]
    shl ecx, 8
    or eax, ecx
    mov [fl_fs3parent], ax
    mov byte [fl_fs3page], 0
    mov byte [fl_scr], 0
    ret
fx_up_folder:
    movzx eax, word [fl_fs3parent]
    test eax, eax
    jz .ret
    dec eax
    call fx_record
    mov ax, [edi+26]
    mov [fl_fs3parent], ax
    mov byte [fl_fs3page], 0
    mov byte [fl_scr], 0
.ret:ret
fx_navrow times 32 db 0
fx_cached dd -1

fx_number:
    call u32str
    mov byte [edi], 0
    ret
fx_size_string:
    mov esi, fx_bytes_s
    cmp eax, 1024
    jb .bytes
    add eax, 1023
    shr eax, 10
    mov esi, fx_kb_s
.bytes:
    mov edi, fx_numbuf
    call fx_number
.copy:lodsb
    stosb
    test al, al
    jnz .copy
    ret
fx_trash_layout:
    xor ecx, ecx
.find:
    mov eax, ecx
    imul eax, DT_ESZ
    cmp byte [dtab+eax], 0
    je .found
    inc ecx
    cmp ecx, DT_N
    jb .find
    mov byte [fx_trash_card], 0
    ret
.found:
    mov byte [fx_trash_card], 1
    mov eax, ecx
    and eax, 1
    mov edx, [pc_card_w]
    add edx, 12
    imul eax, edx
    add eax, 24
    mov [fx_trash_x], eax
    shr ecx, 1
    imul ecx, 120
    add ecx, 96
    mov [fx_trash_y], ecx
    ret
fx_trash_card db 1
fx_items_s db 'items',0
fx_results_s db 'results',0
fx_bytes_s db ' B',0
fx_kb_s db ' KB',0
fx_delete_question db 'Delete forever?',0
fx_empty_question db 'Empty trash?',0

fx_slash_s db " / ",0
fx_drive_char db "C",0

fx_item_s db "item",0
fx_result_s db "result",0
fx_total_ru db 194,241,229,227,238,58,32,0
; Trash controls and context menus share the native button replay.
fx_trash_toolbar_hit:
    call fx_toolbar_x
    cmp esi, eax
    jb .back
    cmp esi, [fx_empty_right]
    jae .back
    mov al, 184
    ret
.back:mov eax, [native_client_w]
    sub eax, 100
    cmp esi, eax
    jb .none
    add eax, 96
    cmp esi, eax
    jae .none
    mov al, 29
    ret
.none:xor al, al
    ret

fx_trash_rclick:
    cmp byte [fx_mode], 2
    jne .ret
    cmp byte [fx_modal], 0
    jne .ret
    cmp byte [fx_context], 0
    jne .close
    mov byte [fx_menu], 0
    call fx_hit
    mov byte [fx_context], 2
    cmp al, 80
    jb .empty
    cmp al, 93
    ja .empty
    sub al, 80
    movzx eax, al
    add eax, [fx_scroll]
    mov [fx_selected], eax
    mov byte [fx_context], 1
    mov dword [fx_ctx_w], 128
    cmp byte [ui_ru], 0
    je .item_width
    mov dword [fx_ctx_w], 208
.item_width:
    mov dword [fx_ctx_n], 2
    jmp .position
.empty:
    mov dword [fx_ctx_w], 208
    cmp byte [ui_ru], 0
    je .empty_width
    mov dword [fx_ctx_w], 288
.empty_width:
    mov dword [fx_ctx_n], 1
.position:
    mov eax, 792
    sub eax, [fx_ctx_w]
    mov ebx, [m_x]
    cmp ebx, eax
    cmova ebx, eax
    mov [fx_ctx_x], ebx
    mov eax, [fx_ctx_n]
    imul eax, 40
    add eax, 4
    mov [fx_ctx_h], eax
    mov edx, 592
    sub edx, eax
    mov eax, [m_y]
    cmp eax, edx
    cmova eax, edx
    mov [fx_ctx_y], eax
    jmp redraw
.close:mov byte [fx_context], 0
    jmp redraw
.ret:ret
fx_context_hit:
    mov eax, [m_x]
    sub eax, [fx_ctx_x]
    cmp eax, [fx_ctx_w]
    jae .outside
    mov eax, [m_y]
    sub eax, [fx_ctx_y]
    cmp eax, [fx_ctx_h]
    jae .outside
    cmp byte [fx_context], 2
    je .empty
    cmp eax, 40
    jae .delete
    mov al, 63
    ret
.delete:mov al, 64
    ret
.empty:mov al, 65
    ret
.outside:mov al, 74
    ret
fx_context_draw:
    cmp byte [fx_context], 0
    je .ret
    pushad
    mov eax, [fx_ctx_x]
    add eax, 4
    mov [r_x], eax
    mov eax, [fx_ctx_y]
    add eax, 4
    mov [r_y], eax
    mov eax, [fx_ctx_w]
    mov [r_w], eax
    mov eax, [fx_ctx_h]
    mov [r_h], eax
    mov dword [r_c], 0
    call fill_rect
    sub dword [r_x], 4
    sub dword [r_y], 4
    call fill_rect
    add dword [r_x], 2
    add dword [r_y], 2
    sub dword [r_w], 4
    sub dword [r_h], 4
    mov dword [r_c], 15
    call fill_rect
    xor ebp, ebp
.row:
    mov eax, [fx_ctx_x]
    add eax, 8
    mov ebx, ebp
    imul ebx, 40
    add ebx, [fx_ctx_y]
    add ebx, 4
    mov esi, fx_restore_s
    cmp byte [fx_context], 2
    je .empty
    test ebp, ebp
    jz .label
    mov esi, s_delete
    jmp .label
.empty:mov esi, fx_empty_s
.label:xor edx, edx
    call fx_text
.register:
    mov eax, [fx_ctx_x]
    add eax, 2
    mov [r_x], eax
    mov [r_y], ebx
    sub dword [r_y], 2
    mov eax, [fx_ctx_w]
    sub eax, 4
    mov [r_w], eax
    mov dword [r_h], 36
    xor edi, edi
    call ui_button_rect
    inc ebp
    cmp ebp, [fx_ctx_n]
    jb .row
    popad
.ret:ret

; Standard System question: same frame, File row and font as Save changes?.
fx_question_draw:
    pushad
    RECT 216,200,384,216,0
    RECT 208,192,384,216,0
    RECT 210,194,380,212,15
    RECT 210,232,380,2,0
    mov eax, 208
    mov ebx, 196
    mov edx, 384
    mov esi, fx_system_s
    call sys_modal_center
    mov eax, 208
    mov ebx, 304
    mov edx, 384
    mov esi, fx_delete_question
    cmp byte [fx_menu], 4
    jne .question
    mov esi, fx_empty_question
.question:call sys_modal_center
    mov byte [fx_bid], 73
    mov eax, 232
    mov ebx, 356
    mov ecx, 160
    mov edx, 36
    mov esi, s_cancel
    call fx_button
    mov byte [fx_bid], 72
    mov eax, 408
    mov esi, s_ok
    call fx_button
    mov eax, 208
    mov ebx, 192
    mov ecx, 384
    mov dl, [fx_qfile]
    call sys_file_draw
    popad
    ret
fx_question_hit:
    mov esi, [m_x]
    sub esi, 208
    mov edi, [m_y]
    sub edi, 192
    mov dl, [fx_qfile]
    call sys_file_hit
    cmp al, 193
    je .file
    cmp al, 194
    je .exit
    cmp byte [fx_qfile], 0
    jne .outside
    cmp edi, 164
    jb .outside
    cmp edi, 200
    jae .outside
    cmp esi, 24
    jb .outside
    cmp esi, 184
    jb .cancel
    cmp esi, 200
    jb .outside
    cmp esi, 360
    jae .outside
    mov al, 72
    ret
.cancel:mov al, 73
    ret
.file:mov al, 75
    ret
.exit:mov al, 76
    ret
.outside:mov al, 74
    ret
fx_context db 0
fx_qfile db 0
fx_ctx_x dd 0
fx_ctx_y dd 0
fx_ctx_w dd 0
fx_ctx_h dd 0
fx_ctx_n dd 0
fx_empty_right dd 372
fx_system_s db 'System',0
fx_empty_short db 206,247,232,241,242,232,242,252,0

; Right-aligned native-size shortcut column, measured with translated labels.
fx_menu_key:
    mov esi, 0
    cmp al, 60
    je .search
    cmp al, 61
    je .sort
    cmp al, 62
    je .reverse
    cmp al, 65
    je .empty
    cmp al, 70
    je .disks
    cmp al, 71
    je .exit
    ret
.search:mov esi, fx_search_key
    ret
.sort:mov esi, fx_sort_key
    ret
.reverse:mov esi, fx_reverse_key
    ret
.empty:mov esi, fx_empty_key
    ret
.disks:mov esi, s_k_d
    ret
.exit:mov esi, s_k_e
    ret
fx_menu_measure:
    pushad
    mov dword [fx_menu_w], 264
    xor ebp, ebp
.row:
    mov esi, [fx_menu_labels+ebp*4]
    call strlen
    shl ecx, 4
    mov ebx, ecx
    movzx eax, byte [fx_menu_ids+ebp]
    call fx_menu_key
    xor ecx, ecx
    test esi, esi
    jz .width
    call strlen
    shl ecx, 4
    add ecx, 16
.width:
    add ecx, ebx
    add ecx, 24
    add ecx, 7
    and ecx, -8
    cmp ecx, [fx_menu_w]
    jbe .next
    mov [fx_menu_w], ecx
.next:inc ebp
    cmp ebp, [fx_menu_n]
    jb .row
    popad
    ret
fx_search_key db 'Ctrl+S',0
fx_sort_key db 'Ctrl+Shift+S',0
fx_reverse_key db 'Ctrl+Shift+R',0
fx_empty_key db 'Ctrl+E+T',0

fx_fat12_s db "FAT12: read only",0
