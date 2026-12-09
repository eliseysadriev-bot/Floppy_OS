; Startup progress fills from the left and never decreases.
; No fixed startup delay: finish as soon as the next screen is ready.
BS_FRAME_TICKS equ 59659               ; ~50 ms between visible filling steps
BS_FILL_STEP equ 8                     ; deliberately discrete pixel increments
BS_BAR_WIDTH equ 328
BS_STAGE_WIDTH equ 41                 ; seven milestones, then ready

bs_start:
    pushad
    mov byte [bs_active], 1
    call cursor_hide
    mov dword [bs_phase], 0
    mov dword [bs_target], BS_STAGE_WIDTH
    mov dword [bs_elapsed], 0
    mov byte [bs_poll], 0
    mov byte [bs_complete], 0
    call bs_read_pit
    mov [bs_pit], ax
    call bs_draw
    popad
    ret

; Only the bar changes after the window's initial draw.
bs_progress:
    pushfd
    pushad
    cmp byte [bs_active], 0
    je .done
    ; A completed stage advances the floor. Disk polls gradually fill the
    ; next interval; the last pixel is reserved for bs_finish.
    mov eax, [bs_target]
    cmp eax, BS_BAR_WIDTH - 1
    jbe .floor
    mov eax, BS_BAR_WIDTH - 1
.floor:
    mov [bs_phase], eax
    add eax, BS_STAGE_WIDTH
    cmp eax, BS_BAR_WIDTH
    jbe .target
    mov eax, BS_BAR_WIDTH
.target:
    mov [bs_target], eax
    call bs_present
.done:
    popad
    popfd
    ret

bs_draw:
    call frame_begin
    pushad
    mov dword [r_fn], 0
    mov dword [cw_x], 0
    mov dword [cw_y],0
    mov eax,[VID_SW]
    sub eax,384
    shr eax,1
    mov [bs_x],eax
    mov eax,[VID_SH]
    sub eax,176
    shr eax,1
    mov [bs_y],eax
    RECT 0, 0, 800, 600, 3
    xor ebx, ebx
.stripe:
    lea eax, [ebx*4]
    mov [r_x], eax
    mov dword [r_y], 0
    mov dword [r_w], 2
    mov eax,[VID_DRAW_H]
    mov [r_h],eax
    mov dword [r_c], 4
    call fill_rect
    inc ebx
    mov eax,[VID_DRAW_W]
    shr eax,2
    cmp ebx,eax
    jb .stripe
    MODRECT bs_x,bs_y,6,6,384,176, C_BLACK
    MODRECT bs_x,bs_y,0,0,384,176, C_BLACK
    MODRECT bs_x,bs_y,2,2,380,172, C_WHITE
    MODRECT bs_x,bs_y,2,40,380,2, C_BLACK
    mov eax,[bs_x]
    add eax,144
    mov [t_x],eax
    mov eax,[bs_y]
    add eax,6
    mov [t_y],eax
    mov dword [r_c], C_BLACK
    mov esi, bs_title
    call draw_big
    mov eax,[bs_x]
    add eax,24
    mov [t_x],eax
    mov eax,[bs_y]
    add eax,58
    mov [t_y],eax
    mov dword [r_c], C_BLACK
    mov esi, bs_loading_text
    call draw_big
    MODRECT bs_x,bs_y,24,108,336,36, C_BLACK
    MODRECT bs_x,bs_y,26,110,332,32, C_WHITE
    call bs_bar_draw
    popad
    jmp frame_end

bs_bar_draw:
    pushad
    MODRECT bs_x,bs_y,28,112,BS_BAR_WIDTH,28, C_WHITE
    mov eax, [bs_phase]
    test eax, eax
    jz .done
    mov eax,[bs_x]
    add eax,28
    mov [r_x],eax
    mov eax,[bs_y]
    add eax,112
    mov [r_y],eax
    mov eax,[bs_phase]
    mov [r_w],eax
    mov dword [r_h],28
    mov dword [r_c], C_BLUE
    call fill_rect
.done:
    popad
    ret

bs_advance:
    mov eax, [bs_phase]
    add eax, BS_FILL_STEP
    cmp eax, [bs_target]
    jbe .bounded
    mov eax, [bs_target]
.bounded:
    cmp eax, BS_BAR_WIDTH
    jb .compare
    mov eax, BS_BAR_WIDTH - 1
.compare:
    cmp eax, [bs_phase]
    jbe .done
    mov [bs_phase], eax
    jmp bs_present
.done:
    ret

bs_present:
    call frame_begin
    call bs_bar_draw
    call paint_sync
    jmp frame_end

; Channel 0 is already running under BIOS; latching does not reprogram it.
; This also works before IDT/PIC setup and while interrupts are disabled.
bs_read_pit:
    xor al, al
    out 0x43, al
    in al, 0x40
    mov ah, al
    in al, 0x40
    xchg al, ah
    ret

; Preserve disk command registers and flags, including CF on return.
; Throttle port reads and repaint at most one small bar per sample.
bs_pump:
    pushfd
    pushad
    inc byte [bs_poll]
    and byte [bs_poll], 63
    jnz .done
    call bs_read_pit
    mov bx, [bs_pit]
    mov [bs_pit], ax
    sub bx, ax
    movzx ebx, bx
    add [bs_elapsed], ebx
    cmp dword [bs_elapsed], BS_FRAME_TICKS
    jb .done
    mov dword [bs_elapsed], 0
    call bs_advance
.done:
    popad
    popfd
    ret

bs_finish:
    pushad
    mov byte [bs_complete], 1
    mov dword [bs_phase], BS_BAR_WIDTH
    call frame_begin
    call bs_bar_draw
    call frame_end
    mov byte [bs_active], 0
    popad
    ret

bs_active db 0
bs_complete db 0
bs_poll db 0
bs_pit dw 0
bs_phase dd 0
bs_target dd BS_STAGE_WIDTH
bs_elapsed dd 0

; Separate shutdown screen: plain blue, About floppy in upper-right,
; large centered text, and the native clock cursor while timer is running.
; At 18.2 Hz, 28 IRQ ticks is at least 1.5 seconds.
bs_shutdown:
    pushad
    call cursor_hide                     ; remove previous cursor before repainting
    mov dword [r_fn], 0
    RECT 0, 0, 800, 600, C_BLUE

    ; The same 32x32 pixel matrix as the About logo, at native 2x scale.
    xor ebp, ebp
.logo_row:
    xor ebx, ebx
.logo_col:
    mov eax, ebp
    shl eax, 5
    add eax, ebx
    movzx edx, byte [ab_pic + eax]
    mov dword [r_c], C_BLACK
    cmp dl, 'B'
    jne .notblue
    mov dword [r_c], C_BLUE
.notblue:
    cmp dl, 'G'
    jne .notgray
    mov dword [r_c], C_GRAY
.notgray:
    cmp dl, 'W'
    jne .notwhite
    mov dword [r_c], C_WHITE
.notwhite:
    lea eax, [ebx * 2 + 720]
    mov [r_x], eax
    lea eax, [ebp * 2 + 16]
    mov [r_y], eax
    mov dword [r_w], 2
    mov dword [r_h], 2
    call fill_rect
    inc ebx
    cmp ebx, 32
    jb .logo_col
    inc ebp
    cmp ebp, 32
    jb .logo_row

    mov esi, bs_stop_text
    call strlen
    imul ecx,[VID_GLYPH_W]                           ; native draw_big font = 16 px/char
    mov eax, [VID_DRAW_W]
    sub eax, ecx
    shr eax, 1
    mov [t_x], eax
    mov dword [t_y], 285
    mov dword [r_c], C_WHITE
    mov esi, bs_stop_text
    call draw_big

    ; Existing clock cursor (cu_kind=4), use the mouse coordinates from IRQs.
    mov byte [cu_kind], 4
    mov byte [cu_busy], 1                ; enables cu_pump updates
    mov eax, [m_x]
    mov [cp_x], eax
    mov eax, [m_y]
    mov [cp_y], eax
    call cursor_show
    mov eax, [ticks]
    mov [bs_t0], eax
.wait:
    mov eax, [ticks]
    sub eax, [bs_t0]
    cmp eax, 28
    jae .done
    hlt
    call cu_pump
    jmp .wait
.done:
    call cursor_hide
    mov byte [cu_busy], 0
    popad
    ret

bs_t0 dd 0
bs_title db 'system',0
bs_loading_text db 'loading...',0
bs_stop_text db 'Shutting down...',0

bs_x dd 208
bs_y dd 212
