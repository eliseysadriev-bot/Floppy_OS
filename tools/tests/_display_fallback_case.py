import os
os.environ['FLOPPY_TEST_NO_EXT']='1'
from _display_env import *
try:
    time.sleep(8);key('ret',6)
    d=Debug();assert d.get('display_loaded',1)==1;assert d.read(0xE20000,8)==b'VDUI\x01\0\0\0';d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',3,1);d.call('redraw');d.resume();shot('display-from-filesystem')
    assert Path('pm.img').stat().st_size==64*1024*1024
    print('PASS 64 MiB image boots display manager from flopsys/display.sys without the large tail',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
