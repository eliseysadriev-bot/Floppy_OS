from pathlib import Path
import sys
sys.argv.append('--resume')
from _window_env import *
for name,addr in [('paintsys',0x38000),('itgesys',0x48000)]:sym.update(symbols(name+'.lst',addr))
sym.update({'d2_paint':0x38100,'pa_tool':0x38102,'d2_itge':0x48100})
def waitstate(n,value,size=1):
    limit=time.monotonic()+10
    while readstate(n,size)!=value:
        if time.monotonic()>limit:raise AssertionError((n,readstate(n,size),value))
        time.sleep(.1)
def geom(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
def square(i):
    x,y,w,h=geom(i);click(x+w-48,y+18)
try:
    time.sleep(4);key('ret',12)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    for ch in 'abc':key(ch,.12)
    assert readstate('aw_mode')==0
    click(748,18);waitstate('aw_mode',4,4)
    d=Debug();assert d.get('aw_ctx',1)==0;assert d.get('frame_depth',1)==0;assert d.read(0x180000,4)==b'abc\0';d.resume()
    shot('text-window')
    x,y,w,h=geom(2);click(x+2+40,y+2+100);key('z')
    d=Debug();assert d.read(0x180000,5)==b'abzc\0',d.read(0x180000,8);d.resume()
    key('ctrl-o');waitstate('d2_dlg',2)
    shot('text-open-over-window')
    click(readstate('qx0')+readstate('dlg_w')-20,readstate('qy0')+18);waitstate('d2_dlg',0)
    square(2);waitstate('aw_mode',0,4)
    d=Debug();assert d.read(0x180000,5)==b'abzc\0';d.call('paint_open');d.resume()
    click(748,18);waitstate('aw_mode',8,4)
    x,y,w,h=geom(3)
    d=Debug();d.put('pa_tool',0,1);d.put('pa_col',1,1);d.resume()
    click(x+2+200,y+2+200)
    d=Debug();assert d.read(0x200000+110*680+92,1)==b'\1';d.resume();shot('paint-window')
    square(3);waitstate('aw_mode',0,4)
    d=Debug();d.call('itge_open');d.resume();key('ctrl-n');click(230,150)
    for ch in 'hello':key(ch,.12)
    click(748,18);waitstate('aw_mode',32,4);shot('itge-window')
    d=Debug();assert d.read(0xA00000+0x60000,1)==b'h';d.resume()
    square(5);waitstate('aw_mode',0,4)
    d=Debug();d.call('files_open');d.resume()
    click(748,18);waitstate('aw_mode',2,4);shot('files-window')
    x,y,w,h=geom(1);click(x+32,y+60)
    waitstate('fx_menu',1)
    click(x+400,y+60)
    key('esc');waitstate('fx_menu',0)
    d=Debug();d.put('fl_disk',0,1);d.put('fl_view',1,1);d.put('fl_par',0,1);d.put('fl_dep',0,1);d.put('fl_fs3parent',0,2);d.call('files_list');d.call('redraw');d.resume()
    shot('file-back-in-window');click(x+w-50,y+60);waitstate('fl_view',0)
    click(x+w-76,y+18);waitstate('d2_files',0)
    d=Debug();assert d.get('aw_mode')&2;d.call('mn_restore',edx=7);d.resume();waitstate('d2_files',1)
    print('PASS all four app squares, document/pixel preservation, mapped mouse input, File menu, modal Open and minimize/restore',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
