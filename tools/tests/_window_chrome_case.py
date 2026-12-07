from pathlib import Path
import sys
sys.argv.append('--resume')
from _window_env import *
sym.update(symbols('paintsys.lst',0x38000))
sym.update({'d2_text':0x34100,'d2_paint':0x38100,'pa_drag':0x38101})
def geom(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    for c in 'keep':key(c)
    d=Debug();model=b'keep'+bytes(45)+(b'X'*48+b'\0')*29+bytes(49*70)
    for i in range(0,len(model),512):d.write(0x180000+i,model[i:i+512])
    d.call('redraw');d.resume()
    click(748,18);d=Debug();assert d.get('aw_mode')==4;d.resume()
    x,y,w,h=geom(2)
    move(x+w-48,y+18);down();move(x+200,y+100);up()
    assert readstate('aw_mode')==4,'Release outside must cancel maximize'
    move(x+200,y+18);down();move(x+220,y+30);key('esc');up();assert geom(2)==(x,y,w,h)
    move(x+200,y+18);down();move(x+240,y+40);up()
    x2,y2,w2,h2=geom(2);assert (x2,y2)!=(x,y)
    move(x2+w-12,y2+300);down();move(790,590)
    assert readstate('cu_kind',1)==1;up()
    d=Debug();assert int.from_bytes(d.read(sym['aw_pany']+8,4),'little')>0;assert d.read(0x180000,5)==b'keep\0';d.resume()
    move(x2+w-80,y2+h-12);down();move(790,590);up()
    d=Debug();assert d.read(sym['aw_panx']+8,4)[0]>0;assert d.get('aw_ctx',1)==0;d.resume()
    shot('text-dragged-and-scrolled')
    key('ctrl-e');d=Debug();assert d.get('sv_who',1)==4;d.resume();shot('system-save-question-over-window')
    key('esc');d=Debug();assert d.get('sv_who',1)==0;assert d.read(0x180000,5)==b'keep\0';d.call('paint_open');d.call('aw_toggle');d.call('redraw')
    assert d.get('aw_mode')&12==12
    d.put('aw_valid',0);d.call('render_reset');d.call('redraw')
    assert d.get('aw_valid')&12==12
    assert d.read(0x180000,5)==b'keep\0';d.resume();shot('rebuilt-window-caches')
    px,py,pw,ph=geom(3)
    move(px+202,py+202);down();move(790,100)
    d=Debug();assert d.get('d2_paint',1)==1 and d.get('d2_text',1)==0;assert d.get('aw_scroll',1)==0;d.resume();up()
    d=Debug();assert d.get('pa_drag',1)==0;assert d.read(0x180000,5)==b'keep\0';d.resume()
    print('PASS square cancellation, outline drag/Esc, two scrollbars and captured hand, unsaved question and rebuilt hidden window caches',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
