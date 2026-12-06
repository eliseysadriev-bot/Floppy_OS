; Scan helpers perform no drawing/filesystem operations in IRQ context.
; AH=0 left Ctrl, AH=1 right Ctrl; AL retains the make/break code.
kbd_ctrl_update:
    movzx ebx, ah
    test al, 0x80
    setz byte [kbd_controls+ebx]
    mov bl, [kbd_controls]
    or bl, [kbd_controls+1]
    mov [ctrl], bl
    ret

; AL=Tab scan code. CF=1 consumed; CF=0 ordinary Tab.
kbd_layout_tab:
    test al, 0x80
    jnz .released
    cmp byte [kbd_tab_down], 0
    jne .held
    mov byte [kbd_tab_down], 1
    cmp byte [ctrl], 0
    je .ordinary
    xor byte [kb_ru], 1
    mov byte [kbd_layout_dirty], 1
    stc
    ret
.held:
    cmp byte [ctrl], 0
    je .ordinary
    stc
    ret
.released:
    mov byte [kbd_tab_down], 0
    stc
    ret
.ordinary:
    clc
    ret

; Update the indicator from the event loop, not from an IRQ.
kbd_layout_refresh:
    cmp byte [kbd_layout_dirty], 0
    je .done
    cmp byte [fs3_alert_active], 0
    jne .done
    mov byte [kbd_layout_dirty], 0
    pushad
    call cursor_hide
    call redraw
    call cursor_show
    popad
.done:
    ret
kbd_controls db 0,0
kbd_tab_down db 0
kbd_layout_dirty db 0
