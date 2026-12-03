%ifndef FLOPPY_COM_ABI
%define FLOPPY_COM_ABI
; Reserved boot-extension sectors 453..479, before CMAN at sector 480.
COM_CODE equ 0x900000
COM_BYTES equ 27 * 512
COM_STATE equ 0x904000
COM_MEMORY equ 0x910000
COM_SCREEN equ 0x905000
com_active equ COM_STATE
com_paused equ COM_STATE+1
com_open equ COM_CODE+0x10
com_tick equ COM_CODE+0x15
com_key equ COM_CODE+0x1A
com_mouse equ COM_CODE+0x1F
com_draw equ COM_CODE+0x24
com_badge equ COM_CODE+0x29

%endif
