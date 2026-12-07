import sys
sys.argv.append('--resume')
from _window_env import *
sym.update(symbols('paintsys.lst',0x38000))
sym.update({'d2_text':0x34100,'d2_paint':0x38100,'t_menu':0x34101})
def getgeom(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
def bars(i):
    d=Debug();b=d.read(sym['aw_bar']+i,1)[0];d.resume();return b
try:
    time.sleep(4);key('ret',12)
    d=Debug();d.put('ui_ru',0,1);d.call('text_open');d.resume()
    click(748,18);x,y,w,h=getgeom(2)
    assert (w,h)==(640,480),(x,y,w,h)
    assert bars(2)==0,('Empty editor bars',bars(2))
    shot('empty-text-no-bars')
    move(x+w-10,y+h-10);assert readstate('cu_kind',1)==11
    down();move(x+520-10,y+360-10);up()
    assert getgeom(2)==(x,y,520,360),getgeom(2)
    assert bars(2)==0
    shot('text-resized-520x360')
    move(x+510,y+350);down();move(x+600,y+430);key('esc');up()
    assert getgeom(2)==(x,y,520,360)
    model=b''.join((b'X'*48+b'\0') for _ in range(30))+bytes(49*70)
    d=Debug()
    for i in range(0,len(model),512):d.write(0x180000+i,model[i:i+512])
    d.call('redraw');d.resume()
    assert bars(2)==3,('Missing bars on overflow',bars(2))
    shot('text-overflow-native-bars')
    move(x+510,y+100);down();move(795,595)
    assert readstate('cu_kind',1)==1;up()
    d=Debug();assert d.read(sym['aw_pany']+8,4)!=bytes(4);d.resume()
    move(x+200,y+350);down();move(795,595);up()
    d=Debug();assert d.read(sym['aw_panx']+8,4)!=bytes(4)
    assert d.read(0x180000,4900)==model
    # Clearing content removes bars and resets offsets that are no longer valid.
    d.call('text_blank');d.call('redraw');d.resume()
    shot('cleared-text')
    assert bars(2)==0
    d=Debug();assert d.read(sym['aw_panx']+8,4)==bytes(4);assert d.read(sym['aw_pany']+8,4)==bytes(4);d.resume()
    move(x+510,y+350);down();move(790,590);up()
    x,y,w,h=getgeom(2);assert w>640 and h>480,(x,y,w,h)
    click(x+w-48,y+18);assert readstate('aw_mode')&4==0
    click(748,18);assert getgeom(2)==(x,y,w,h)
    d=Debug();d.call('paint_open');d.call('aw_toggle');d.call('redraw');d.resume()
    x,y,w,h=getgeom(3);assert bars(3)==3
    move(x+w-10,y+h-10);down();move(x+550-10,y+400-10);up()
    assert getgeom(3)==(x,y,550,400)
    shot('paint-native-bars-and-resize-square')
    print('PASS 640x480 default; no bars for fitting text; native bars on overflow; captured thumb; resize smaller/larger, Escape, maximize/restore and document preservation',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
