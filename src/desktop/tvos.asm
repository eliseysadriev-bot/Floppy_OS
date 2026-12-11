; TVOS uses the FloTerm editor, scrollback and current directory.
TV_SETTINGS_HIT    equ 143
TV_SETTINGS_BUTTON equ 8
TV_W               equ 8
TV_H               equ 16
TV_ROWS            equ 36
TV_X               equ 10
TV_Y               equ 8
TV_PITCH           equ 100
TV_COLS            equ (800 - TV_X) / TV_W   ; includes one cell for the final caret
TV_TEXT_C          equ TV_COLS - 1
TV_CELLS           equ TR_BUF + TR_HISTORY_BYTES   ; low byte glyph, high byte display state
TV_SELECTED        equ 1
TV_CARET           equ 2
TV_CONFIRM_EXIT    equ 2

tv_boot:
    cmp byte [tv_startup], 1
    jne .done
    cmp byte [d2_ist], 0
    jne .done
    cmp byte [d2_wl], 0
    jne .done
    mov byte [tv_active], 1
    mov byte [tv_ready], 1
    mov dword [tr_width], TV_TEXT_C
    call tr_reset
    jmp redraw
.done:
    ret

tv_enter:
    cmp dword [tv_program], 0
    jne .busy
    mov byte [tv_active], 1
    mov byte [tv_ready], 1
    mov byte [tv_screen], 0
    mov byte [tr_menu], 0
    mov byte [cu_kind], 0
    mov eax, TV_TEXT_C
    jmp tr_reflow
.busy:
    mov al, 3
    jmp tr_msg

tv_gui:
    mov byte [tv_active], 0
    mov byte [cu_kind], 0
    mov eax, TR_C
    call tr_reflow
    cmp byte [d2_tr], 0
    jne redraw
    call tr_prompt
    jmp redraw

st_startup_toggle:
    xor byte [tv_startup], 1
    call st_save
    jmp redraw

tv_redraw:
    mov byte [tv_screen], 0
tv_draw:
    pushad
    call tr_caret_position
    mov [tr_caret_row], eax
    mov [tr_caret_column], edx
    cld
    mov eax, [tr_ln]
    add eax, [tr_discarded]
    lea edx, [eax - TV_ROWS + 1]
    cmp edx, [tr_banner_rows]
    cmovl edx, [tr_banner_rows]
    cmp byte [tv_screen], 0
    je .clear
    ; Keep the viewport still when backspace unwraps the current command.
    cmp edx, [tv_first]
    cmovb edx, [tv_first]
    mov eax, edx
    sub eax, [tv_first]
    jz .visible
    cmp eax, TV_ROWS
    jae .clear
    push edx
    call tv_scroll_pixels
    pop edx
    jmp .visible
.clear:
    RECT 0, 0, 800, 600, C_BLACK
    mov edi, TV_CELLS
    mov ecx, TV_ROWS * TV_COLS
    mov ax, ' '
    rep stosw
.visible:
    mov byte [tv_screen], 1
    mov [tv_first], edx
    sub edx, [tr_discarded]
    mov [tr_fl], edx
    mov dword [tr_vr], TV_ROWS
    call tv_selection
    push edx                       ; first unselected cell after the selection
    push eax                       ; first selected cell
    imul esi, [tr_fl], TR_W
    add esi, TR_BUF
    mov edi, TV_CELLS
    xor ebx, ebx                   ; row on screen
    xor ebp, ebp                   ; cell in the viewport
.row:
    xor ecx, ecx                   ; column on screen
.column:
    mov eax, ' '
    mov edx, [tr_fl]
    add edx, ebx
    cmp edx, [tr_ln]
    ja .compare
    cmp ecx, TV_TEXT_C
    je .caret
    mov al, [esi + ecx]
    cmp ebp, [esp]
    jl .caret
    cmp ebp, [esp + 4]
    jge .caret
    mov ah, TV_SELECTED
.caret:
    cmp edx, [tr_caret_row]
    jne .compare
    cmp ecx, [tr_caret_column]
    jne .compare
    cmp byte [tv_confirm], 0
    jne .compare
    mov ah, TV_CARET
.compare:
    cmp ax, [edi]
    je .next
    mov [edi], ax
    call tv_draw_cell
.next:
    add edi, 2
    inc ecx
    cmp ecx, TV_COLS
    jae .next_row
    inc ebp
    jmp .column
.next_row:
    add esi, TR_W
    inc ebx
    cmp ebx, TV_ROWS
    jb .row
    add esp, 8
    popad
    ret

; Signed selection bounds in viewport cells, from the shared line editor.
tv_selection:
    xor eax, eax
    xor edx, edx
    cmp byte [tr_selected], 0
    je .done
    mov ecx, [tr_startln]
    sub ecx, [tr_fl]
    imul ecx, TV_TEXT_C
    add ecx, [tr_startcol]
    movzx eax, byte [tr_sel_a]
    movzx edx, byte [tr_sel_b]
    cmp eax, edx
    jbe .ordered
    xchg eax, edx
.ordered:
    add eax, ecx
    add edx, ecx
.done:
    ret

; Repaint one cell. The caret occupies the insertion point without
; writing a character into either the input or the transcript.
tv_draw_cell:
    pushad
    imul edx, ecx, TV_W
    add edx, TV_X
    mov [r_x], edx
    mov [tr_gx], edx
    imul edx, ebx, TV_H
    add edx, TV_Y
    mov [r_y], edx
    mov [tr_gy], edx
    mov dword [r_w], TV_W
    mov dword [r_h], TV_H
    mov dword [r_c], C_BLACK
    cmp ah, TV_SELECTED
    jne .background
    mov dword [r_c], C_WHITE
.background:
    call fill_rect
    cmp ah, TV_CARET
    je .bar
    cmp al, ' '
    je .done
    xor dword [r_c], C_WHITE
    call tr_glyph
    jmp .done
.bar:
    add dword [r_y], 2
    mov dword [r_w], 1
    mov dword [r_h], TV_H - 4
    mov dword [r_c], C_WHITE
    call fill_rect
.done:
    popad
    ret

; Scroll an intact screen with VGA latches, preserving all four planes.
; Shift the cache by the same count, then blank the newly exposed rows.
tv_scroll_pixels:
    cmp byte [render_ready], 0
    je .vga
    push eax
    pushad
    imul eax, TV_H
    imul esi, eax, VID_ROW
    mov edi, RENDER_CANVAS + TV_Y * VID_ROW
    add esi, edi
    mov ecx, TV_ROWS * TV_H
    sub ecx, eax
    imul ecx, VID_ROW
    rep movsb
    mov dword [r_x], 0
    mov dword [r_y], TV_Y
    mov dword [r_w], 800
    mov dword [r_h], TV_ROWS * TV_H
    call render_mark
    popad
    pop eax
    mov ebx, eax
    jmp .cells
.vga:
    mov ebx, eax
    imul eax, TV_H
    imul esi, eax, TV_PITCH
    mov edi, VGA + TV_Y * TV_PITCH
    add esi, edi
    mov ecx, TV_ROWS * TV_H * TV_PITCH
    imul edx, eax, TV_PITCH
    sub ecx, edx
    mov dx, 0x3C4
    mov ax, 0x0F02
    out dx, ax
    mov dx, 0x3CE
    mov ax, 0x0105
    out dx, ax
    rep movsb
.cells:
    imul esi, ebx, TV_COLS * 2
    add esi, TV_CELLS
    mov edi, TV_CELLS
    mov ecx, TV_ROWS
    sub ecx, ebx
    imul ecx, TV_COLS
    rep movsw
    imul ecx, ebx, TV_COLS
    mov ax, ' '
    rep stosw
    mov eax, TV_ROWS
    sub eax, ebx
    imul eax, TV_H
    add eax, TV_Y
    imul ebx, TV_H
    RECT 0, eax, 800, ebx, C_BLACK
    ret


tv_mouse:
    pushad
    mov al, [m_btn]
    and al, 1
    xchg al, [btn_old]
    cmp byte [btn_old], 0
    je .release
    cmp byte [tv_confirm], 0
    jne .done
    test al, al
    jnz .drag
    call tr_mouse_down
    jmp .done
.drag:
    call tr_mouse_move
    jmp .done
.release:
    mov byte [tr_sel_drag], 0
.done:
    popad
    ret

tv_message:
    movzx eax, al
    cmp eax, 7
    jbe .known
    xor eax, eax
.known:
    mov esi, [tr_dm + eax * 4]
tv_say:
    jmp tr_say

tv_help:
    mov esi, s_tv_help_lines
.line:
    cmp byte [esi], 0
    je .done
    push esi
    call tv_say
    pop esi
.next:
    lodsb
    test al, al
    jnz .next
    jmp .line
.done:
    ret

; Launch using the existing windows. A hidden or minimized program still
; counts as open. The shell resumes after this particular program closes.
tv_run:
    cmp byte [esi], 0
    je .list
    call tr_app_name
    jc .com_file
    call tv_find_app
    jc .com_file
    cmp dword [edi + 4], cal_open
    je tr_run_calendar
    jmp tv_launch
.com_file:
    ; Reuse FloTerm dispatch only for the newly agreed COM route.
    mov esi, [tr_arg]
    mov edi, esi
.word:
    cmp byte [edi], 0
    je .suffix
    cmp byte [edi], ' '
    je .suffix
    inc edi
    jmp .word
.suffix:
    mov eax, edi
    sub eax, esi
    cmp eax, 5
    jb tv_missing
    mov eax, [edi-4]
    or eax, 0x20202000
    cmp eax, '.com'
    je cmd_run
    jmp tv_missing
.list:
    mov esi, s_tv_apps1
    call tr_say
    mov esi, s_tv_apps2
    call tr_say
    mov esi, s_tv_apps3
    jmp tr_say

; FloCalendar.sys fills all 15 name bytes available in tr_t1.
tr_app_name:
    mov edx, 15
    call tv_one_name_limited
    jc .done
    mov edi, esi
.lower:
    mov al, [edi]
    test al, al
    jz .done
    cmp al, 'A'
    jb .next
    cmp al, 'Z'
    ja .next
    or byte [edi], 0x20
.next:
    inc edi
    jmp .lower
.done:
    ret

; Find a built-in app by its normalized name, with or without ".sys".
; Return EDI = descriptor or CF=1 if the name is absent.
tv_find_app:
    mov edi, tv_apps
.find:
    cmp byte [edi], 0
    je .missing
    push esi
    push edi
.match:
    lodsb
    cmp byte [edi], 0
    je .suffix
    cmp al, [edi]
    jne .mismatch
    inc edi
    jmp .match
.suffix:
    test al, al
    jz .found
    dec esi
    cmp dword [esi], '.sys'
    jne .mismatch
    cmp byte [esi + 4], 0
    je .found
.mismatch:
    pop edi
    pop esi
    call .skip_name
    add edi, 11
    jmp .find
.found:
    pop edi
    pop esi
    call .skip_name
    clc
    ret
.missing:
    stc
    ret
.skip_name:
    xor eax, eax
    mov ecx, 16
    repne scasb
    ret

tr_run_calendar:
    cmp dword [tv_program], 0
    jne tr_app_busy
    cmp dword [0x54000], 'FSYS'
    jne tv_missing
    cmp dword [0x54004], 16
    jne tv_missing
    jmp tv_launch

cmd_edit:
    cmp byte [esi], 0
    jne .named
    call tr_text_available
    jc tr_app_busy
    mov edi, tv_text_app
    call tv_set_return
    jmp text_open_note
.named:
    call tv_one_name
    jc tv_bad_args
    call tv_name_ok
    jc tr_den
    call tv_writable
    jc .done
    call tv_find
    jc tv_missing
    cmp cl, 1
    jne tv_missing
    call tr_text_available
    jc tr_app_busy
    mov edi, tv_text_app
    call tv_set_return
    mov al, [tr_dsk]
    mov esi, tr_t1
    call text_open_named
    cmp byte [d2_text], 0
    jne .done
    ; Abort the return target if FloText could not load the file.
    mov dword [tv_program], 0
    cmp byte [tv_from_term], 0
    jne .done
    mov byte [d2_err], 0
    mov byte [tv_active], 1
    mov eax, TV_TEXT_C
    call tr_reflow
    jmp tv_io_error
.done:
    ret

tr_text_available:
    cmp dword [tv_program], 0
    jne .busy
    cmp byte [d2_text], 0
    jne .busy
    bt dword [mn_mask], 6
    jc .busy
    mov al, 2
    jmp z_has
.busy:
    stc
    ret

tr_app_busy:
    mov esi, s_tr_app_busy
    jmp tv_say

; EDI points to the launched app. Preserve its originating shell.
tv_set_return:
    mov [tv_program], edi
    cmp byte [tv_active], 0
    sete byte [tv_from_term]
    mov byte [tv_active], 0
    mov byte [cu_kind], 0
    mov eax, TR_C
    jmp tr_reflow

tv_launch:
    push eax
    mov eax, [edi+4]
    call app_open_allowed
    pop eax
    jnc tv_missing
    call tv_set_return
    movzx edx, byte [edi + 9]
    cmp dl, 0xFF
    je .visible
    bt dword [mn_mask], edx
    jnc .visible
    call mn_restore
    jmp redraw
.visible:
    mov eax, [edi]
    cmp byte [eax], 0
    jne .front
    mov al, [edi + 8]
    test al, al
    jz .open
    call z_has
    jnc .open
    call z_hide_others
    mov eax, [edi]
    mov byte [eax], 1
    jmp redraw
.front:
    mov dl, [edi + 10]
    test dl, dl
    jz redraw
    call fz_top
    jmp redraw
.open:
    jmp [edi + 4]

tv_resume:
    pushad
    mov edi, [tv_program]
    test edi, edi
    jz .done
    mov eax, [edi]
    cmp byte [eax], 0
    jne .done
    movzx edx, byte [edi + 9]
    cmp dl, 0xFF
    je .check_hidden
    bt dword [mn_mask], edx
    jc .done
.check_hidden:
    mov al, [edi + 8]
    test al, al
    jz .closed
    call z_has
    jc .done
.closed:
    mov dword [tv_program], 0
    call cursor_hide
    cmp byte [tv_from_term], 0
    je .fullscreen
    cmp byte [d2_tr], 0
    je .draw
    mov dl, 4
    call fz_top
    jmp .draw
.fullscreen:
    mov byte [tv_active], 1
    mov eax, TV_TEXT_C
    call tr_reflow
    cmp byte [tr_inlen], 0
    jne .draw
    call tr_input_origin
.draw:
    call redraw
    call cursor_show
.done:
    popad
    ret

%macro TV_APP 6
    db %1, 0
    dd %2, %3
    db %4, %5, %6
%endmacro

tv_apps:
    db "flotext", 0
tv_text_app:
    dd d2_text, text_open
    db 2, 6, 0
    TV_APP "flofile", d2_files, files_open, 1, 7, 0
    TV_APP "flocalc", d2_calc, calc_open, 0, 0xFF, 7
    TV_APP "flopaint", d2_paint, paint_open, 3, 8, 0
    TV_APP "flotasks", d2_tm, tm_toggle, 0, 0xFF, 9
    TV_APP "floitge", d2_itge, itge_open, 5, 9, 0
    TV_APP "floclock", d2_ck, ck_open, 0, 3, 3
    TV_APP "floboil", d2_boil, boil_open, 4, 10, 0
    TV_APP "flocalendar", d2_cal, cal_open, 0, 0xFF, 8
    db 0

tv_commands:
    TC "help", tv_help
    TC "gui", tv_gui
    TC "clr", cmd_cls
    TC "echo", tv_echo
    TC "dir", cmd_dir
    TC "cd", tv_cd
    TC "disks", cmd_disks
    TC "run", tv_run
    TC "delf", tv_del_file
    TC "mkdir", tv_mkdir
    TC "rmdir", tv_del_dir
    TC "ren", tv_rename
    TC "copy", tv_copy
    TC "move", tv_move
    db 0

tv_startup db 0
tv_active  db 0
tv_ready   db 0
tv_confirm db 0
tv_program dd 0
tv_from_term db 0
tv_screen  db 0
tv_first   dd 0

s_tv_startup  db "Startup mode", 0
s_tv_desktop  db "Desktop", 0
s_tv_name     db "TVOS", 0
s_tv_help_lines:
    db "help - show command list", 0
    db "dir - list files and folders", 0
    db "cd - open a folder (cd DIR)", 0
    db "disks - list disks", 0
    db "disk - select a disk (disk X)", 0
    db "create - create an empty file", 0
    db "mkdir - create a folder", 0
    db "delf - delete a file", 0
    db "rmdir - delete an empty folder", 0
    db "ren - rename (ren OLD NEW)", 0
    db "copy - copy (copy NAME DEST)", 0
    db "move - move into a folder", 0
    db "echo - print text (> FILE saves)", 0
    db "run - start a program (run APP)", 0
    db "edit - open a file or note", 0
    db "gui - return to the desktop", 0
    db "clear - clear the screen", 0
    db "clr - clear the screen", 0
    db "ver - show Floppy OS version", 0
    db "about - about Floppy OS", 0
    db "credits - show authors", 0
    db "time - show current time", 0
    db "date - show current date", 0
    db "reboot - restart the system", 0
    db "exit - ask to shut down", 0
    db 0
s_tr_app_busy db "Close the current app first", 0
s_tv_apps1    db "FloText FloFile FloCalc FloPaint", 0
s_tv_apps2    db "FloTasks FloItge FloClock", 0
s_tv_apps3    db "boil FloCalendar", 0

%include "src/desktop/tvos_files.asm"

