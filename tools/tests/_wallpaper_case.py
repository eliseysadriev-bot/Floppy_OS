from _window_env import *

try:
    time.sleep(4);key('ret',12)
    shot('boot-before-debug');d=Debug()
    # Exact dictionary reconstruction, including the new translation.
    vals=[]
    for l in Path('src/desktop/ru_dict.inc').read_text(encoding='utf-8').splitlines():
        if l.strip().startswith('RU_DB '):vals.extend(int(x) for x in l.split(';')[0].strip()[6:].split(','))
    assert d.read(0x2E0000,len(vals))==bytes(vals)
    if '--resume' in sys.argv:
        assert d.get('wp_active',1)==1;checkpixels(d);d.call('redraw');d.resume();shot('wallpaper-after-reboot')
        print('PASS wallpaper and 16-color pixels restored after cold reboot',flush=True)
    else:
        fixture(d,'walltest.pcf',b'PCF1'+struct.pack('<III',2,2,0)+bytes([0x12,0x4F]))
        fixture(d,'broken.pcf',b'PCF1'+struct.pack('<III',800,600,0))
        d.call('st_open');d.resume()
        shot('settings-before-pick')
        click(readstate('st_x')+480,readstate('st_y')+106)
        click(readstate('st_x')+100,readstate('st_y')+371)
        shot('settings-after-pick')
        assert readstate('d2_dlg',1)==2 and readstate('dl_app',1)==4,{n:readstate(n,1) for n in ('st_sub','st_sec','t_id','d2_dlg','dl_app','ui_pending','ui_btn_id','ui_btn_owner')}
        d=Debug();i=rowname(d,'walltest.pcf');d.resume()
        click(*rowpoint(i))
        d=Debug();assert d.get('dl_sel',1)==i;d.resume();key('ret')
        limit=time.monotonic()+8
        while readstate('wp_active',1)!=1 and time.monotonic()<limit:time.sleep(.1)
        shot('after-open-wallpaper')
        assert readstate('d2_dlg',1)==0 and readstate('wp_active',1)==1,{n:readstate(n,1) for n in ('d2_dlg','dl_app','dl_sel','dl_dbl','d2_err','wp_active','wp_failed','wp_candidate_disk')}
        d=Debug();checkpixels(d);d.call('st_exit');d.resume();shot('wallpaper-desktop')
        print('PASS Settings picker, PCF selection/Open, stretched desktop and exact colors',flush=True)
        d=Debug();d.write(0x2F1000,b'broken.pcf\0');r=d.call('wp_set_named',eax=0,edx=0,esi=0x2F1000)
        assert r[1]&1;checkpixels(d)
        assert d.get('wp_active',1)==1
        d.call('files_open');d.put('fl_disk',0,1);d.put('fl_view',1,1);d.put('fl_par',0,1);d.put('fl_fs3parent',0,2);d.call('files_list')
        names=[d.read(sym['fl_names']+16*i,16).split(b'\0')[0] for i in range(d.get('fl_cnt',1))]
        i=names.index(b'walltest.pcf');d.put('ctx_i',i,1);d.put('ctx_m',0,1);d.put('d2_ctx',1,1)
        d.call('fl_openk',eax=i);d.put('ctx_x',400);d.put('ctx_y',150);d.call('redraw');d.resume()
        shot('file-wallpaper-menu')
        x=420;y=150+readstate('ctx_k',1)*40+180
        click(x,y);assert readstate('d2_ctx',1)==0
        d=Debug();checkpixels(d);d.call('files_close');d.resume()
        print('PASS invalid PCF keeps old wallpaper; FloFile context action applies PCF',flush=True)
        d=Debug()
        for i in range(1,10):
            p=int.from_bytes(d.read(sym['ws_geom']+4*i,4),'little')
            before=d.read(p,16)
            d.call('ws_toggle',eax=i)
            assert struct.unpack('<IIII',d.read(p,16))==(0,0,800,600),i
            d.call('ws_toggle',eax=i);assert d.read(p,16)==before,i
        d.call('st_open');d.resume()
        x=readstate('st_x')+readstate('st_w')-48;y=readstate('st_y')+18
        click(x,y);assert readstate('st_w')==800 and readstate('st_h')==600
        shot('settings-maximized');click(752,18);assert readstate('st_w')==480
        print('PASS all nine native window geometry round trips and real Settings square click',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
