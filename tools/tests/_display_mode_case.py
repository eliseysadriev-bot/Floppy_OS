import os,sys,json
os.environ['FLOPPY_TEST_VIEW']=json.dumps([int(v) for v in sys.argv[1:]])
from _display_env import *
sym.update(symbols('paintsys.lst',0x38000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();state=struct.unpack('<12I',d.read(0x63000,48))
    expected=json.loads(os.environ['FLOPPY_TEST_VIEW'])
    assert state[2:4]==tuple(expected[:2]),state
    assert state[8]==expected[2],state
    d.put('ui_ru',0,1);d.call('paint_open')
    # A truecolor ramp supplies more than 256 unique document colors.
    count=d.get('pa_w')*d.get('pa_h')
    code=b'\x60\xbf'+struct.pack('<I',0x2400000)+b'\xb8'+struct.pack('<I',0x01000000)+b'\xb9'+struct.pack('<I',count)+b'\xab\x40\xe2\xfc\x61\xc3'
    d.write(0x2F3000,code);sym['gradient']=0x2F3000;d.call('gradient');d.call('pa_pack')
    assert d.read(0x400010,12)==b'\x00\x00\x00\x01\x00\x00\x02\x00\x00\x03\x00\x00'
    d.call('redraw');d.resume()
    name='mode-'+str(expected[0])+'x'+str(expected[1])+'-'+str(expected[2]);shot(name)
    with Image.open(out/(name+'.png')) as im:colors=len(im.convert('RGB').getcolors(im.width*im.height) or []);assert im.size==tuple(expected[:2])
    if expected[2]<4:assert colors<=[2,4,16,256][expected[2]],colors
    else:assert colors>256,colors
    d=Debug();assert d.get('frame_depth',1)==0;assert d.get('aw_ctx',1)==0;d.resume()
    print('PASS',expected,'pixels',state[5],'colors',colors,flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
