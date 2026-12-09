from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',3,1)
    d.put('vu_ui',125);d.put('vu_text',114);d.put('st_sub',54,1);d.call('vu_press');d.call('vu_confirm_ok');d.resume()
    time.sleep(2);key('ret',4)
    d=Debug();assert int.from_bytes(d.read(0x63000+108,4),'little')==1;d.call('st_open');d.put('st_sec',3,1);d.call('redraw');d.resume()
    shot('pixel-font-after-reboot');print('PASS one-pixel binary font dilation after reboot',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
