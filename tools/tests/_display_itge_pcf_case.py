from _display_env import *
sym.update(symbols('itgesys.lst',0x48000))
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.call('itge_open');d.resume();key('ctrl-n',.6)
    d=Debug();colors=[0xff0000,0x00ff00,0x0000ff,0xffffff];pcf=b'PCF2'+struct.pack('<III',2,2,24)+b''.join(v.to_bytes(3,'little') for v in colors)
    fixture(d,'rgb-insert.pcf',pcf);pal=struct.unpack('<16I',d.read(0x63100,64))
    expected=[]
    for value in colors:
        expected.append(min(range(16),key=lambda i:sum((((value>>s)&255)-((pal[i]>>s)&255))**2 for s in [0,8,16])))
    d.call('itge_open_named',eax=0,esi=0x2F1000)
    assert d.get('it_on')==1
    assert list(d.read(0xA00000,4))==expected,(list(d.read(0xA00000,4)),expected)
    d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.call('file_read',esi=0x2F1000);assert d.read(0x400000,len(pcf))==pcf
    legacy=b'PCF1'+struct.pack('<III',2,2,0)+bytes([0x12,0x4f])
    fixture(d,'old-insert.pcf',legacy);d.call('itge_open_named',eax=0,esi=0x2F1000);assert d.get('it_on')==2;assert d.read(0xA10000,4)==bytes([1,2,4,15])
    d.resume();shot('itge-pcf2-inserted')
    print('PASS PCF2 insertion into existing SGA16 picture storage; source RGB file unchanged',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
