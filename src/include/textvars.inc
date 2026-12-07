; Состояние FloText.sys, которое видит ядро: лежит в модуле по постоянным адресам
TJ        equ 0x34010                   ; таблица переходов модуля
TV        equ 0x34100                   ; переменные модуля
d2_text   equ TV + 0
t_menu    equ TV + 1
t2_top    equ TV + 2
txl_mode  equ TV + 3
t2_sbo    equ TV + 4
txl_top   equ TV + 8
t2_fs3parent equ TV + 12
tx_note_len equ TV + 16
TX_NOTE_DATA equ 0x1AD000            ; saved RAM note, above the terminal buffers

t2_row equ TV+20
t2_col equ TV+21
