; Входы модуля FloPaint.sys для ядра (адреса не меняются)
PAPI paint_open
PAPI paint_close
PAPI paint_draw
PAPI paint_hit
PAPI paint_key
PAPI paint_move
PAPI paint_press
PAPI paint_release
PAPI paint_open_named
PAPI pa_pack
PAPI pa_ckind
PAPI is_pcf
PAPI paint_save
PAPI paint_open_link

; ECX=size, DATA_BUF contains a white default PCF; existing canvas unchanged.
PAPI paint_blank_pcf

; Ordinary close route, including the unsaved-work question.
PAPI paint_exit

PAPI paint_wheel
