from _display_env import *
sym['tr_in']=0x1A8000
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('tr_open');d.resume()
    for c in 'abcd':key(c)
    d=Debug();x=d.get('tr_x')+10+d.get('tr_startcol')*16;y=d.get('tr_y')+86+(d.get('tr_startln')-d.get('tr_fl'))*32+12;d.resume()
    move(x+18,y);down();move(x+50,y);up()
    d=Debug();assert d.get('tr_caret',1)==3;assert d.get('tr_sel_a',1)==1;assert d.get('tr_sel_b',1)==3;d.resume()
    key('shift-left');key('ctrl-x')
    d=Debug();assert d.read(sym['tr_in'],3)==b'acd';assert d.get('tr_inlen',1)==3;assert d.read(0x190000,1)==b'b';d.resume()
    key('ctrl-v');key('ctrl-a');key('backspace')
    for c in 'ver':key(c)
    key('ret',.5);key('up')
    d=Debug();assert d.read(sym['tr_in'],3)==b'ver';assert d.get('tr_caret',1)==3;d.resume();shot('terminal-mouse-selection-edited')
    print('PASS mouse selection endpoint, Shift contraction, clipboard and command history recall',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
