from _display_env import *
sym.update(symbols('calcsys.lst',0x30000));sym['calc_x0']=0x30104;sym.update(symbols('calendarsys.lst',0x54000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.resume()
    for function,idx,geom in [('st_open',2,'st_x'),('ck_open',3,'ck_x'),('tr_open',4,'tr_x'),('dk_open',5,'dk_x'),('calc_open',7,'calc_x0'),('cal_open',8,'cal_x'),('tm_toggle',9,'tm_x')]:
        d=Debug();d.call(function);old=d.read(sym[geom],16);d.call('ws_toggle',eax=idx);d.call('redraw');assert struct.unpack('<4I',d.read(sym[geom],16))==(0,0,1024,768),(function,d.read(sym[geom],16));d.resume();shot('native-'+function+'-full')
        d=Debug();d.call('ws_toggle',eax=idx);assert d.read(sym[geom],16)==old;d.call('redraw');d.resume()
    print('PASS native Settings, Clock, Terminal, Disks, Calculator, Calendar, Tasks maximize/restore to1024x768',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
