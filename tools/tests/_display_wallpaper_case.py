from _display_env import *
sym.update(symbols('paintsys.lst',0x38000));sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('paint_open');d.put('pa_w',2);d.put('pa_h',2)
    pixels=[0x01ff0000,0x0100ff00,0x010000ff,0x01ffffff];d.write(0x2400000,struct.pack('<4I',*pixels));d.call('pa_pack')
    d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,b'wall-rgb.pcf\0');r=d.call('file_write',esi=0x2F1000,ecx=28);assert not r[1]&1
    r=d.call('wp_set_named',eax=0,edx=0,esi=0x2F1000);assert not r[1]&1,r
    expected=[pixels[0],pixels[1],pixels[2],pixels[3]]
    actual=[int.from_bytes(d.read(0x2000000+y*4096+x*4,4),'little') for x,y in [(0,0),(1023,0),(0,767),(1023,767)]]
    assert actual==expected,(actual,expected)
    d.put('pa_dirty',0,1);d.call('paint_close');d.put('wu_color',0x0100aa00);d.put('wu_configured',1,1);d.put('render_desktop_valid',0,1);d.call('redraw');assert [int.from_bytes(d.read(0x2000000+y*4096+x*4,4),'little') for x,y in [(0,0),(1023,0),(0,767),(1023,767)]]==expected;d.resume();shot('rgb-wallpaper-stretched')
    print('PASS PCF2 wallpaper stretches across all1024x768 pixels and keeps RGB values',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
