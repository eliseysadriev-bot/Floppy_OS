"""Drag the actual brush-size control in both display modes."""
import sys
sys.argv.append('--resume')
from _window_env import *
sym.update(symbols('paintsys.lst',0x38000))
sym.update({'pa_size':0x38103})
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.call('paint_open');d.resume()
    move(10,290);down();move(78,290);assert readstate('pa_size',1)>=28;up()
    move(78,290);down();move(8,290);up();assert readstate('pa_size',1)==1
    click(748,18);d=Debug();x,y,w,h=struct.unpack('<4I',d.read(sym['aw_rect']+48,16));d.resume()
    for repeat in range(3):
        move(x+12,y+258);down();move(x+80,y+258);assert readstate('pa_size',1)>=28;up()
        move(x+80,y+258);down();move(x+10,y+258);up();assert readstate('pa_size',1)==1
    move(x+50,y+258);assert readstate('cu_kind',1)==1
    shot('native-brush-slider-no-added-frame')
    with Image.open(out/'native-brush-slider-no-added-frame.png') as im:
        assert im.convert('RGB').getpixel((x+89,y+246))==(255,255,255)
    print('PASS actual brush-size drag both directions, repeated in a window, hand hover and no extra outer frame',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
