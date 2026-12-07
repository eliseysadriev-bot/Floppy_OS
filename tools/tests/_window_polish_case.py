import sys
sys.argv.append('--resume')
from _window_env import *
for n,a in [('calcsys',0x30000),('paintsys',0x38000),('itgesys',0x48000)]:sym.update(symbols(n+'.lst',a))
sym.update({'d2_calc':0x30100,'d2_text':0x34100,'d2_paint':0x38100,'pa_tool':0x38102,'pa_w':0x38118,'pa_h':0x3811C,'d2_itge':0x48100,'it_scroll':0x48120,'it_have':0x48128})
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
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1)
    d.put('d2_main',1,1);d.put('mv_view',1,1);d.put('mx0',40);d.put('my0',50);d.put('mw',600);d.put('mh',320);d.call('fz_top',edx=6);d.call('redraw');d.resume()
    move(420,118);down();assert readstate('d2_calc',1)==0;shot('main-calculator-held');assert pixel('main-calculator-held',380,104)==(0,0,0)
    move(760,560);shot('main-calculator-leave');assert pixel('main-calculator-leave',380,104)==(255,255,255)
    move(420,118);up();settle('d2_calc',1)
    d=Debug();d.call('calc_exit');d.call('ck_open');d.resume()
    cx=readstate('ck_x');cy=readstate('ck_y');cw=readstate('ck_w')
    move(cx+cw-20,cy+18);down();assert readstate('d2_ck',1)==1;shot('clock-x-held');assert pixel('clock-x-held',cx+cw-30,cy+10)==(0,0,0)
    move(10,10);up();assert readstate('d2_ck',1)==1
    quick(cx+cw-20,cy+18);settle('d2_ck',0)
    for app,flag,i in [('text_open','d2_text',2),('files_open','d2_files',1),('paint_open','d2_paint',3),('itge_open','d2_itge',5)]:
        for repeat in range(2):
            d=Debug();d.call(app)
            if not d.get('aw_mode')&(1<<i):d.call('aw_toggle');d.call('redraw')
            d.resume();x,y,w,h=geom(i)
            move(x+w-20,y+18);down();assert readstate(flag,1)==1;shot(app+'-x-held')
            assert pixel(app+'-x-held',x+w-30,y+10)==(0,0,0)
            move(x+100,y+100);up();assert readstate(flag,1)==1
            quick(x+w-20,y+18);settle(flag,0)
    print('PASS Main/Clock held feedback and cancellation; repeated real fast X clicks in all four app windows',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
