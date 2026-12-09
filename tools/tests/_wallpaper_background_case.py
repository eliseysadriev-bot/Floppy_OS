from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def pixel(d,base,x,y):return int.from_bytes(d.read(base+y*4096+x*4,4),'little')
try:
    time.sleep(14) # Boot must reach the desktop without an Enter key.
    d=Debug();assert d.get('display_loaded',1)==1 and d.get('d2_ist',1)==0
    d.put('ui_ru',0,1);d.put('wu_configured',1,1);d.put('wu_style',1,1);d.put('wu_color',0x0140cfcf);d.put('render_desktop_valid',0,1);d.call('redraw')
    print('shape samples',hex(pixel(d,0x4600000,450,50)),hex(pixel(d,0x4600000,320,64)),flush=True)
    assert pixel(d,0x4600000,450,50)==0x80000001,'Blue square missing'
    assert pixel(d,0x4600000,320,64)==0x80000001,'Blue circle missing'
    for i,(name,y) in enumerate([('draw_button',36),('draw_about_btn',100),('draw_settings_btn',164),('power_button_draw',228)],1):
        expected=pixel(d,0x4600000,40,y)
        for held in [i,0]:
            d.put('pressed',held,1);d.call(name)
            assert pixel(d,0x4000000,40,y)==expected,(name,held)
    d.call('redraw');d.resume();shot('wallpaper-native-shapes-buttons')
    d=Debug();d.put('wu_style',2,1);d.put('wu_color',0x01ffffff);d.put('render_desktop_valid',0,1);d.call('st_save');d.call('redraw');d.resume();shot('wallpaper-native-logo')
    cmd('system_reset');time.sleep(14)
    d=Debug();assert d.get('wu_style',1)==2 and d.get('wu_color')==0x01ffffff and d.get('wu_configured',1)==1
    assert d.get('display_loaded',1)==1;d.resume();shot('wallpaper-preserved-after-boot')
    assert b'Upload from...' not in Path('kernel32.bin').read_bytes()
    print('PASS automatic boot without Upload menu, circle/square pixels, button damage restoration and wallpaper cold-reboot persistence',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
