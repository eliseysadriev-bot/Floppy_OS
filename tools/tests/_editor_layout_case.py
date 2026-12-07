import sys
sys.argv.append('--resume')
from _window_env import *
for n,a in [('calcsys',0x30000),('paintsys',0x38000),('itgesys',0x48000)]:sym.update(symbols(n+'.lst',a))
sym.update({'d2_calc':0x30100,'d2_text':0x34100,'d2_paint':0x38100,'pa_tool':0x38102,'pa_w':0x38118,'pa_h':0x3811C,'pa_menu':0x38120,'d2_itge':0x48100,'it_scroll':0x48120,'it_have':0x48128,'it_menu':0x48129,'it_rm':0x4812B,'it_rmx':0x4812C,'it_rmy':0x48130,'it_rmn':0x48134})
def geom(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
def pixel(n,x,y):
    with Image.open(out/(n+'.png')) as im:return im.convert('RGB').getpixel((x,y))
def settle(n,v):
    end=time.monotonic()+8
    while readstate(n,1)!=v:
        if time.monotonic()>end:raise AssertionError((n,readstate(n,1),v))
        time.sleep(.04)
def quick(x,y):
    move(x,y);cmd('mouse_button 1');time.sleep(.035);cmd('mouse_button 0');time.sleep(.25)
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.resume()
    d=Debug();d.call('files_open');d.call('aw_toggle');d.call('redraw');d.resume()
    shot('compact-file-cards-no-bars');d=Debug();assert d.read(sym['aw_bar']+1,1)==b'\0';d.resume()
    fx,fy,fw,fh=geom(1);quick(fx+fw-20,fy+18);settle('d2_files',0)
    d=Debug();d.call('paint_open');d.put('pa_w',16);d.put('pa_h',16);d.call('redraw');d.resume()
    if not readstate('aw_mode')&8:click(748,18)
    x,y,w,h=geom(3);d=Debug();assert d.read(sym['aw_bar']+3,1)==b'\0';d.resume()
    click(x+2+62,y+2+104);assert readstate('pa_tool',1)==1
    click(x+2+80,y+2+388);assert readstate('pa_col',1)==15
    shot('compact-paint-small-image-no-bars')
    click(x+36,y+58);assert readstate('pa_menu',1)==1;shot('paint-compact-file-menu')
    click(x+36,y+58);assert readstate('pa_menu',1)==0
    click(x+120,y+58);assert readstate('hp_on',1)==3;shot('paint-compact-help');key('esc')
    d=Debug();d.call('paint_new');d.call('redraw');d.resume();move(x+300,y+200)
    cmd('mouse_move 0 0 -1');time.sleep(.4);d=Debug();pan=int.from_bytes(d.read(sym['aw_pany']+12,4),'little');assert pan>0,pan;d.resume()
    cmd('mouse_move 0 0 1');time.sleep(.4);d=Debug();assert int.from_bytes(d.read(sym['aw_pany']+12,4),'little')<pan;d.resume()
    # Toolbar hit geometry is fixed while the image scrolls.
    click(x+2+22,y+2+104);assert readstate('pa_tool',1)==0
    shot('paint-document-scrolled-fixed-tools')
    move(x+w-10,y+h-10);d=Debug();d.write(0x2000000+5*480000,b'\xA5'*32);d.resume()
    down();move(x+w+10,y+h+10)
    d=Debug();assert d.read(0x2000000+5*480000,32)==b'\xA5'*32;d.resume();up()
    assert geom(3)[2]>w
    d=Debug();d.call('paint_close');d.call('itge_open');d.resume()
    if not readstate('aw_mode')&32:click(748,18)
    x,y,w,h=geom(5);d=Debug();assert d.read(sym['aw_bar']+5,1)==b'\1';d.resume();shot('compact-itge-one-document-bar')
    key('ctrl-n');move(x+300,y+200);cmd('mouse_move 0 0 -1');time.sleep(.4)
    assert readstate('it_scroll')>0
    shot('itge-document-wheel')
    before=readstate('it_fl',1);click(x+2+26,y+2+232);assert readstate('it_fl',1)^before==1
    click(x+36,y+58);assert readstate('it_menu',1)==1;shot('itge-compact-file-menu');key('esc')
    move(x+400,y+200);cmd('mouse_button 2');time.sleep(.12);cmd('mouse_button 0');time.sleep(.3)
    assert readstate('it_rm',1)==2
    rx=readstate('it_rmx');ry=readstate('it_rmy');rh=readstate('it_rmn')*34;assert rx+216<w and ry+rh<h
    shot('itge-context-in-window');key('esc')
    print('PASS compact Paint tools/colors; no bars for a small PCF; one document bar in Itge; real wheel scroll keeps controls fixed',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
