; FloCalendar.sys — самостоятельный исполняемый модуль, загружается с pm.img в 0x54000.
; Функции вызываются ядром через таблицу переходов, общие API — через kapilist.inc.
section .text start=0 vstart=0x54000 align=1
bits 32

C_BLACK equ 0
C_BLUE  equ 1
C_DBLUE equ 2
C_GRAY  equ 7
C_GRAY2 equ 8
C_WHITE equ 15
VGA     equ 0xA0000
CAL_W   equ 424
CAL_H   equ 376

%include "src/include/kvars.inc"
%include "src/include/macros.inc"
%assign KI 0
%macro KAPI 1
%1 equ KJ + 5 * KI
%assign KI KI + 1
%endmacro
%include "src/include/kapilist.inc"

db "FSYS"
dd MODSIZE
 times 0x10 - ($ - $$) db 0
; Таблица точек входа: каждая запись — near jmp (5 байт).
    jmp near cal_open
    jmp near cal_exit
    jmp near cal_draw
    jmp near cal_hit
    jmp near cal_press
    jmp near cal_is_minimized
 times 0x100 - ($ - $$) db 0
; Переменные размещены по постоянным адресам: ядро читает d2_cal и cal_x.
%include "src/apps/flocalendar/calendar_data.asm"
 times 0x400 - ($ - $$) db 0
%include "src/apps/flocalendar/calendar_body.asm"

; Read-only state query; internal data offsets remain private.
cal_is_minimized:
    movzx eax, byte [cal_min]
    ret

; First 4200 dictionary bytes, after calendar code and before its fixed end.
times 0xF00 - ($ - $$) db 0
%assign RU_FIRST 0
%assign RU_COUNT 4200
%include "src/include/ru_storage.inc"

MODSIZE equ 16
 times MODSIZE * 512 - ($ - $$) db 0
; Последний модуль в pm.img. Календарь обязан начинаться на LBA 437.
; Предыдущие модули: boot 1, kernel 256, calc 8, text 16, paint 32,
; files 48, boil 12, itge 64. До текущего модуля всего 437 секторов.
%include "src/include/hibernate_layout.inc"
; Keep FSM3 on the first 64 MiB and provision the hibernation area.
CAL_OFFSET equ 437 * 512
%include "src/apps/doscom/doscom.asm"
%include "src/filesystems/fat12/fat12.asm"
%include "src/apps/doscom/compat.asm"
section .tail start=38400 align=1
times HB_VOLUME_BYTES - CAL_OFFSET - (512-437)*512 db 0
dd HB_LAYOUT_MAGIC
times HB_DISK_BYTES - HB_VOLUME_BYTES - 4 db 0

section .view start=(HB_DISK_BYTES-CAL_OFFSET) vstart=VIDUI_BASE align=1
%include "src/kernel/display_manager.asm"
times VIDUI_BYTES-($-$$) db 0
