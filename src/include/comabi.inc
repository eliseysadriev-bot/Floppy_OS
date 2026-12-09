%ifndef FLOPPY_COM_ABI
%define FLOPPY_COM_ABI
; Reserved boot-extension sectors 453..479, before CMAN at sector 480.
COM_CODE equ 0x900000
COM_BYTES equ 27 * 512
COM_STATE equ 0x904000
COM_MEMORY equ 0x910000
COM_SCREEN equ 0x905000
COM_VRAM equ 0x920000
COM_PALETTE equ 0x930000
COM_MAP equ 0x930300
COM_GLINE equ 0x930400
COM_HOST_DAC equ 0x930A00
COM_HOST16 equ 0x930D00
COM_EXTRA equ 0x960000
COM_FONT equ 0x971000
COMX_CODE equ 0x941000
comx_init equ COMX_CODE+0x10
comx_tick equ COMX_CODE+0x15
comx_key equ COMX_CODE+0x1A
comx_imul equ COMX_CODE+0x1F
comx_farload equ COMX_CODE+0x24
comx_pushall equ COMX_CODE+0x29
comx_popall equ COMX_CODE+0x2E
comx_iret equ COMX_CODE+0x33
comx_dos equ COMX_CODE+0x38
comx_block equ COMX_CODE+0x3D
comx_dialog_draw equ COMX_CODE+0x42
comx_speaker equ COMX_CODE+0x47
com_yield equ COM_STATE+0x1C0
COM_PREVIOUS equ 0x980000
COM_SURFACE equ 0x1F00000
com_active equ COM_STATE
com_paused equ COM_STATE+1
com_open equ COM_CODE+0x10
com_tick equ COM_CODE+0x15
com_key equ COM_CODE+0x1A
com_mouse equ COM_CODE+0x1F
com_draw equ COM_CODE+0x24
com_badge equ COM_CODE+0x29

%endif
