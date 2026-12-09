from _display_env import *
for n,a in [('paintsys',0x38000),('itgesys',0x48000),('calcsys',0x30000),('calendarsys',0x54000),('boilsys',0x3c000)]:sym.update(symbols(n+'.lst',a))
sym.update({'d2_paint':0x38100,'pa_tool':0x38102,'d2_itge':0x48100})
def geometry(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    for c in 'hello':key(c)
    d=Debug();assert d.read(0x1000000,5)==b'hello';assert d.get('txl_columns')==62,d.get('txl_columns');d.resume();shot('display-text-full')
    click(972,18)
    d=Debug();assert d.get('aw_mode')&4;assert d.get('aw_ctx',1)==0;assert d.get('frame_depth',1)==0;d.resume();shot('display-text-window')
    x,y,w,h=geometry(2);click(x+w-48,y+18)
    d=Debug();d.call('paint_open');assert (d.get('pa_w'),d.get('pa_h'))==(904,668),(d.get('pa_w'),d.get('pa_h'));d.put('pa_cc',0x01123456);d.call('pa_rectc',eax=0,ebx=0,ecx=904,edx=668);d.call('pa_pack')
    assert d.read(0x400000,16)==b'PCF2'+struct.pack('<III',904,668,24)
    d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,b'rgb-full.pcf\0');r=d.call('file_write',esi=0x2F1000,ecx=904*668*3+16);assert not r[1]&1,r
    d.call('paint_new');d.call('paint_open_named',eax=0,esi=0x2F1000);assert d.read(0x2400000,4)==struct.pack('<I',0x01123456);assert d.read(0x2400000+(904*668-1)*4,4)==struct.pack('<I',0x01123456)
    d.resume();shot('display-paint-full');click(972,18)
    d=Debug();assert d.get('aw_mode')&8;d.resume();shot('display-paint-window')
    x,y,w,h=geometry(3);click(x+w-48,y+18)
    d=Debug();d.call('itge_open');d.resume();key('ctrl-n');shot('display-itge-full')
    click(972,18);shot('display-itge-window')
    d=Debug();assert d.get('aw_ctx',1)==0;assert d.get('frame_depth',1)==0;d.call('files_open');d.resume();shot('display-files-full')
    click(972,18);shot('display-files-window')
    d=Debug();assert d.get('aw_mode')&2;assert d.get('aw_ctx',1)==0;assert d.get('frame_depth',1)==0;d.resume()
    print('PASS: 1024 text reflow, full/window toggles, 904x668 Paint, 1.8 MB PCF2 save/reload, Itge and Files',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
