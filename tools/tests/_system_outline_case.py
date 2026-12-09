from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
COUNT=0x2F5800;CODE=0x2F5000
def press():cmd('mouse_button 1');time.sleep(.35)
def release():cmd('mouse_button 0');time.sleep(.35)
def state():
    d=Debug();g=(d.get('vu_modal_x'),d.get('vu_modal_y'));c=int.from_bytes(d.read(COUNT,4),'little');d.resume();return g,c
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.put('vu_trial',1,1);d.put('display_modal',1,1);assert d.call('clock_covered')[1]&1;d.put('vu_deadline',d.get('ticks')+18000);d.call('redraw');x=d.get('vu_modal_x');y=d.get('vu_modal_y')
    entry=sym['redraw'];original=d.read(entry,5);assert original[0]==0xe8
    target=entry+5+struct.unpack('<i',original[1:])[0]
    code=b'\x9c\xff\x05'+struct.pack('<I',COUNT)+b'\x9d'
    code+=b'\xe8'+struct.pack('<i',target-(CODE+len(code)+5))
    code+=b'\xe9'+struct.pack('<i',entry+5-(CODE+len(code)+5))
    d.write(CODE,code);d.write(COUNT,bytes(4));d.write(entry,b'\xe9'+struct.pack('<i',CODE-(entry+5)));d.resume()
    move(x+100,y+18);press();move(x+164,y+66)
    assert state()==((x,y),0),state()
    d=Debug();assert (d.get('vu_ghost_x'),d.get('vu_ghost_y'))==(x+64,y+48);d.put('vu_seconds',999);d.call('vu_tick');assert int.from_bytes(d.read(COUNT,4),'little')==0;d.resume();shot('system-native-outline-held')
    release();assert state()==((x+64,y+48),1),state();x+=64;y+=48
    move(x+100,y+18);press();move(x+164,y+66);key('esc',.5);release();assert state()==((x,y),2),state()
    d=Debug();assert d.get('vu_trial',1)==1;d.put('vu_seconds',999);d.call('vu_tick');assert int.from_bytes(d.read(COUNT,4),'little')==2;d.write(entry,original);d.resume();shot('system-native-outline-finished')
    d=Debug();d.call('vu_confirm_cancel');assert d.get('display_modal',1)==0;d.resume()
    print('PASS native XOR move: zero scene redraws while held and during countdown; one redraw on release; Escape cancels only the move',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
