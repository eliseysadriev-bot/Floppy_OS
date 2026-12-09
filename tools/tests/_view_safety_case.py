from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000));sym.update(symbols('paintsys.lst',0x38000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('paint_open');d.call('pa_push');d.put('pa_cc',0x01abcdef);d.call('pa_px',eax=10,ebx=10)
    d.call('st_open');d.put('st_sec',3,1);d.put('vu_width',640);d.put('vu_height',480);d.put('vu_color',4);d.put('st_sub',54,1);d.call('vu_press');d.call('vu_confirm_ok');d.resume();time.sleep(.4)
    d=Debug();assert d.get('sv_who',1)==1;d.call('sv_cancel');assert d.get('vu_apply_state',1)==0;assert d.read(0x2400000+(10*904+10)*4,4)==struct.pack('<I',0x01abcdef);d.resume();shot('apply-cancel-unsaved')
    d=Debug();d.put('st_sub',54,1);d.call('vu_press');d.call('vu_confirm_ok');d.resume();time.sleep(.3)
    d=Debug();assert d.get('sv_who',1)==1;d.call('sv_no');d.resume();time.sleep(2);key('ret',4)
    d=Debug();assert d.get('vu_trial',1)==0;assert d.get('display_modal',1)==0;assert struct.unpack('<II',d.read(0x63000+8,8))==(640,480);d.resume();shot('trial-native-system')
    # The requested mode stays active; no postboot question or timed rollback.
    time.sleep(15);key('ret',5)
    d=Debug();assert struct.unpack('<II',d.read(0x63000+8,8))==(640,480);assert d.get('vu_trial',1)==0;assert d.get('display_modal',1)==0;d.resume();shot('trial-timeout-restored')
    print('PASS: unsaved Cancel retains RGB, No permits reboot, confirmed mode remains active after reboot',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
