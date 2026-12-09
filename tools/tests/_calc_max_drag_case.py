from _display_env import *
sym.update(symbols('calcsys.lst',0x30000));sym['calc_x0']=0x30104
try:
 time.sleep(12)
 d=Debug();d.put('ui_ru',0,1);d.call('calc_open');old=d.read(sym['calc_x0'],16);d.resume()
 x=int.from_bytes(old[:4],'little');y=int.from_bytes(old[4:8],'little');w=int.from_bytes(old[8:12],'little')
 click(x+w-48,y+18)
 d=Debug();assert struct.unpack('<4I',d.read(sym['calc_x0'],16))==(0,0,1024,768);d.resume()
 move(180,18);down();move(420,140);up()
 d=Debug();assert struct.unpack('<4I',d.read(sym['calc_x0'],16))==(0,0,1024,768);d.resume();shot('calc-maximized-after-title-drag')
 click(1024-48,18)
 d=Debug();assert d.read(sym['calc_x0'],16)==old;d.resume();shot('calc-restored-after-title-drag')
 print('PASS calculator maximize -> title drag -> restore: no negative coordinates, preserved original geometry',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
