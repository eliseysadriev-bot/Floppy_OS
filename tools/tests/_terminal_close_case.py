from _display_env import *
def bg(d,x,y):return int.from_bytes(d.read(0x4000000+y*4096+x*4,4),'little')
try:
 time.sleep(12)
 d=Debug();d.put('ui_ru',0,1);d.call('tr_open');x=d.get('tr_x')+d.get('tr_w')-31;y=d.get('tr_y')+9;d.resume()
 move(x+8,y+8);down();assert readstate('d2_tr',1)==1 and readstate('title_down',1)==217
 d=Debug();assert bg(d,x,y)==0x80000000;d.resume();shot('terminal-x-held')
 move(x-100,y+60)
 d=Debug();assert bg(d,x,y)==0x8000000f;d.resume();up();assert readstate('d2_tr',1)==1
 click(x+8,y+8);assert readstate('d2_tr',1)==0
 print('PASS FloTerm X native inversion, cancel on outside release, close on inside release, scoped title ID',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
