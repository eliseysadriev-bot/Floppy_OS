%include "src/include/comabi.inc"
; Постоянные адреса ядра
KJ       equ 0x10010                    ; таблица переходов ядра
KBSS     equ 0x60000                    ; буферы ядра вне образа (свободная память), при старте обнуляются
KBSS_N   equ 0x1400
BOOT_EXT_KB equ 0x504                 ; BIOS extended memory above 1 MiB, 0 if unavailable
BOOT_RAM_KB equ 0x508                 ; approximate BIOS RAM size, in KiB
BOOT_RAM_TAG equ 0x50C
BOOT_RAM_VALID equ 0xB801
KV       equ 0x10200                    ; переменные ядра
t2_buf   equ 0x180000
clip_buf equ 0x190000
DATA_BUF equ 0x400000                   ; содержимое файла (до 256 КБ), выше 1 МБ
RUFONT   equ 0x4E000                    ; русский шрифт в конце модуля itge

EDITOR_COLOR_COUNT equ 16
EDITOR_SWATCH_FIRST equ 100

%include "src/include/fat12abi.inc"

%include "src/include/videoabi.inc"
