import sys
sys.argv.append('--resume')
from _window_env import *
sym.update({'d2_text':0x34100,'t2_top':0x34102})
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.call('text_open')
    model=b''.join((f'row {i:02}'.encode()+bytes(43)) for i in range(30))+bytes(49*70)
    for i in range(0,len(model),512):d.write(0x180000+i,model[i:i+512])
    d.call('aw_toggle');d.call('redraw')
    x,y,w,h=struct.unpack('<4I',d.read(sym['aw_rect']+32,16))
    assert d.read(sym['aw_bar']+2,1)==b'\1','Short lines must not create a horizontal scrollbar'
    d.resume();shot('text-list-at-start');move(x+150,y+150);cmd('mouse_move 0 0 -1');time.sleep(.3)
    d=Debug();assert d.get('t2_top',1)>0;assert d.read(0x180000,4900)==model;d.resume()
    move(x+w-10,y+180);down();move(790,590);assert readstate('cu_kind',1)==1;up()
    d=Debug();assert 0<d.get('t2_top',1)<30;assert d.read(0x180000,4900)==model;d.resume();shot('single-text-document-scrollbar')
    d=Debug();short=model[:5*49]+bytes(49*95)
    for i in range(0,len(short),512):d.write(0x180000+i,short[i:i+512])
    d.call('redraw');assert d.get('t2_top',1)==0;d.resume();shot('text-shortened-refit')
    with Image.open(out/'text-list-at-start.png') as a, Image.open(out/'text-shortened-refit.png') as b:
        box=(x+18,y+88,x+100,y+118)
        assert a.crop(box).tobytes()==b.crop(box).tobytes(),'First row must appear immediately after clamping'
    d=Debug()
    for i in range(20):fixture(d,f'entry{i:02}.txt',b'test\n')
    d.call('files_open');d.call('aw_toggle');d.put('fl_disk',0,1);d.put('fl_view',1,1);d.put('fl_par',0,1);d.put('fl_dep',0,1);d.put('fl_fs3parent',0,2);d.call('files_list');d.call('redraw')
    assert d.read(sym['aw_bar']+1,1)==b'\1';d.resume()
    move(300,220);cmd('mouse_move 0 0 -1');time.sleep(.2);cmd('mouse_move 0 0 -1');time.sleep(.4);assert readstate('fl_scr',1)>0
    shot('file-list-single-scrollbar')
    print('PASS one document scrollbar, no false horizontal bar, real mouse wheel, captured hand and unchanged text bytes',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
