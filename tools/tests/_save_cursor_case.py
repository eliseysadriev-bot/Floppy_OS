from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def hover(x,y,kind):move(x,y);assert readstate('cu_kind',1)==kind,(x,y,readstate('cu_kind',1),kind)
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.call('text_open');d.call('sv_ask',eax=4);x=d.get('sv_x');y=d.get('sv_y');d.resume()
    for dx,dy,k in [(100,18,0),(140,115,0),(60,180,1),(130,180,0),(40,60,1),(362,18,1)]:hover(x+dx,y+dy,k)
    d=Debug();d.call('sv_cancel');d.put('vu_trial',1,1);d.put('vu_deadline',d.get('ticks')+18000);d.call('redraw');x=d.get('vu_modal_x');y=d.get('vu_modal_y');d.resume()
    for dx,dy,k in [(100,18,0),(140,115,0),(60,200,1),(218,200,0),(40,60,1),(412,18,1)]:hover(x+dx,y+dy,k)
    move(x+100,y+18);cmd('mouse_button 1');time.sleep(.4);assert readstate('cu_kind',1)==9
    move(x+120,y+38);assert readstate('cu_kind',1)==9
    cmd('mouse_button 0');time.sleep(.4);assert readstate('cu_kind',1)==0
    d=Debug();d.put('vu_trial',0,1);d.call('redraw');d.resume()
    print('PASS native save/Keep System pointer: arrow on text/title/gaps, hand on controls, move during captured title drag',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
