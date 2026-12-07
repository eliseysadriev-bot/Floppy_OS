import sys
sys.argv.append('--resume')
if '--window-reboot' in sys.argv:sys.argv.append('--keep-window-prefs')
from _window_env import *
for n,a in [('calcsys',0x30000),('paintsys',0x38000)]:sym.update(symbols(n+'.lst',a))
sym.update({'d2_text':0x34100,'d2_calc':0x30100,'calc_x0':0x30104,'calc_y0':0x30108,'calc_w':0x3010C,'calc_h':0x30110})
def geom(i):
    d=Debug();g=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();return g
def active():
    d=Debug();a=d.call('fz_active')[0];d.resume();return a
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    if '--window-reboot' in sys.argv:
        assert readstate('aw_mode')&4
        assert geom(2)[2:]==(560,400),geom(2)
        shot('remembered-window-after-cold-boot')
        print('PASS normal size and mode restored after cold reboot',flush=True)
    else:
        click(748,18);x,y,w,h=geom(2)
        move(x+120,y+58);assert readstate('cu_kind',1)==1,'Help must use hand in moved window'
        move(x+w-10,y+h-10);assert readstate('cu_kind',1)==3,'Resize must match diagonal native cursor'
        down();move(x+550,y+390);up();x,y,w,h=geom(2);assert (w,h)==(560,400)
        key('ctrl-e');assert readstate('d2_text',1)==0
        d=Debug();d.call('text_open');d.resume()
        assert geom(2)==(x,y,w,h) and readstate('aw_mode')&4
        d=Debug();d.call('calc_open');d.put('calc_x0',420);d.put('calc_y0',110);d.call('redraw');d.resume()
        assert active()==7
        click(x+100,y+18);assert active()==11,active()
        shot('text-raised-over-calculator')
        click(650,128);assert active()==7,active()
        shot('calculator-raised-over-text')
        click(x+100,y+18);assert active()==11
        move(x+100,y+18);down();move(x+116,y+30);up()
        assert geom(2)[:2]!=(x,y)
        d=Debug();d.call('ws_toggle',eax=7);d.call('redraw');d.resume()
        # Bring calculator above the app, using its exposed title.
        click(650,18);assert active()==7
        d=Debug();slot=struct.unpack('<4H',d.read(0x2E4000,8));assert slot==(16,164,184,76),slot;d.resume()
        click(56,286);click(684,370);click(300,454);click(684,496)
        d=Debug();assert d.get('calc_cur')==9000,d.get('calc_cur');d.resume()
        shot('calculator-large-keypad')
        click(724,18);assert readstate('d2_calc',1)==0 and readstate('calc_minimized',1)==1
        d=Debug();d.call('calc_open');assert d.get('calc_cur')==9000;d.resume();assert readstate('d2_calc',1)==1
        move(120,58);assert readstate('cu_kind',1)==1
        d=Debug();d.call('calc_exit');d.call('files_open');d.call('aw_toggle');d.call('redraw');d.resume()
        fx,fy,fw,fh=geom(1)
        d=Debug();d.write(0x2000000+5*480000,b'\xA5'*32);d.resume()
        for i in range(5):move(fx+400+i*3,fy+300)
        d=Debug();assert d.read(0x2000000+5*480000,32)==b'\xA5'*32,'Idle hover must not copy/composite the app';d.resume()
        shot('idle-file-pointer')
        print('PASS unified raise order and drag; Help hand, diagonal grip; retained size/reopen; FloCalc large-key arithmetic and minimize/restore; idle FloFile hover performs no retained-surface copy',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
