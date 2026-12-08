import sys

from _window_env import *
sym.update({'d2_text':0x34100,'t_menu':0x34101,'d2_paint':0x38100,'d2_itge':0x48100,'d2_boil':0x3C100})
for n,a in [('paintsys',0x38000),('itgesys',0x48000)]:sym.update(symbols(n+'.lst',a))
try:
    time.sleep(4);key('ret',12);d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.resume()
    for name,i,ys in [('text_open',2,[98,134,170,206]),('paint_open',3,[98,134,170,206,242]),('itge_open',5,[98,134,170,206,242,278]),('files_open',1,[98,134,170])]:
        d=Debug();d.call(name);d.resume();click(36,58)
        for yy in ys:
            move(100,yy);assert readstate('cu_kind',1)==1,(name,yy,readstate('t_id',1),readstate('cu_kind',1))
        shot(name+'-menu-hand');key('esc')
        click(748,18);d=Debug();x,y,w,h=struct.unpack('<4I',d.read(sym['aw_rect']+16*i,16));d.resume();click(x+36,y+58)
        for yy in ys:
            move(x+100,y+yy);assert readstate('cu_kind',1)==1,(name,'window',yy,readstate('t_id',1),readstate('cu_kind',1))
        key('esc');click(x+w-48,y+18)
    d=Debug();d.call('text_open');d.resume()
    old=readstate('kb_ru',1);move(36,58);down();move(662,526);up();assert readstate('kb_ru',1)==old;assert readstate('ui_pending',1)==0
    move(662,526);down();move(610,490);up();assert readstate('kb_ru',1)==old
    key('ctrl-t');assert readstate('d2_dlg',1)==1
    old=readstate('kb_ru',1);click(662,526);assert readstate('kb_ru',1)==old^1;assert readstate('d2_dlg',1)==1
    key('ctrl-tab');assert readstate('kb_ru',1)==old;assert readstate('d2_dlg',1)==1;shot('save-dialog-layout-switch');key('esc')
    key('ctrl-o');assert readstate('d2_dlg',1)==2;old=readstate('kb_ru',1);click(662,526);assert readstate('kb_ru',1)==old^1;assert readstate('d2_dlg',1)==2;key('esc')
    d=Debug();d.call('sv_ask',eax=4);d.resume();old=readstate('kb_ru',1);click(662,526);assert readstate('kb_ru',1)==old^1;assert readstate('sv_who',1)==4;shot('system-layout-switch');key('esc')
    d=Debug();d.put('d2_err',1,1);d.call('redraw');d.resume();old=readstate('kb_ru',1);click(662,526);assert readstate('kb_ru',1)==old^1;assert readstate('d2_err',1)==1
    d=Debug();d.put('d2_err',0,1);d.call('redraw');d.resume()
    d=Debug()
    for flag in ['d2_text','d2_paint','d2_files','d2_itge','d2_boil']:d.put(flag,0,1)
    d.put('z_n',0,1);d.call('ck_open');d.put('ck_x',400);d.put('ck_y',0);d.put('ck_w',400);d.put('ck_ht',400);d.call('redraw');d.resume();shot('clock-window-before-minute')
    d=Debug();d.put('clk_v',65535,2);d.put('clk_t',0);d.call('clock_tick');d.resume();shot('clock-window-after-minute')
    with Image.open(out/'clock-window-before-minute.png') as a, Image.open(out/'clock-window-after-minute.png') as b:
        assert a.crop((668,20,764,56)).tobytes()==b.crop((668,20,764,56)).tobytes(),'Desktop time overwrote Clock window'
    # Native mouse packets must enter a frame transaction before any redraw.
    d=Debug();addr=sym['mouse_event'];assert d.req(f'Z0,{addr:x},1')=='OK';cmd('mouse_move -10 0');assert d.req('c').startswith('T05');assert d.get('frame_depth',1)>0;assert d.req(f'z0,{addr:x},1')=='OK';d.resume()
    print('PASS File menu hands, modal layout mouse/keyboard, desktop clock occlusion and native mouse frame transaction',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
