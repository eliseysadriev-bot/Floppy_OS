from pathlib import Path
import sys
sys.argv.append('--resume')
from _window_env import *
sym.update({'d2_text':0x34100,'t2_top':0x34102})
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.call('text_open')
    model=b''.join((f'row {i:02}'.encode()+bytes(43)) for i in range(30))+bytes(49*70)
    assert len(model)==4900
    for i in range(0,len(model),512):d.write(0x180000+i,model[i:i+512])
    d.call('aw_toggle');d.call('redraw')
    pan=800-int.from_bytes(d.read(sym['aw_vw']+8,4),'little')
    d.write(sym['aw_panx']+8,pan.to_bytes(4,'little'));d.call('redraw')
    x,y,w,h=struct.unpack('<4I',d.read(sym['aw_rect']+32,16));thumb=88;d.resume()
    move(x+2+790-pan,y+2+thumb+10);down()
    assert readstate('sb_drag',1)==17 and readstate('sb_ctx',1)==2
    move(x+2+790-pan,420)
    assert readstate('cu_kind',1)==1;up()
    d=Debug();assert 0<d.get('t2_top',1)<=14;assert d.read(0x180000,4900)==model;d.resume();shot('native-text-scroll-in-window')
    print('PASS native FloText scrollbar uses window coordinates, keeps hand capture and preserves all document bytes',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
