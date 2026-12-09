from _display_env import *
sym.update(symbols('paintsys.lst',0x38000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('paint_open');d.put('pa_w',4);d.put('pa_h',2)
    colors=[0x01123456,0x01abcdef,0x01000000,0x01ffffff,0x01020304,0x01808080,0x01ff0000,0x0100ff00]
    d.write(0x2400000,struct.pack('<8I',*colors));d.call('pa_pack')
    pcf=d.read(0x400000,40);assert pcf[:4]==b'PCF2'
    expected=b''.join((c&0xffffff).to_bytes(3,'little') for c in colors)
    assert pcf[16:]==expected,(pcf.hex(),expected.hex())
    d.call('pa_push');d.put('pa_cc',0x01654321);d.call('pa_px',eax=1,ebx=1)
    assert d.read(0x2400000+5*4,4)==struct.pack('<I',0x01654321)
    d.call('pa_pop');assert d.read(0x2400000,32)==struct.pack('<8I',*colors)
    d.call('pa_redo');assert d.read(0x2400000+20,4)==struct.pack('<I',0x01654321)
    d.put('pa_col',0x01ff00ff);d.call('pa_flood',eax=0,ebx=0)
    assert d.read(0x2400000,4)==struct.pack('<I',0x01ff00ff)
    d.call('paint_new');d.call('redraw');d.resume();shot('paint-rainbow')
    print('PASS: PCF2 exact RGB, pixel, undo/redo, flood fill',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
