from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def state(n,size=4):return readstate(n,size)
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',3,1);d.call('redraw');d.resume()
    x=state('st_x');y=state('st_y')
    click(x+530,y+155);assert state('vu_drop',1)==1
    move(x+400,y+200);assert state('cu_kind',1)==1
    key('up');key('ret');assert state('vu_width')==800;assert state('vu_drop',1)==0
    click(x+530,y+218);assert state('vu_drop',1)==2;key('down');key('ret');assert state('vu_color')==4
    click(x+530,y+155);click(x+20,y+390);assert state('vu_drop',1)==0
    # Enlarge controls before text; the text slider must stay within the limit.
    d=Debug();d.put('vu_width',1024);d.put('vu_height',768);d.resume()
    move(x+240,y+348);down();move(x+450,y+348);up();assert state('vu_ui')>=125
    move(x+240,y+284);down();move(x+500,y+284);up();assert 125<=state('vu_text')<=state('vu_ui'),(state('vu_text'),state('vu_ui'))
    d=Debug();d.put('ui_ru',1,1);d.call('redraw');d.resume();shot('view-russian-controls')
    print('PASS native dropdown keyboard, hand hover, outside cancel, independent captured sliders and size limit',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
