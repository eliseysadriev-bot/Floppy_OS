from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def pixel(d,base,x,y):return int.from_bytes(d.read(base+y*4096+x*4,4),'little')
def resolved(d,c):return d.call('VID_COLOR',eax=c)[0]&0xffffff
sym['VID_COLOR']=0x941C00+0x3d
try:
 time.sleep(12)
 d=Debug();mode=d.get('vu_color');d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',4,1);d.call('redraw');d.resume()
 x=readstate('st_x');y=readstate('st_y')
 # The old five-color control is gone. Every indexed entry is reachable.
 d=Debug();values=[d.call('wu_picker_color',eax=i)[0] for i in range(500)]
 if mode<4:
  expected=[{0,15},{0,1,7,15},set(range(16)),set(range(256))][mode]
  assert set(values)=={0x80000000|i for i in expected},(mode,len(set(values)))
 else:
  assert len(set(values))>450 and all(v>>24==1 for v in values)
 d.resume()
 # Actual pointer capture, snapping, and no needless redraw within one band.
 for i,col in enumerate([0,137,311,499]):
  click(x+26+col,y+340)
  d=Debug();actual=d.get('wu_color');want=resolved(d,values[col]);assert actual==0x01000000|want,(mode,col,hex(actual),hex(want))
  pos=d.get('wu_pick_pos');assert 0<=pos<500
  # Pixel colors on alternate stripe pairs must be different AFTER resolution.
  a=pixel(d,0x4600000,0,400);b=pixel(d,0x4600000,2,400)
  assert resolved(d,a)!=resolved(d,b),(mode,col,hex(a),hex(b))
  d.resume()
 move(x+200,y+340);down();move(1000,700);assert readstate('cu_kind',1)==1;up()
 d=Debug();chosen=d.get('wu_color');d.call('st_save');d.resume();shot('wallpaper-color-mode-'+str(mode))
 # RGB persistence is independent from the number of palette entries.
 with Path('pm.img').open('rb') as f:f.seek(482*512+192);cfg=f.read(12)
 assert cfg[:4]==b'WPA2' and struct.unpack_from('<I',cfg,8)[0]==chosen
 d=Debug();d.call('st_exit');d.resume();shot('wallpaper-stripes-mode-'+str(mode))
 with Image.open(out/('wallpaper-stripes-mode-'+str(mode)+'.png')) as im:
  a=im.getpixel((0,400));b=im.getpixel((2,400));assert a!=b,(mode,a,b)
  assert im.getpixel((1,400))==a and im.getpixel((3,400))==b
 print('PASS wallpaper mode',mode,'all indexed entries/RGB rainbow, native captured slider, visible alternating stripes, saved RGB',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
