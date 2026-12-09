from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.call('st_open');d.resume()
    for ru in [0,1]:
        d=Debug();d.put('ui_ru',ru,1);d.call('redraw');x=d.get('st_x');y=d.get('st_y');d.resume()
        for popup in [False,True]:
            for tab,dx in [(0,50),(1,150),(2,250),(4,480)]:
                click(x+350,y+106);assert readstate('st_sec',1)==3
                if popup:click(x+530,y+155);assert readstate('vu_drop',1)==1
                click(x+dx,y+106);assert readstate('st_sec',1)==tab,(ru,popup,tab,readstate('st_sec',1))
                assert readstate('vu_drop',1)==0
    print('PASS Settings View returns to every other tab with one click, including open dropdowns, in EN and RU',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
