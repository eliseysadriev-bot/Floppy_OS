from _display_env import *
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.call('cursor_hide');d.write(0x2F1200,bytes([10,10,63]));d.call('pal_rgb',eax=3,esi=0x2F1200)
    for n,v in [('r_x',24),('r_y',300),('r_w',40),('r_h',40),('r_c',3),('r_fn',0)]:d.put(n,v)
    d.call('fill_rect');d.put('r_x',80);d.call('fill_rect');d.call('render_flush');d.put('r_x',24)
    d.write(0x2F1200,bytes([0,42,42]));d.call('pal_rgb',eax=3,esi=0x2F1200);d.put('r_c',1);d.call('fill_rect');d.call('render_flush')
    fb=int.from_bytes(d.read(0x63004,4),'little');pitch=int.from_bytes(d.read(0x63010,4),'little')
    bpp=int.from_bytes(d.read(0x63014,4),'little')
    pal=struct.unpack('<256I',d.read(0x63100,1024))
    for x,index in [(30,1),(90,3)]:
        expected=bytes([index]) if bpp==8 else pal[index].to_bytes(4,'little')[:3]
        assert d.read(fb+310*pitch+x*(bpp//8),len(expected))==expected,('Stale palette presentation',bpp,x,index)
    d.resume();shot('palette-cache-corrected')
    print('PASS DAC changes invalidate RGB cache and replace stale physical palette indices',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
