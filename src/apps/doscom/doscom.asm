; This section is assembled after FloCalendar's 8192 bytes and loaded by ATA.
section .doscom start=8192 vstart=0x900000 align=1
%include "src/include/comabi.inc"
db 'FCOM'
dd 1
times 0x10-($-$$) db 0
jmp near c_open
jmp near c_tick
jmp near c_key
jmp near c_mouse
jmp near c_draw
jmp near c_badge

c_dialog equ COM_STATE+2
c_menu equ COM_STATE+3
c_press equ COM_STATE+4
c_oldbtn equ COM_STATE+5
c_help equ COM_STATE+6
c_drag equ COM_STATE+7
c_top equ COM_STATE+8
c_left equ COM_STATE+12
c_context equ COM_STATE+16
c_line equ COM_STATE+20
c_time equ COM_STATE+24
c_name equ COM_STATE+32
c_args equ COM_STATE+64
c_text equ COM_STATE+196
c_drag_origin equ COM_STATE+0x184
c_drag_value equ COM_STATE+0x188
c_input equ COM_STATE+0x18C
c_modal_layer equ COM_STATE+0x1C8
c_last_hit equ COM_STATE+0x1A0
c_dialog_x equ COM_STATE+0x1B0
c_dialog_y equ COM_STATE+0x1B4
c_anchor_x equ COM_STATE+0x1B8
c_anchor_y equ COM_STATE+0x1BC
c_outline_x equ COM_STATE+0x1CC
c_outline_y equ COM_STATE+0x1D0
c_outline_on equ COM_STATE+0x1D4

; ESI filename, EDX arguments, AL disk. Caller already selected folder.
; CF clear means the .com request was handled, including validation failure.
c_open:
    cmp byte [com_active], 0
    jne .already
    pushad
    push eax
    push esi
    mov edi, c_name
    mov ecx, 16
    rep movsb
    mov byte [c_name+15], 0
    call c_display_init
    mov dword [c_dialog_x], 208
    mov dword [c_dialog_y], 192
    mov byte [com_yield], 0
    mov dword [c_last_hit], 0
    mov byte [c_outline_on], 0
    mov esi, edx
    mov edi, c_args
    mov ecx, 125
    test esi, esi
    jz .noargs
.args:lodsb
    test al, al
    jz .argsend
    stosb
    loop .args
    cmp byte [esi], 0
    jne .argtoolong
.argsend:mov byte [edi], 0
    jmp .load
.noargs:mov byte [edi], 0
.load:
    pop esi
    pop eax
    cmp dword [F12_CODE], 'F12R'
    jne .loadfailed
    cmp dword [COMX_CODE], 'FCX1'
    jne .loadfailed
    cmp byte [com_active], 0
    jne .busy
    call fs_setdisk
    jc .loadfailed
    mov esi, c_name
    call file_read
    jc .loadfailed
    test eax, eax
    jz .loadfailed
    cmp eax, 0xFF00
    ja .loadfailed
    push eax
    mov edi, COM_MEMORY
    xor eax, eax
    mov ecx, 65536/4
    rep stosd
    mov edi, COM_STATE
    mov ecx, 32/4
    rep stosd
    mov edi, G_AX
    mov ecx, 128/4
    rep stosd
    pop ecx
    mov esi, DATA_BUF
    mov edi, COM_MEMORY+0x100
    rep movsb
    mov word [COM_MEMORY], 0x20CD
    mov word [COM_MEMORY+2], 0x2000
    mov word [COM_MEMORY+0xFFFE], 0
    mov dword [G_ES], 0x10001000
    mov dword [G_SS], 0x10001000
    mov word [G_IP], 0x100
    mov word [G_SP], 0xFFFE
    mov word [G_FL], 0x202
    mov esi, c_args
    mov edi, COM_MEMORY+0x81
    xor ecx, ecx
    cmp byte [esi], 0
    je .tailend
    mov al, ' '
    stosb
    inc ecx
.tail:lodsb
    test al, al
    jz .tailend
    stosb
    inc ecx
    jmp .tail
.tailend:
    mov [COM_MEMORY+0x80], cl
    mov byte [edi], 13
    mov dword [c_dialog_x], 208
    mov dword [c_dialog_y], 192
    mov byte [com_yield], 0
    mov byte [c_last_hit], 0
    call comx_init
    mov edi, COM_SCREEN
    mov al, ' '
    mov ecx, 2000
    rep stosb
    mov byte [com_active], 1
    call com_host_hide
    mov [c_context], eax
    mov eax, [ticks]
    mov [c_time], eax
    jmp .draw
.busy:
    ; One bounded guest at a time; do not overwrite the running program.
    jmp .done
.argtoolong:
    pop esi
    pop eax
.loadfailed:
    mov edi, COM_STATE
    xor eax, eax
    mov ecx, 8
    rep stosd
    mov byte [com_active], 1
    mov byte [com_paused], 0
    mov byte [c_dialog], 3
    call com_host_hide
    mov [c_context], eax
.draw:call redraw
.done:popad
.already:
    clc
    ret

c_speaker_sync:
    cmp dword [COMX_CODE], 'FCX1'
    jne .done
    jmp comx_speaker
.done:ret

c_outline_clear:
    cmp byte [c_outline_on], 0
    je .done
    pushad
    mov eax, [c_outline_x]
    mov ebx, [c_outline_y]
    call com_dialog_outline
    mov byte [c_outline_on], 0
    popad
.done:ret

c_finish:
    call c_outline_clear
    mov byte [com_yield], 0
    mov byte [com_active], 0
    call c_speaker_sync
    mov byte [c_dialog], 0
    mov byte [c_drag], 0
    mov eax, [c_context]
    call com_host_show
    jmp redraw

c_tick:
    pushad
    cmp byte [com_active], 0
    je .r
    cmp byte [com_paused], 0
    jne .r
    cmp byte [c_dialog], 0
    jne .r
    mov eax, [ticks]
    cmp byte [com_yield], 0
    jne .resume
    sub eax, [c_time]
    mov edx, 1
    cmp byte [g_video], 0x13
    jne .interval
    inc edx
.interval:
    cmp eax, edx
    jb .r
    mov eax, [ticks]
    mov [c_time], eax
.resume:
    call g_slice
    cmp byte [com_active], 0
    je .r
    cmp byte [g_changed], 0
    je .graphics
    mov byte [g_changed], 0
    call redraw
    jmp .r
.graphics:
    cmp byte [g_video], 0x13
    jne .r
    cmp byte [g_vdirty], 0
    je .r
    cmp byte [c_help], 0
    jne .full
    cmp byte [c_menu], 0
    jne .full
    call frame_begin
    call c_graphics_draw
    call frame_end
    jmp .r
.full:call redraw
.r:call c_speaker_sync
    popad
    ret

c_key:
    pushad
    cmp byte [c_drag], 10
    jne .notdragging
    cmp al, 27
    jne .r
    call frame_begin
    call c_outline_clear
    mov byte [c_drag], 0
    mov byte [c_press], 0
    mov al, 0
    call com_cursor
    call frame_end
    jmp .r
.notdragging:
    cmp byte [c_help], 0
    je .normal
    mov byte [c_help], 0
    jmp .draw
.normal:
    cmp byte [c_dialog], 0
    jne .question
    cmp al, 5
    je .ask
    cmp byte [c_menu], 0
    je .guestkey
    mov byte [c_menu], 0
    cmp al, 27
    je .draw
.guestkey:
    ; Escape belongs to the native UI, never the interpreted game.
    cmp al, 27
    je .r
    mov byte [c_menu], 0
    mov byte [c_press], 0
    cmp byte [g_wait], 4
    je .line
    cmp al, 0x9A
    jae .r
    call c_bios_key
    mov [c_input], ax
    call comx_key
    mov ax, [c_input]
    cmp byte [g_wait], 0
    je .queue
    mov byte [G_AX], al
    cmp byte [g_wait], 3
    jne .doskey
    mov ax, [c_input]
    mov [G_AX], ax
.doskey:
    cmp byte [g_wait], 3
    je .read
    test al, al
    jnz .notextended
    mov al, [c_input+1]
    mov word [g_key], 0
    mov [g_key], al
    mov byte [G_AX], 0
    jmp .read
.notextended:
    cmp byte [g_wait], 1
    jne .read
    call g_putch
.read:mov byte [g_wait], 0
    jmp .draw
.queue:
    mov ax, [c_input]
    mov [g_key], ax
    jmp .r
.line:
    mov edi, [c_line]
    movzx ecx, byte [edi+1]
    cmp al, 13
    je .lineend
    cmp al, 8
    je .backspace
    cmp al, 32
    jb .r
    cmp al, 127
    jae .r
    movzx edx, byte [edi]
    cmp edx, 1
    jbe .r
    dec edx
    cmp ecx, edx
    jae .r
    mov [edi+ecx+2], al
    inc byte [edi+1]
    call g_putch
    jmp .draw
.backspace:
    test ecx, ecx
    jz .r
    dec byte [edi+1]
    call g_putch
    mov al, ' '
    call g_putch
    mov al, 8
    call g_putch
    jmp .draw
.lineend:
    mov byte [edi+ecx+2], 13
    mov byte [g_wait], 0
    call g_putch
    mov al, 10
    call g_putch
    jmp .draw
.question:
    cmp al, 13
    je .finish
    cmp al, 27
    je .cancel
    cmp al, 5
    je .cancel
    jmp .r
.finish:call c_finish
    jmp .r
.cancel:
    cmp byte [c_dialog], 1
    jne .finish
    mov byte [c_dialog], 0
    call c_speaker_sync
    mov byte [c_menu], 0
    jmp .draw
.ask:mov byte [c_dialog], 1
    call c_speaker_sync
    mov byte [c_menu], 0
.draw:call redraw
.r:popad
    ret

; BIOS scan/ASCII pairs derived from the host key event, without changing
; the host layout. The selected initial stage accepts ASCII text input.
c_bios_key:
    movzx eax, al
    cmp al, 0x90
    jb .ascii
    cmp al, 0x99
    ja .unsupported
    sub eax, 0x90
    mov ah, [c_extended+eax]
    xor al, al
    ret
.unsupported:xor eax, eax
    ret
.ascii:
    push esi
    push edx
    mov dl, al
    cmp dl, 'A'
    jb .lookup
    cmp dl, 'Z'
    ja .lookup
    or dl, 0x20
.lookup:
    mov esi, c_scan
.scan:
    cmp byte [esi], 0
    je .done
    cmp dl, [esi]
    je .found
    add esi, 2
    jmp .scan
.found:mov ah, [esi+1]
.done:pop edx
    pop esi
    ret
c_extended db 0x48,0x50,0,0x4B,0x4D,0x47,0x4F,0x53,0x49,0x51
c_scan db 'q',16,'w',17,'e',18,'r',19,'t',20,'y',21,'u',22,'i',23,'o',24,'p',25
       db 'a',30,'s',31,'d',32,'f',33,'g',34,'h',35,'j',36,'k',37,'l',38
       db 'z',44,'x',45,'c',46,'v',47,'b',48,'n',49,'m',50
       db '1',2,'2',3,'3',4,'4',5,'5',6,'6',7,'7',8,'8',9,'9',10,'0',11
       db ' ',57,13,28,8,14,9,15,27,1,0

; Buttons own their mouse press until release, and cancel when released outside.
; EAX=buttons, EDX=wheel delta. CF set: consumed by the guest surface.
c_mouse:
    pushad
    mov ebp, eax
    mov ebx, edx
    push ebx
    call c_hit
    pop ebx
    movzx edi, al
    xor eax, eax
    test edi, edi
    jz .dragcursor
    cmp edi, 10
    je .dragcursor
    mov al, 1
.dragcursor:
    cmp byte [c_drag], 8
    je .handcursor
    cmp byte [c_drag], 9
    jne .windowcursor
.handcursor:
    mov al, 1
.windowcursor:
    cmp byte [c_drag], 10
    je .movecursor
    cmp edi, 10
    jne .cursorready
    test ebp, 1
    jz .cursorready
.movecursor:
    mov al, 9
.cursorready:
    call com_cursor
    call com_cursor_ready
    cmp byte [c_drag], 0
    jne .drag
    test ebp, 1
    jz .released
    test byte [c_oldbtn], 1
    jnz .held
    jmp .mousedown
.mousedown:
    test edi, edi
    jnz .newpress
    mov byte [c_menu], 0
    mov byte [c_help], 0
.newpress:
    cmp edi, 10
    je .dialogstart
    mov eax, edi
    mov [c_press], al
    cmp edi, 8
    je .startdrag
    cmp edi, 9
    jne .held
.startdrag:
    mov eax, edi
    mov [c_drag], al
    mov eax, [m_y]
    mov edx, [c_top]
    cmp edi, 8
    je .dragstart
    mov eax, [m_x]
    mov edx, [c_left]
.dragstart:
    mov [c_drag_origin], eax
    mov [c_drag_value], edx
    jmp .drag
.held:
    test byte [c_oldbtn], 1
    jz .heldpaint
    cmp edi, [c_last_hit]
    je .consumed
    cmp byte [c_press], 0
    je .consumed
.heldpaint:
    cmp byte [com_paused], 0
    jne .badgeheld
    call redraw
    jmp .consumed
.badgeheld:
    cmp edi, 7
    je .badgepaint
    jmp .passthrough
.badgepaint:call redraw
    jmp .consumed
.released:
    movzx eax, byte [c_press]
    mov byte [c_press], 0
    test byte [c_oldbtn], 1
    jz .wheel
    cmp eax, edi
    jne .wheel
    cmp edi, 1
    je .file
    cmp edi, 2
    je .help
    cmp edi, 3
    je .minimize
    cmp edi, 11                        ; title X uses the normal close confirmation
    je .ask
    cmp edi, 4
    je .ask
    cmp edi, 5
    je .ok
    cmp edi, 6
    je .cancel
    cmp edi, 7
    je .restore
.wheel:
    cmp byte [com_paused], 0
    jne .passthrough
    cmp byte [c_dialog], 0
    jne .consumed
    cmp byte [g_video], 0x13
    je .consumed
    test ebx, ebx
    jz .consumed
    mov eax, [c_top]
    sub eax, ebx
    call c_settop
    jmp .paint
.dialogstart:
    mov byte [c_drag], 10
    mov byte [c_press], 0
    cmp byte [c_menu], 0
    je .nomenu
    mov byte [c_menu], 0
    call redraw
.nomenu:
    mov eax, [m_x]
    sub eax, [c_dialog_x]
    mov [c_anchor_x], eax
    mov eax, [m_y]
    sub eax, [c_dialog_y]
    mov [c_anchor_y], eax
    mov eax, [c_dialog_x]
    mov [c_outline_x], eax
    mov ebx, [c_dialog_y]
    mov [c_outline_y], ebx
    call frame_begin
    call com_dialog_outline
    mov byte [c_outline_on], 1
    call frame_end
    jmp .consumed
.dialogmove:
    test ebp, 1
    jz .dialogend
    mov eax, [m_x]
    sub eax, [c_anchor_x]
    xor edx, edx
    cmp eax, edx
    cmovl eax, edx
    mov edx, 408
    cmp eax, edx
    cmovg eax, edx
    and eax, -8
    mov esi, eax
    mov eax, [m_y]
    sub eax, [c_anchor_y]
    xor edx, edx
    cmp eax, edx
    cmovl eax, edx
    mov edx, 376
    cmp eax, edx
    cmovg eax, edx
    and eax, -2
    mov edx, eax
    cmp esi, [c_outline_x]
    jne .outlineposition
    cmp edx, [c_outline_y]
    je .consumed
.outlineposition:
    call frame_begin
    call c_outline_clear
    mov [c_outline_x], esi
    mov [c_outline_y], edx
    mov eax, esi
    mov ebx, edx
    call com_dialog_outline
    mov byte [c_outline_on], 1
    call frame_end
    jmp .consumed
.dialogend:
    call frame_begin
    call c_outline_clear
    mov byte [c_drag], 0
    mov eax, [c_outline_x]
    mov [c_dialog_x], eax
    mov eax, [c_outline_y]
    mov [c_dialog_y], eax
    call redraw
    call frame_end
    call c_hit
    cmp al, 10
    jne .releasecursor
    xor eax, eax
.releasecursor:
    test al, al
    setnz al
    call com_cursor
    jmp .consumed
.drag:
    cmp byte [c_drag], 10
    je .dialogmove
    mov al, 1
    call com_cursor
    test ebp, 1
    jz .enddrag
    cmp byte [c_drag], 8
    jne .horizontal
    mov eax, [m_y]
    sub eax, [c_drag_origin]
    imul eax, 11
    cdq
    mov ecx, 194
    idiv ecx
    add eax, [c_drag_value]
    call c_settop
    jmp .paint
.horizontal:
    mov eax, [m_x]
    sub eax, [c_drag_origin]
    imul eax, 32
    cdq
    mov ecx, 308
    idiv ecx
    add eax, [c_drag_value]
    test eax, eax
    jns .leftpositive
    xor eax, eax
.leftpositive:
    cmp eax, 32
    jbe .leftbound
    mov eax, 32
.leftbound:mov [c_left], eax
    jmp .paint
.enddrag:mov byte [c_drag], 0
    jmp .paint
.file:xor byte [c_menu], 1
    mov byte [c_help], 0
    jmp .paint
.help:xor byte [c_help], 1
    mov byte [c_menu], 0
    jmp .paint
.ask:mov byte [c_dialog], 1
    call c_speaker_sync
    mov byte [c_menu], 0
    jmp .paint
.ok:call c_finish
    jmp .consumed
.cancel:
    cmp byte [c_dialog], 1
    jne .ok
    mov byte [c_dialog], 0
    call c_speaker_sync
    mov byte [c_menu], 0
    jmp .paint
.minimize:
    mov byte [com_paused], 1
    call c_speaker_sync
    mov eax, [c_context]
    call com_host_show
    jmp .paint
.restore:
    mov byte [g_hostvalid], 0
    mov byte [com_paused], 0
    call c_speaker_sync
    call com_host_hide
    jmp .paint
.paint:call redraw
.consumed:
    mov [c_last_hit], edi
    mov eax, ebp
    mov [c_oldbtn], al
    popad
    stc
    ret
.passthrough:
    mov eax, ebp
    mov [c_oldbtn], al
    popad
    clc
    ret
c_settop:
    test eax, eax
    jns .pos
    xor eax, eax
.pos:cmp eax, 11
    jbe .bound
    mov eax, 11
.bound:mov [c_top], eax
    ret

; Hit rectangles match draw coordinates. Modal background consumes all clicks.
c_hit:
    mov eax, [m_x]
    mov ebx, [m_y]
    cmp byte [com_paused], 0
    je .visible
    cmp eax, 480
    jb .none
    cmp eax, 792
    jae .none
    cmp ebx, 558
    jb .none
    cmp ebx, 594
    jae .none
    mov al, 7
    ret
.visible:
    cmp byte [c_dialog], 0
    je .surface
    sub eax, [c_dialog_x]
    add eax, 208
    sub ebx, [c_dialog_y]
    add ebx, 192
    cmp ebx, 192
    jb .none
    cmp ebx, 230
    jae .modalbody
    cmp eax, 208
    jb .none
    cmp eax, 592
    jae .none
    mov al, 10
    ret
.modalbody:
    cmp ebx, 360
    jb .dialogfile
    cmp ebx, 394
    jae .none
    cmp eax, 424
    jb .cancel
    cmp eax, 568
    jae .none
    mov al, 5
    ret
.cancel:
    cmp byte [c_dialog], 1
    jne .none
    cmp eax, 232
    jb .none
    cmp eax, 392
    jae .none
    mov al, 6
    ret
.dialogfile:
    cmp ebx, 236
    jb .none
    cmp ebx, 270
    jae .dialogexit
    cmp eax, 212
    jb .none
    cmp eax, 292
    jae .none
    mov al, 1
    ret
.dialogexit:
    cmp byte [c_menu], 0
    je .none
    cmp ebx, 276
    jb .none
    cmp ebx, 316
    jae .none
    cmp eax, 212
    jb .none
    cmp eax, 444
    jae .none
    mov al, 6
    ret
.surface:
    cmp ebx, 38
    jae .toolbar
    add eax,800
    sub eax,[VID_SW]
    cmp ebx,8
    jb .none
    cmp ebx,30
    jae .none
    cmp eax, 736
    jb .none
    cmp eax, 760
    jb .title_min
    cmp eax, 764
    jb .none
    cmp eax, 788
    jae .none
    mov al, 11
    ret
.title_min:
    mov al, 3
    ret
.toolbar:
    cmp ebx, 42
    jb .none
    cmp ebx, 76
    jae .menu
    cmp eax, 8
    jb .none
    cmp eax, 88
    jb .file
    cmp eax, 92
    jb .none
    cmp eax, 204
    jae .none
    cmp byte [ui_ru], 0
    jne .help
    cmp eax, 172
    jae .none
.help:mov al, 2
    ret
.file:mov al, 1
    ret
.menu:
    cmp byte [c_menu], 0
    je .scroll
    cmp ebx, 82
    jb .none
    cmp ebx, 124
    jae .scroll
    cmp eax, 8
    jb .none
    cmp eax, 240
    jae .none
    mov al, 4
    ret
.scroll:
    cmp byte [g_video], 0x13
    je .none
    cmp ebx, 88
    jb .none
    cmp ebx, 536
    jae .hscroll
    cmp eax, 780
    jb .none
    cmp eax, 796
    jae .none
    mov al, 8
    ret
.hscroll:
    cmp ebx, 544
    jb .none
    cmp ebx, 560
    jae .none
    cmp eax, 8
    jb .none
    cmp eax, 776
    jae .none
    mov al, 9
    ret
.none:xor eax, eax
    ret

; Native button helper: EDI is the internal hit ID, separate from global IDs.
c_button:
    pushad
    cmp byte [c_dialog], 0
    je .interactive
    cmp byte [c_modal_layer], 0
    je .plain
.interactive:
    cmp byte [esp], 1
    jne .helpselected
    cmp byte [c_menu], 0
    jne .selected
.helpselected:
    cmp byte [esp], 2
    jne .hover
    cmp byte [c_help], 0
    jne .selected
.hover:
    call c_hit
    cmp al, [esp]
    jne .plain
    cmp al, [c_press]
    jne .plain
    mov dword [esp], 1
    jmp .draw
.selected:mov dword [esp], 1
    jmp .draw
.plain:mov dword [esp], 0
.draw:popad
    jmp wbtn

c_draw:
    pushad
    mov byte [c_modal_layer], 0
    call mclip_off
    mov dword [cw_x], 0
    mov dword [cw_y], 0
    RECT 0,0,800,600,C_WHITE
    RECT 0,38,800,2,C_BLACK
    RECT 0,78,800,2,C_BLACK
    mov eax, 0
    mov ebx, 2
    mov edx,[VID_SW]
    mov esi, c_title
    call sys_modal_center
    mov eax, 8
    mov ebx, 42
    mov ecx, 80
    mov edx, 34
    mov esi, c_file
    mov edi, 1
    call c_button
    mov eax, 92
    call hp_bw
    mov esi, c_helptext
    mov edi, 2
    call c_button
    pushad
    call c_hit
    xor edi, edi
    cmp al, 3
    jne .minusstate
    cmp byte [c_press], 3
    jne .minusstate
    inc edi
.minusstate:
    mov eax,[VID_SW]
    sub eax,64
    mov ebx, 8
    call mbtn
    call c_hit
    xor edi, edi
    cmp al, 11
    jne .closestate
    cmp byte [c_press], 11
    jne .closestate
    inc edi
.closestate:
    mov eax,[VID_SW]
    sub eax,36
    mov ebx, 8
    call xbtn
    popad
    cmp byte [g_video], 0x13
    jne .text
    cmp byte [g_hostvalid], 0
    jne .palette_ready
    call c_host_palette
    mov byte [g_hostvalid], 1
    mov byte [g_pdirty], 1
.palette_ready:
    mov byte [g_force], 1
    call c_graphics_draw
    jmp .menus
.text:
    ; Guest text must not pass through the host's UI translation dictionary.
    mov al, [ui_ru]
    push eax
    mov byte [ui_ru], 0
    xor ebp, ebp
.row:
    mov eax, ebp
    add eax, [c_top]
    imul eax, 80
    add eax, [c_left]
    lea esi, [COM_SCREEN+eax]
    mov edi, c_text
    mov ecx, 48
    rep movsb
    mov byte [edi], 0
    mov dword [t_x], 8
    mov eax, ebp
    shl eax, 5
    add eax, 88
    mov [t_y], eax
    mov dword [r_c], C_BLACK
    mov esi, c_text
    call draw_big
    inc ebp
    cmp ebp, 14
    jb .row
    pop eax
    mov [ui_ru], al
    mov eax, 780
    mov ebx, 88
    mov ecx, 448
    xor edx, edx
    mov esi, 14
    mov edi, 25
    mov ebp, [c_top]
    call sbar
    mov eax, 8
    mov ebx, 544
    mov ecx, 768
    mov edx, 1
    mov esi, 48
    mov edi, 80
    mov ebp, [c_left]
    call sbar
.menus:
    cmp byte [c_menu], 0
    je .help
    cmp byte [c_dialog], 0
    jne .help
    mov eax, 8
    mov ebx, 82
    mov ecx, 232
    mov edx, 42
    mov esi, c_empty
    mov edi, 4
    call c_button
    mov dword [r_c], C_BLACK
    call c_hit
    cmp al, 4
    jne .exitlabel
    cmp byte [c_press], 4
    jne .exitlabel
    mov dword [r_c], C_WHITE
.exitlabel:
    mov dword [t_x], 16
    mov dword [t_y], 87
    mov esi, c_exit
    call draw_big
    mov dword [t_x], 136
    mov esi, c_exitkey
    call draw_big
.help:
    cmp byte [c_help], 0
    je .dialog
    RECT 92,82,640,142,C_BLACK
    RECT 94,84,636,138,C_WHITE
    call com_help_text
    mov dword [t_y], 92
    mov ebp, 3
.helpline:
    mov dword [t_x], 108
    mov dword [r_c], C_BLACK
    call draw_big
    call strlen
    lea esi, [esi+ecx+1]
    add dword [t_y], 34
    dec ebp
    jnz .helpline
.dialog:
    cmp byte [c_dialog], 0
    je .done
    call comx_dialog_draw
.done:popad
    ret
c_badge:
    cmp byte [com_active], 0
    je .r
    cmp byte [com_paused], 0
    je .r
    pushad
    push dword [cw_x]
    push dword [cw_y]
    push dword [clp_x0]
    push dword [clp_y0]
    push dword [clp_x1]
    push dword [clp_y1]
    call mclip_off
    mov dword [cw_x], 0
    mov dword [cw_y], 0
    mov eax, 480
    mov ebx, 558
    mov ecx, 312
    mov edx, 36
    mov esi, c_name
    mov edi, 7
    call c_button
    pop dword [clp_y1]
    pop dword [clp_x1]
    pop dword [clp_y0]
    pop dword [clp_x0]
    pop dword [cw_y]
    pop dword [cw_x]
    popad
.r:ret

c_file db 'File',0
c_helptext db 'Help',0
c_minus db '-',0
c_empty db 0
c_exit db 'Exit',0
c_exitkey db 'Ctrl+E',0
c_system db 'System',0
c_question db 'Close this program?',0
c_unsupported db 'Unsupported DOS code.',0
c_invalid db 'Cannot load COM file.',0
c_cancel db 'Cancel',0
c_ok db 'OK',0
%include "src/apps/doscom/interpreter.asm"
%include "src/apps/doscom/graphics.asm"
times COM_BYTES-($-$$) db 0
