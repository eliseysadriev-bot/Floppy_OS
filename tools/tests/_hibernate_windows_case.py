from pathlib import Path
import sys
sys.argv.append('--resume')
from _window_env import *
sym.update(symbols('paintsys.lst',0x38000));sym.update({'d2_paint':0x38100,'d2_text':0x34100})
try:
    time.sleep(4);key('ret',12);d=Debug()
    if '--keep-hibernate' in sys.argv:
        assert d.get('d2_text',1)==0 and d.get('d2_paint',1)==1
        assert d.get('aw_mode')&12==12
        assert d.get('aw_valid')&12==12
        assert d.read(0x180000,8)==b'session\0'
        assert d.read(0x200000+12345,1)==b'\4'
        assert d.get('pa_dirty',1)==1
        d.resume();shot('windows-after-hibernation')
        print('PASS actual hibernation resume restores window modes, hidden text, unsaved paint and rebuilt caches',flush=True)
    else:
        d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.call('aw_toggle');d.resume()
        for ch in 'session':key(ch)
        d=Debug();assert d.read(0x180000,8)==b'session\0'
        d.call('paint_open');d.call('aw_toggle');d.write(0x200000+12345,b'\4');d.put('pa_dirty',1,1);d.call('redraw')
        regs=bytearray.fromhex(d.req('g'));struct.pack_into('<I',regs,32,sym['hibernate_save']);assert d.req('G'+regs.hex())=='OK';d.resume()
        assert q.wait(timeout=150)==0
        with Path('pm.img').open('rb') as f:f.seek(64*1024*1024+512);assert f.read(4)==b'FH01'
        print('PASS guest hibernated windowed editors into its disposable system disk',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
