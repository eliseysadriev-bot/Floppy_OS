from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',3,1)
    # Inject a long widget fixture; these are never applied as hardware modes.
    values=[(640+i)|(480<<16) for i in range(10)]
    d.write(sym['vu_modes_list'],struct.pack('<10I',*values));d.put('vu_count',10);d.put('vu_res',0);d.put('st_sub',50,1);d.call('vu_press');d.resume()
    x=readstate('st_x');y=readstate('st_y');move(x+550,y+280)
    assert readstate('cu_kind',1)==1
    d=Debug();d.put('mouse_wheel_delta',1);d.call('mouse_event');assert d.get('vu_top')==1;d.resume()
    n=readstate('sb_n');travel=242-8-n;thumb=y+174+4+travel//3
    move(x+550,thumb+n//2);down();assert readstate('vu_list_drag',1)==1;move(x+550,thumb+n//2+60);up();assert readstate('vu_list_drag',1)==0;assert readstate('vu_top')>=2
    shot('view-long-list-scrollbar');key('esc');assert readstate('vu_drop',1)==0
    print('PASS native long dropdown scrollbar: hand, wheel, captured thumb, release and Esc',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
