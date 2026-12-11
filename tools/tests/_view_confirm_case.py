from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
def press():cmd('mouse_button 1');time.sleep(.35)
def release():cmd('mouse_button 0');time.sleep(.35)
def mclick(x,y):move(x,y);press();release()
def apply():
 x=readstate('st_x');y=readstate('st_y');click(x+readstate('st_w')-96,y+418)
 assert readstate('vu_trial',1)==1 and readstate('display_modal',1)==1
 return readstate('vu_modal_x'),readstate('vu_modal_y')
try:
 time.sleep(12)
 d=Debug();d.put('ui_ru',0,1);d.call('st_open');d.put('st_sec',3,1);d.put('vu_width',640);d.put('vu_height',480);d.put('vu_color',4);d.call('redraw');d.resume()
 x=readstate('st_x');y=readstate('st_y')
 move(x+readstate('st_w')-96,y+418);press();assert readstate('vu_trial',1)==0;move(x+15,y+380);release();assert readstate('vu_trial',1)==0
 for ru,dx in [(0,80),(1,80)]:
  d=Debug();d.put('ui_ru',ru,1);d.call('redraw');before=d.read(sym['vu_cfg'],22);d.resume()
  x,y=apply();shot('restart-confirm-'+str(ru));move(x+dx,y+164);assert readstate('cu_kind',1)==1;press();move(x+220,y+130);release();assert readstate('vu_trial',1)==1
  mclick(x+dx,y+164);assert readstate('vu_trial',1)==0 and readstate('vu_apply_state',1)==0
  d=Debug();assert d.read(sym['vu_cfg'],22)==before;d.resume()
 x,y=apply()
 mclick(x+40,y+58);assert readstate('vu_file_menu',1)==1;shot('restart-file-open')
 # The shared native menu must cover the question instead of mixing glyphs.
 d=Debug();wm_y=d.get('vu_modal_y');wm_x=d.get('vu_modal_x');d.resume()
 mclick(x+40,y+58);assert readstate('vu_file_menu',1)==0;shot('restart-file-closed')
 move(x+216,y+164);assert readstate('cu_kind',1)==0
 mclick(x+40,y+58);mclick(x+80,y+108);assert readstate('vu_trial',1)==0 and readstate('vu_apply_state',1)==0
 x,y=apply()
 move(x+412,y+18);press()
 d=Debug();assert int.from_bytes(d.read(0x4000000+(y+9)*4096+(x+401)*4,4),'little')==0x80000000;d.resume()
 move(x+220,y+130)
 d=Debug();assert int.from_bytes(d.read(0x4000000+(y+9)*4096+(x+401)*4,4),'little')==0x8000000f;d.resume()
 release();assert readstate('vu_trial',1)==1
 mclick(x+412,y+18);assert readstate('vu_trial',1)==0
 x,y=apply();mclick(x+310,y+166);time.sleep(12)
 d=Debug();assert (d.get('vu_trial',1),d.get('display_modal',1))==(0,0);assert struct.unpack('<II',d.read(0x63000+8,8))==(640,480);assert d.get('vu_cfg')!=0;d.resume();shot('view-applied-without-postboot-question')
 time.sleep(16)
 d=Debug();assert struct.unpack('<II',d.read(0x63000+8,8))==(640,480);assert d.get('vu_trial',1)==0;d.resume()
 print('PASS Apply release/cancel, EN/RU System controls, Cancel without saving, Yes reboot and no postboot question or timeout rollback',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
