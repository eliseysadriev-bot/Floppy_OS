# Disposable image only: reproduce the old saved blue preset before boot.
from pathlib import Path
import sys
assert '--resume' in sys.argv
with Path('pm.img').open('r+b') as f:
 f.seek(482*512+192);f.write(b'WPA1'+bytes([0,3])+bytes(10))
from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
try:
 time.sleep(12)
 d=Debug();assert d.get('wu_configured',1)==1 and d.get('wu_style',1)==0;assert d.get('wu_color')==0x012828ff,hex(d.get('wu_color'))
 d.call('st_save');d.resume();shot('wallpaper-blue-stripes-restored')
 with Image.open(out/'wallpaper-blue-stripes-restored.png') as im:assert im.getpixel((0,400))!=im.getpixel((2,400))
 d=Debug();d.put('wu_color',0x0112abcd);d.put('render_desktop_valid',0,1);d.call('st_save');d.call('redraw');d.resume()
 cmd('system_reset');time.sleep(12)
 d=Debug();assert d.get('wu_color')==0x0112abcd;assert d.get('wu_style',1)==0;d.resume()
 with Path('pm.img').open('rb') as f:f.seek(482*512+192);cfg=f.read(12)
 assert cfg[:4]==b'WPA2' and struct.unpack_from('<I',cfg,8)[0]==0x0112abcd
 print('PASS legacy blue migration, physically distinct stripes, exact 24-bit RGB persistence after cold boot',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
