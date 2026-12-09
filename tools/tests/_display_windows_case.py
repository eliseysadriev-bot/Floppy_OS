from _display_env import *
sym.update(symbols('paintsys.lst',0x38000));sym.update({'d2_text':0x34100,'d2_paint':0x38100})
def geom(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
try:
    time.sleep(8);key('ret',8)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    for c in 'retained':key(c)
    click(972,18);x,y,w,h=geom(2)
    move(x+118,y+58);assert readstate('cu_kind',1)==1
    move(x+w-10,y+h-10);assert readstate('cu_kind',1)==3
    down();move(x+550,y+390);up();x,y,w,h=geom(2);assert (w,h)==(560,400),(w,h)
    move(x+200,y+18);down();move(x+500,y+42);up();nx,ny,w,h=geom(2);assert (nx,ny)==(x+300,y+24)
    x,y=nx,ny
    move(x+w-48,y+18);down();move(x+200,y+110);up();assert readstate('aw_mode')&4
    d=Debug();assert d.read(0x1000000,8)==b'retained';d.call('text_pack');assert d.read(0x400000,8)==b'retained';d.resume()
    key('ctrl-e',.8);assert readstate('sv_who',1)==4;key('esc',.8);assert readstate('sv_who',1)==0
    d=Debug();d.call('paint_open');d.resume();click(972,18)
    d=Debug();assert d.get('aw_mode')&12==12;d.resume();shot('windows-stacked-text-paint')
    px,py,pw,ph=geom(3)
    # The moved Text title is exposed below Paint and must raise the editor.
    click(x+400,y+18)
    d=Debug();assert d.call('fz_active')[0]==11;assert d.read(0x1000000,8)==b'retained';d.resume();shot('text-raised-at-1024')
    click(x+w-48,y+18);assert readstate('aw_mode')&4==0
    click(972,18);assert geom(2)==(x,y,w,h)
    d=Debug();assert d.get('aw_ctx',1)==0;assert d.get('frame_depth',1)==0;d.resume()
    print('PASS 1024 window Help/grip cursor, resize, title drag, outside-release cancellation, text serialization, modal cancel, stacking and restore',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
