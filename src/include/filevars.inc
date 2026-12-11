; Состояние FloFile.sys, которое видит ядро: лежит в модуле по постоянным адресам
FJ        equ 0x42010                   ; таблица переходов модуля
FV        equ 0x42100                   ; переменные модуля
d2_files  equ FV + 0
d2_err    equ FV + 1
d2_nm     equ FV + 2
fl_cnt    equ FV + 3
fl_scr    equ FV + 4
fl_sbo    equ FV + 8

fx_count equ FV+12
fx_scroll equ FV+16
fx_visible equ FV+20
fx_mode equ FV+24
fx_sbo equ FV+28
fx_list_y equ FV+32
fx_list_h equ FV+36
fx_step equ FV+40

fx_modal equ FV+44

fx_drag equ FV+48 ; shared idle-motion guard, append-only module header

fl_view equ FV+49 ; same native card/list view flag used for compact Back

fx_menu equ FV+50
d2_fmenu equ FV+51
fx_menu_h equ FV+52

fx_shift equ FV+56 ; keyboard modifier snapshot for the search editor
