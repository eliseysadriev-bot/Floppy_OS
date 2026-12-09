from _display_env import *
sym.update({'tx_note_len':0x34110,'d2_text':0x34100,'txl_top':0x34108})
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    for c in 'hello':key(c)
    key('left');key('left');key('x')
    d=Debug();assert d.read(0x1000000,6)==b'helxlo';d.resume()
    key('ctrl-a');key('ctrl-c');key('ctrl-v');key('ctrl-v')
    d=Debug();assert d.read(0x1000000,12)==b'helxlohelxlo';d.call('text_blank');d.write(0x400000,b'row\n'*80);d.put('f_size',320);d.call('text_unpack');d.call('redraw');d.resume()
    move(300,200)
    d=Debug();d.put('mouse_wheel_delta',100);d.call('mouse_scroll');assert d.get('txl_top')==d.get('txl_rows')-d.get('txl_visible');d.call('text_blank');d.call('text_close');d.put('tx_note_len',4);d.write(0x1AD000,b'note');d.call('text_open_note');assert d.read(0x1000000,4)==b'note';d.resume()
    key('end');key('x');key('ctrl-s',.8)
    d=Debug();assert d.get('tx_note_len')==5;assert d.read(0x1AD000,5)==b'notex';assert d.call('text_changed')[1]&1==0;d.resume();shot('text-note-saved')
    print('PASS native text arrows, clipboard replacement/paste, height-aware wheel limit and saved RAM notes',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
