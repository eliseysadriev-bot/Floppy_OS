"""Check visible client pixels, not only editor model flags."""
import sys
sys.argv.append('--resume')
from _window_env import *
for n,a in [('paintsys',0x38000),('itgesys',0x48000)]:sym.update(symbols(n+'.lst',a))

def geometry(d,i):return struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16))
def open_window(name,i):
    d=Debug();d.call(name)
    if not d.get('aw_mode')&(1<<i):d.call('aw_toggle')
    d.call('redraw');g=geometry(d,i);d.resume();return g

def ink(name,box):
    with Image.open(out/(name+'.png')) as im:
        return sum(p==(0,0,0) for p in im.convert('RGB').crop(box).get_flattened_data())
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.resume()
    x,y,w,h=open_window('files_open',1);shot('visible-file-cards')
    n=ink('visible-file-cards',(x+20,y+90,x+w-24,y+350))
    assert n>300,('FloFile client is blank',n)
    d=Debug();fixture(d,'visible.txt',b'hello\n');d.put('fl_disk',0,1);d.put('fl_view',1,1);d.put('fl_par',0,1);d.put('fl_dep',0,1);d.put('fl_fs3parent',0,2);d.call('files_list');d.call('redraw');d.resume()
    shot('visible-file-list');assert ink('visible-file-list',(x+8,y+132,x+310,y+350))>100
    # Text must be visible immediately at scroll offset zero.
    x,y,w,h=open_window('text_open',2)
    d=Debug();d.call('text_blank');d.write(0x180000,b'VISIBLE'+bytes(4900-7));d.put('t2_row',0,1);d.put('t2_col',7,1);d.call('redraw');d.resume()
    shot('visible-text-row');assert ink('visible-text-row',(x+8,y+86,x+140,y+120))>50
    # A known non-white image pixel must reach the client, not just its model.
    x,y,w,h=open_window('paint_open',3)
    d=Debug();d.call('paint_new');d.write(0x200000+110*680+92,b'\1');d.call('redraw');d.resume();shot('visible-paint-pixel')
    with Image.open(out/'visible-paint-pixel.png') as im:assert im.convert('RGB').getpixel((x+202,y+202))==(40,40,255)
    # Native Itge page text must be copied even with its own scroll offset zero.
    x,y,w,h=open_window('itge_open',5);key('ctrl-n');click(x+202,y+152)
    for c in 'visible':key(c)
    shot('visible-itge-page');assert ink('visible-itge-page',(x+130,y+100,x+400,y+200))>50
    print('PASS visible FloFile disk cards and list, first Text row, exact Paint pixel and Itge page text at zero scroll',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
