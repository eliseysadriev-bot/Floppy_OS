"""Exercise connected window actions and cached scrollbar motion."""
import sys
sys.argv.append('--resume')
from _window_env import *
for n,a in [('paintsys',0x38000),('itgesys',0x48000)]:sym.update(symbols(n+'.lst',a))
sym.update({'d2_text':0x34100,'d2_paint':0x38100,'d2_itge':0x48100})
def geometry(d,i):return struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16))
def open_at(n,i,g):
    d=Debug();d.call(n)
    if not d.get('aw_mode')&(1<<i):d.call('aw_toggle')
    d.write(sym['aw_rect']+16*i,struct.pack('<4I',*g));d.call('redraw');d.resume()
def active():
    d=Debug();v=d.call('fz_active')[0];d.resume();return v

def close_current(i,flag,g):
    x,y,w,h=g;click(x+w-20,y+18)
    if readstate('sv_who',1):
        key('esc');assert readstate(flag,1)==1
        click(x+w-20,y+18);click(readstate('sv_x')+316,readstate('sv_y')+182)
    assert readstate(flag,1)==0,(flag,readstate(flag,1))
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.resume()
    apps={1:('files_open','d2_files',320),2:('text_open','d2_text',320),3:('paint_open','d2_paint',460),5:('itge_open','d2_itge',400)}
    for first,second in [(2,3),(1,5),(3,1),(5,2)]:
        a,af,ah=apps[first];b,bf,bh=apps[second]
        ga=(0,0,480,max(ah,400));gb=(200,100,560,max(bh,400))
        open_at(a,first,ga);open_at(b,second,gb)
        for repeat in range(3):
            click(100,18);assert active()==first+9,(first,active())
            click(500,118);assert active()==second+9,(second,active())
        shot(f'focus-pair-{first}-{second}')
        # Toggle twice, minimize, restore, then close and reopen the same app.
        click(gb[0]+gb[2]-48,118);assert readstate('aw_mode')&(1<<second)==0
        click(748,18);assert readstate('aw_mode')&(1<<second)
        click(gb[0]+gb[2]-76,118);assert readstate(bf,1)==0
        d=Debug();d.call(b);d.resume();assert readstate(bf,1)==1
        close_current(second,bf,gb);open_at(b,second,gb);close_current(second,bf,gb)
        d=Debug();d.call('aw_focus',eax=first);d.call('redraw');d.resume();close_current(first,af,ga)
    # Paint thumb motion should reuse the retained image, with no view copy.
    open_at('paint_open',3,(72,48,640,480));move(702,210)
    d=Debug();d.write(0x2000000+5*480000,b'\xA5'*32);d.resume();down()
    for yy in [240,280,320,360,400,300,210]:move(702,yy)
    up();d=Debug();assert d.read(0x2000000+5*480000,32)==b'\xA5'*32;assert d.get('aw_scroll',1)==0;d.resume();shot('cached-paint-thumb-sequence')
    # Native slider track keeps its open ends, without an enclosing rectangle.
    with Image.open(out/'cached-paint-thumb-sequence.png') as im:
        rgb=im.convert('RGB');assert rgb.getpixel((72+2+87,48+2+244))==(255,255,255)
    print('PASS repeated app-to-app title focus, maximize/restore, minimize, cancel/close/reopen and cached Paint thumb motion',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
