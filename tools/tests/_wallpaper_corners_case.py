from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def pixel(d,x,y):return int.from_bytes(d.read(0x4600000+y*4096+x*4,4),'little')
try:
 time.sleep(12)
 d=Debug();d.put('ui_ru',0,1);d.put('wu_configured',1,1);d.put('wu_style',0,1)
 w=int.from_bytes(d.read(0x63018,4),'little');h=int.from_bytes(d.read(0x6301c,4),'little')
 for name,c in [('red',0x01ff0000),('green',0x0133dd77),('black',0x01000000)]:
  d.put('wu_color',c);d.put('render_desktop_valid',0,1);d.call('redraw')
  ink=d.get('wu_ink')&0xffffff;shade=d.get('wu_shade')&0xffffff
  for x,y in [(16,16),(w-34,16),(16,h-30),(w-26,h-22)]:
   actual=pixel(d,x,y);expected=ink if x%4<2 else shade
   assert actual==expected,(name,(x,y),hex(actual),hex(expected))
  assert pixel(d,28,h-24)==0x80000000,'Shadow erased'
  assert pixel(d,40,300)==0x8000000f,'White work area changed'
  # The complete corner regions contain only frame colors or selected stripes.
  allowed={ink,shade,0x80000000,0x8000000f}
  for x0,y0 in [(0,0),(w-64,0),(0,h-64),(w-64,h-64)]:
   for y in range(y0,y0+64):
    row=d.read(0x4600000+y*4096+x0*4,64*4)
    assert set(struct.unpack('<64I',row))<=allowed,(name,x0,y0,y)
  d.resume();shot('wallpaper-corners-'+name);d=Debug()
 d.resume()
 print('PASS all four clipped frame/shadow corners use selected stripes; shadow/work area preserved across colors',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
