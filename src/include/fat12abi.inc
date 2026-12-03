%ifndef FLOPPY_FAT12_ABI
%define FLOPPY_FAT12_ABI
F12_CODE equ 0x940000
F12_BYTES equ 29*512
F12_STATE equ 0x945000
F12_FAT equ 0x946000
F12_BOOT equ 0x94A000
F12_SECTOR equ 0x94A200
F12_MAP equ 0x94B000
F12_CAT equ 0x950000
fat12_mount equ F12_CODE+0x10
fat12_snapshot equ F12_CODE+0x15
fat12_find equ F12_CODE+0x1A
fat12_open equ F12_CODE+0x1F
fat12_next equ F12_CODE+0x24
fat12_read equ F12_CODE+0x29
fat12_record equ F12_CODE+0x2E
f12_known equ F12_STATE
f12_ready equ F12_STATE+1
f12_stream equ F12_STATE+2
f12_drive equ F12_STATE+3
f12_count equ F12_STATE+4
f12_clusters equ F12_STATE+8
f12_free equ F12_STATE+12
f12_left equ F12_STATE+16
f12_stream_drive equ F12_STATE+20
%endif
