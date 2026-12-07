; Переменные itge.sys, которые видит ядро (лежат в модуле по постоянным адресам)
IJ        equ 0x48010                   ; таблица переходов модуля
IV        equ 0x48100                   ; переменные модуля
d2_itge   equ IV + 0                    ; 1 - itge открыта
it_drag   equ IV + 1                    ; 0 нет, 1 двигаем, 2 вращаем (ядро зовёт itge_move, пока кнопка мыши нажата)
it_shift  equ IV + 2                    ; Shift нажат (ядро кладёт перед нажатием мыши)
it_dsk    equ IV + 3                    ; диск файла (0xFF - файла ещё нет)
it_par    equ IV + 4                    ; папка файла
it_nm     equ IV + 16                   ; имя файла (16 байт)
it_cur    equ IV + 5                    ; какой курсор показывать, пока тянут картинку за угол

it_scroll equ IV+32
it_native_height equ IV+36
it_have equ IV+40
it_menu equ IV+41
it_cp equ IV+42

it_rm equ IV+43
it_rmx equ IV+44
it_rmy equ IV+48
it_rmn equ IV+52
