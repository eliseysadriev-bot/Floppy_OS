org 0xE20000
bits 32
C_BLACK equ 0
C_WHITE equ 15
%include "src/include/kconst.inc"
%include "src/include/kvars.inc"
%assign KI 0
%macro KAPI 1
%1 equ KJ+5*KI
%assign KI KI+1
%endmacro
%include "src/include/kapilist.inc"
%include "src/kernel/display_manager.asm"
times VIDUI_BYTES-($-$$) db 0
