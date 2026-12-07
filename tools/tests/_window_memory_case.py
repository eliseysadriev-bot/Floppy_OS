import sys
sys.argv.append('--resume')
from _window_env import *
try:
    time.sleep(4);key('ret',12);d=Debug()
    # No visible window must terminate the focus walk and return zero.
    ptrs=struct.unpack('<10I',d.read(sym['fz_flag'],40))[1:]
    ptrs+=struct.unpack('<6I',d.read(sym['z_flags'],24))[1:]
    saved=[d.read(a,1) for a in ptrs]
    for a in ptrs:d.write(a,b'\0')
    assert d.call('fz_active')[0]==0
    for a,b in zip(ptrs,saved):d.write(a,b)
    ram=d.read(0x504,2);mode=d.get('aw_mode')
    d.put('aw_mode',4);d.call('aw_save',edi=0x2F1000)
    d.put('aw_mode',0);d.write(0x504,(16*1024).to_bytes(2,'little'))
    d.call('aw_load',esi=0x2F1000);assert d.get('aw_mode')==0
    d.write(0x504,ram);d.call('aw_load',esi=0x2F1000);assert d.get('aw_mode')==4
    d.write(0x2F1000+80,(2).to_bytes(4,'little'));d.put('aw_mode',0)
    d.call('aw_load',esi=0x2F1000);assert d.get('aw_mode')==0
    d.put('aw_mode',mode);d.resume()
    print('PASS empty focus stack, bounded persisted frames and low-memory fullscreen fallback',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
