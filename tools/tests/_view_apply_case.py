from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',7);raw_shot('apply-before-debug');print('before debug',flush=True)
    d=Debug();print('debug paused',flush=True);d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',3,1)
    d.put('vu_width',640);d.put('vu_height',480);d.put('vu_color',4)
    d.put('st_sub',54,1);d.call('vu_press');d.call('vu_confirm_ok');print('apply staged',flush=True);d.resume()
    time.sleep(2);key('ret',5);raw_shot('apply-after-boot');print('after reboot',flush=True)
    d=Debug();print('TRIAL',d.read(0x63000,48).hex(),'open',d.get('vu_trial',1),flush=True)
    assert struct.unpack('<II',d.read(0x63000+8,8))==(640,480)
    assert d.get('vu_trial',1)==0
    assert int.from_bytes(d.read(0x63000+20,4),'little') in (24,32)
    raw_shot('view-applied');d.resume()
    time.sleep(.5)
    with Path('pm.img').open('rb') as f:f.seek(482*512+160);cfg=f.read(22)
    assert cfg[:7]==b'VIEW\x01\x04\0'
    assert struct.unpack_from('<HH',cfg,16)==(640,480)
    print('PASS requested truecolor mode persisted without a postboot question after reboot',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
