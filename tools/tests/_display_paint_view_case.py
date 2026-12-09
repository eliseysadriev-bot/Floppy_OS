from _display_env import *
sym.update(symbols('paintsys.lst',0x38000));sym['pa_size']=0x38103
try:
    time.sleep(8);key('ret',8)
    d=Debug();d.put('ui_ru',0,1);d.call('paint_open');d.put('pa_w',904);d.put('pa_h',668);d.put('pa_cc',0x01ffffff);d.call('pa_rectc',eax=0,ebx=0,ecx=904,edx=668);d.call('redraw')
    vw=d.get('pa_view_w');vh=d.get('pa_view_h');assert vw<904 and vh<668,(vw,vh)
    assert d.get('pa_bar_flags')==3;d.resume();shot('paint-large-image-small-screen')
    move(108+vw+10,190);assert readstate('cu_kind',1)==1
    down();move(108+vw+10,390);assert readstate('cu_kind',1)==1;up()
    d=Debug();assert d.get('pa_pan_y')>0;d.put('pa_pan_x',100);d.put('pa_pan_y',80);d.put('pa_col',0x01123456);d.put('pa_size',1,1);d.call('redraw');d.resume()
    click(128,110)
    d=Debug();assert d.read(0x2400000+(100*904+120)*4,4)==struct.pack('<I',0x01123456)
    d.call('paint_wheel',eax=3);assert d.get('pa_pan_y')==128
    d.call('pa_pack');assert d.read(0x400000,16)==b'PCF2'+struct.pack('<III',904,668,24)
    d.resume();shot('paint-panned-small-screen')
    print('PASS large PCF2 viewport, native bars, captured hand, panned mouse drawing and wheel',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
