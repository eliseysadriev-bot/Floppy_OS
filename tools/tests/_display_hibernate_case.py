import sys
sys.argv.append('--resume')
from _display_env import *
sym.update(symbols('paintsys.lst',0x38000));sym['HB_ENABLED']=0x62008
try:
    time.sleep(8);key('ret',6)
    d=Debug()
    if '--keep-hibernate' in sys.argv:
        assert d.read(0x1000000,7)==b'session'
        assert d.read(0x2400000+12345*4,4)==struct.pack('<I',0x01123456)
        assert d.get('pa_dirty',1)==1
        assert d.read(0x2000000+4000,4)==struct.pack('<I',0x01abcdef)
        assert d.get('aw_mode')&12==12,d.get('aw_mode')
        d.call('pa_pop');assert d.read(0x2400000+12345*4,4)==struct.pack('<I',0x8000000f)
        d.resume();shot('display-hibernate-resumed');print('PASS hibernation restored RGB, undo, long-text editor, wallpaper buffer and window modes',flush=True)
    else:
        assert d.get('HB_ENABLED',1)==1,'Hibernation disabled'
        d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.call('aw_toggle');d.resume()
        for c in 'session':key(c)
        d=Debug();d.call('paint_open');d.call('aw_toggle');d.call('pa_push');d.write(0x2400000+12345*4,struct.pack('<I',0x01123456));d.write(0x2000000+4000,struct.pack('<I',0x01abcdef));d.call('redraw')
        regs=bytearray.fromhex(d.req('g'));struct.pack_into('<I',regs,32,sym['hibernate_save']);assert d.req('G'+regs.hex())=='OK';d.resume()
        assert q.wait(timeout=150)==0
        with Path('pm.img').open('rb') as f:f.seek(64*1024*1024+512);assert f.read(4)==b'FH01'
        print('PASS hibernated extended RGB memory',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
