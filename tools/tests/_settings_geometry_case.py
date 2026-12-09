from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def geometry():
 d=Debug();g=tuple(d.get(n) for n in ['st_x','st_y','st_w','st_h']);d.resume();return g
try:
 time.sleep(12)
 d=Debug();d.put('ui_ru',0,1);d.call('st_open');d.resume()
 x,y,w,h=geometry();move(x+100,y+18);down();move(x+300,y+98);up();x,y,w,h=geometry();assert x>200 and y>100,(x,y,w,h)
 move(x+w-8,y+h-8);down();move(1008,740);up();x,y,w,h=geometry();assert w>584 and h>456 and x+w<=1024 and y+h<=768,(x,y,w,h)
 move(x+100,y+18);down();move(180,88);up();x,y,w,h=geometry();assert 0<=x<160 and 0<=y<100,(x,y,w,h)
 move(x+w-8,y+h-8);down();move(x+160,y+140);up();assert geometry()[2:]==(584,456),geometry()
 x,y,w,h=geometry();old=(x,y,w,h);click(x+w-48,y+18);assert geometry()==(0,0,1024,768),geometry();click(1024-48,18);assert geometry()==old,(geometry(),old)
 shot('settings-resize-move-restored')
 d=Debug();d.put('st_sec',0,1);d.call('redraw');d.resume();shot('settings-without-background-control')
 print('PASS Settings resize, move beyond old 800x600, shrink minimum, actual square maximize/restore and compact Main',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
