from pathlib import Path
import subprocess,time,re,shutil,socket,struct,os
from PIL import Image
import faulthandler
faulthandler.dump_traceback_later(150,repeat=True)
print('Input disk I QEMU tests',flush=True)
stage=Path.cwd();out=stage/'test-native';out.mkdir(exist_ok=True)
core=b''.join(Path(n+'.bin').read_bytes() for n in ['boot','kernel32','calcsys','textsys','paintsys','filesys','boilsys','itgesys'])+Path('calendarsys.bin').read_bytes()[:8192+27*512]
Path('core.bin').write_bytes(core)
shutil.copyfile('pm.img',out/'test.img')
with (out/'test.img').open('r+b') as f:
 f.write(core);f.seek(483*512);f.write(Path('calendarsys.bin').read_bytes()[23552:38400]);f.seek(480*512);f.write(b'CMAN'+bytes(508));f.seek(482*512);f.write(b'SETG'+bytes([0,0,2,1,0,0,0,1,68,0])+bytes(498));f.seek(64*1024*1024+512);f.write(bytes(512))
log=(out/'qemu.log').open('w')
case=stage/'launcher with spaces'
case.mkdir(exist_ok=True)
shutil.copyfile(stage/'run.bat',case/'run.bat')
shutil.copyfile(out/'test.img',case/'pm.img')
shutil.copytree(stage/'exchange',case/'exchange',dirs_exist_ok=True)
with (case/'disk_o.img').open('wb') as stream:stream.truncate(64*1024*1024)
(case/'disk_i.img').write_bytes(b'Old native I image - must never be touched')
(case/'fat12.img').write_bytes(b'Obsolete input image - must be ignored')
shim=case/'qemu-headless.cmd'
shim.write_text('@echo off\n"'+os.environ['FLOPPY_TEST_QEMU']+'" -display none -monitor stdio -gdb tcp:127.0.0.1:'+os.environ['FLOPPY_TEST_PORT']+' -nic none -m 96 %*\n',encoding='utf-8')
q=subprocess.Popen(['cmd.exe','/d','/c','run.bat'],cwd=case,env=dict(os.environ,QEMU=str(shim),FLOPPY_AUDIO_DRIVER=os.environ.get('FLOPPY_AUDIO_DRIVER','none')),stdin=subprocess.PIPE,stdout=log,stderr=log,text=True)

def cmd(s):q.stdin.write(s+'\n');q.stdin.flush()
def key(s,wait=.3):cmd('sendkey '+s+' 70');time.sleep(wait)

def symbols(file,base):
 lines=Path(file).read_text(encoding='utf-8-sig').splitlines();result={}
 for i,l in enumerate(lines):
  l=l.split(';',1)[0]
  m=re.search(r'(?:<\d+>\s+|\s)([A-Za-z_]\w*)(?::|\s+(?:db|dw|dd|times)\b)',l)
  if not m:continue
  a=re.search(r'\b([0-9A-F]{8})\b',l)
  if not a:
   for later in lines[i+1:]:
    a=re.search(r'\b([0-9A-F]{8})\b',later)
    if a:break
  if a:result.setdefault(m[1],int(a[1],16)+base)
 return result
sym=symbols('kernel32.lst',0x10000)|symbols('filesys.lst',0x42000)
ki=0
for line in Path('src/include/kapilist.inc').read_text(encoding='utf-8-sig').splitlines():
 m=re.match(r'KAPI\s+(\w+)',line)
 if m:sym.setdefault(m[1],0x10010+ki*5);ki+=1
off=0x10200
for l in Path('src/include/kvarlist.inc').read_text(encoding='utf-8-sig').splitlines():
 m=re.match(r'KV([DBS])\s+(\w+),\s*(\w+)',l)
 if m:sym[m[2]]=off;off+=4 if m[1]=='D' else 1 if m[1]=='B' else int(m[3],0)
sym.update({n:0x42100+off for n,off in [('d2_files',0),('d2_err',1),('d2_nm',2),('fl_cnt',3),('fl_scr',4),('fx_modal',44),('fx_count',12),('fx_scroll',16),('fx_visible',20),('fx_mode',24),('fx_sbo',28)]})
class Debug:
 def __init__(self):
  cmd('stop');time.sleep(.1);self.s=socket.create_connection(('127.0.0.1',int(os.environ['FLOPPY_TEST_PORT'])));self.s.setsockopt(socket.IPPROTO_TCP,socket.TCP_NODELAY,1);self.s.settimeout(45);self.req('?')
  # Native filesystem APIs are non-reentrant. Pause only between events,
  # never in a background redraw/mount that the debug call could overwrite.
  kernel=Path('kernel32.bin').read_bytes();idle=0x10000+kernel.index(b'\xf4',sym['desktop_loop']-0x10000)
  assert self.req(f'Z0,{idle:x},1')=='OK';reply=self.req('c');assert reply.startswith('T05'),reply
  assert self.req(f'z0,{idle:x},1')=='OK'
 def recv(self):
  while self.s.recv(1)!=b'$':pass
  data=b''
  while (b:=self.s.recv(1))!=b'#':data+=b
  self.s.recv(2);self.s.sendall(b'+');return data.decode()
 def req(self,s):
  b=s.encode();self.s.sendall(b'$'+b+b'#'+f'{sum(b)%256:02x}'.encode());return self.recv()
 def read(self,a,n):return b''.join(bytes.fromhex(self.req(f'm{a+i:x},{min(1024,n-i):x}')) for i in range(0,n,1024))
 def write(self,a,b):assert self.req(f'M{a:x},{len(b):x}:'+b.hex())=='OK'
 def get(self,n,size=4):return int.from_bytes(self.read(sym[n],size),'little')
 def put(self,n,v,size=4):self.write(sym[n],v.to_bytes(size,'little'))
 def call(self,n,**args):
  r=bytearray.fromhex(self.req('g'));changed=bytearray(r)
  for reg,v in args.items():struct.pack_into('<I',changed,['eax','ecx','edx','ebx','esp','ebp','esi','edi'].index(reg)*4,v)
  # Preserve the interrupted execution state and report the function flags.
  code=b'\x9c\x60\xe8'+struct.pack('<i',sym[n]-(0x2F0000+7))+b'\xa3'+struct.pack('<I',0x2F0800)+b'\x9c\x8f\x05'+struct.pack('<I',0x2F0804)+b'\x61\x9d\xcc'
  self.write(0x2F0000,code);bp=0x2F0000+len(code)-1;assert self.req(f'Z0,{bp:x},1')=='OK';struct.pack_into('<I',changed,8*4,0x2F0000)
  assert self.req('G'+changed.hex())=='OK';reply=self.req('c');assert reply.startswith('T05'),(n,reply)
  assert int.from_bytes(bytes.fromhex(self.req('g'))[32:36],'little')==bp, 'Native call stopped before return';assert self.req(f'z0,{bp:x},1')=='OK';result=struct.unpack('<II',self.read(0x2F0800,8));assert self.req('G'+r.hex())=='OK';return result
 def resume(self):self.req('D');self.s.close();cmd('cont');time.sleep(.1)

def shot(n):time.sleep(.5);cmd('screendump '+chr(34)+str(out/(n+'.ppm')).replace(chr(92),'/')+chr(34));time.sleep(.4);Image.open(out/(n+'.ppm')).save(out/(n+'.png'))

def readstate(name,n=4):
 p=out/'state.bin';p.unlink(missing_ok=True);cmd(f'pmemsave {sym[name]:#x} {n} '+chr(34)+p.as_posix()+chr(34))
 for i in range(100):
  if p.exists() and p.stat().st_size==n:return int.from_bytes(p.read_bytes(),'little')
  time.sleep(.01)
 raise AssertionError(name)
def move(x,y):
 cx=readstate('m_x');cy=readstate('m_y')
 while (cx,cy)!=(x,y):
  dx=max(-40,min(40,x-cx));dy=max(-40,min(40,y-cy));cmd(f'mouse_move {dx} {dy}');time.sleep(.035);cx+=dx;cy+=dy
 time.sleep(.10)
def down():cmd('mouse_button 1');time.sleep(.18)
def up():cmd('mouse_button 0');time.sleep(.25)
def click(x,y):move(x,y);down();up()
def right(x,y):move(x,y);cmd('mouse_button 2');time.sleep(.13);cmd('mouse_button 0');time.sleep(.25)
def allnames(d):
 return [d.read(0x290000+i*32,16).split(b'\0')[0].decode('cp1251') for i in range(d.get('fx_count'))]
def selectfile(d,n):
 names=[d.read(sym['fl_names']+i*16,16).split(b'\0')[0].decode('cp1251') for i in range(d.get('fl_cnt',1))]
 return names.index(n)
def type_name(n):
 key('ctrl-a')
 for c in n:key('dot' if c=='.' else c,.16)
 time.sleep(.3)
sym.update({'com_try_open':sym['com_try_open'],'com_active':0x904000,'com_paused':0x904001,'c_dialog':0x904002,'c_menu':0x904003,'c_press':0x904004,'c_top':0x904008,'c_left':0x90400C,'G_AX':0x904100,'G_IP':0x904118,'g_wait':0x904148,'g_fault':0x904144,'g_steps':0x904160,'c_open':0x900010})
def fixture(d,name,code):
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',1);d.write(0x2F1000,name.encode()+b'\0')
 for i in range(0,len(code),512):d.write(0x400000+i,code[i:i+512])
 r=d.call('file_write',esi=0x2F1000,ecx=len(code));assert not r[1]&1,r

def launch(d,name,args=b''):
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',1);d.write(0x2F1000,name.encode()+b'\0');d.write(0x2F1100,args+b'\0');r=d.call('com_try_open',eax=0,esi=0x2F1000,edx=0x2F1100);assert not r[1]&1,r

def assemble(name,source):
 p=stage/(name+'.asm');p.write_text('cpu 8086\nbits 16\norg 0x100\n'+source)
 subprocess.run([os.environ['FLOPPY_TEST_NASM'],'-f','bin',str(p),'-o',str(stage/(name+'.com'))],check=True)
 return (stage/(name+'.com')).read_bytes()
try:
 time.sleep(6);key('ret',14);d=Debug();d.call('files_open');d.call('files_press',eax=152);d.put('fl_sel',0,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80);names=[d.read(sym['fl_names']+i*16,16).split(b'\0')[0].decode('cp1251').lower() for i in range(d.get('fl_cnt',1))];i=names.index('snake.com');assert d.read(sym['fl_names']+i*16,16).split(b'\0')[0]==b'snake.com';d.put('fl_sel',i,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80+i);d.resume();time.sleep(2);shot('snake-running')
 d=Debug();assert d.get('g_fault')==0;assert d.get('c_dialog',1)==0;print('initial direction',d.read(0x910bcb,1).hex(),'head',d.read(0x9109e7,4).hex(),'vectors',d.read(0x904240,8).hex(),flush=True);d.resume()
 for name,want in [('right',4),('up',1),('left',3)]:
  key(name,.15);d=Debug();print(name,'direction',d.read(0x910bcb,1).hex(),'head',d.read(0x9109e7,4).hex(),'IRQ',d.read(0x904248,4).hex(),flush=True);assert d.get('g_fault')==0;assert d.read(0x910bcb,1)==bytes([want]);d.resume()
 key('down',.1);d=Debug();starthead=int.from_bytes(d.read(0x9109e9,2),'little');startticks=d.get('ticks');d.resume();time.sleep(.6);d=Debug();endhead=int.from_bytes(d.read(0x9109e9,2),'little');print('Snake movement in 0.6 seconds:',endhead-starthead,'pixels; host ticks:',d.get('ticks')-startticks,flush=True);assert 10<=endhead-starthead<=45;assert d.get('g_fault')==0;d.resume();key('esc',.05);assert readstate('com_active',1)==1;assert readstate('c_dialog',1)==0
 key('ctrl-e');assert readstate('c_dialog',1)==1;shot('snake-exit-confirmation');top=Image.open(out/'snake-exit-confirmation.png').crop((8,42,88,76)).tobytes();move(245,252);down();shot('system-file-held');assert Image.open(out/'system-file-held.png').crop((8,42,88,76)).tobytes()==top;up();shot('system-file-open');assert Image.open(out/'system-file-open.png').crop((8,42,88,76)).tobytes()==top;click(245,252);move(350,210);down();move(470,280);d=Debug();assert d.read(0x9041b0,8)==struct.pack('<II',208,192), 'Window moved before release';preview_x,preview_y=struct.unpack('<II',d.read(0x9041cc,8));assert preview_x>=280 and preview_y>=230;assert preview_x%8==0 and preview_y%2==0;assert d.read(0x9041d4,1)==b'\1';assert d.get('cu_kind',1)==9;d.resume();shot('system-outline-dragging');up();d=Debug();assert d.read(0x9041d4,1)==b'\0';dialog_x,dialog_y=struct.unpack('<II',d.read(0x9041b0,8));assert (dialog_x,dialog_y)==(preview_x,preview_y);assert 280<=dialog_x<=408 and 230<=dialog_y<=376,(dialog_x,dialog_y);assert d.get('c_dialog',1)==1;d.resume();shot('snake-system-dragged');move(dialog_x+22,dialog_y+18);down();move(dialog_x+62,dialog_y+48);d=Debug();assert d.read(0x9041d4,1)==b'\1';assert d.read(0x9041b0,8)==struct.pack('<II',dialog_x,dialog_y);d.resume();key('esc');up();d=Debug();assert d.read(0x9041d4,1)==b'\0';assert d.read(0x9041b0,8)==struct.pack('<II',dialog_x,dialog_y);assert d.get('c_dialog',1)==1;d.resume();shot('system-drag-cancelled');move(dialog_x+22,dialog_y+18);down();d=Debug();assert d.get('c_press',1)==0;sym['com_mouse']=0x90001f;paint=sym['redraw'];assert d.req(f'Z0,{paint:x},1')=='OK';d.call('com_mouse',eax=1,edx=0);assert d.req(f'z0,{paint:x},1')=='OK';before=d.get('g_steps');d.resume();time.sleep(.2);up();assert readstate('g_steps')==before, 'Game ran while modal';click(dialog_x+72,dialog_y+183);assert readstate('c_dialog',1)==0, 'Moved Cancel failed';assert readstate('com_active',1)==1, 'Moved Cancel closed guest';key('right',.05);key('ctrl-e');assert readstate('c_dialog',1)==1, 'Reopening question failed';key('esc');assert readstate('com_active',1)==1;assert readstate('c_dialog',1)==0
 key('ctrl-e');assert readstate('c_dialog',1)==1;key('ret');assert readstate('com_active',1)==0;assert readstate('d2_files',1)==1;assert readstate('fl_disk',1)==2;assert readstate('fl_fs3parent',2)==1
 d=Debug();d.put('fl_sel',i,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80+i);d.resume();time.sleep(.6);assert readstate('com_active',1)==1;assert readstate('c_dialog',1)==0
 click(40,58);assert readstate('c_menu',1)==1;shot('snake-file-menu');menu=Image.open(out/'snake-file-menu.png').crop((8,82,240,124)).tobytes();time.sleep(.4);shot('snake-file-menu-later');assert Image.open(out/'snake-file-menu-later.png').crop((8,82,240,124)).tobytes()==menu;click(70,102);assert readstate('c_dialog',1)==1;key('ret');assert readstate('com_active',1)==0;assert readstate('d2_files',1)==1;assert readstate('fl_fs3parent',2)==1;shot('snake-exited');print('PASS Snake runs and steers; Esc keeps game open and cancels confirmation; Ctrl+E and native File/Exit close after confirmation',flush=True)
 d=Debug();d.put('fl_sel',i,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80+i);d.resume();time.sleep(.6);key('up',.1);sym['speaker_live']=0x904286
 for attempt in range(120):
  if readstate('speaker_live',1)==1:break
  time.sleep(.025)
 else:raise AssertionError('No collision tone')
 d=Debug();assert d.get('g_fault')==0;assert d.get('c_dialog',1)==0;assert d.read(0x9109e0,1)==b'\2';d.resume();time.sleep(.25);key('ctrl-e');d=Debug();assert d.get('c_dialog',1)==1;assert d.read(0x904286,1)==b'\0';d.resume();key('esc');time.sleep(3);d=Debug();assert d.get('g_fault')==0;assert d.get('c_dialog',1)==0;assert d.read(0x904280,1)==b'\0';assert d.read(0x904286,1)==b'\0';d.resume();sym['snake_lives']=0x9109e0
 for lives in (1,0):
  key('up',.1)
  for attempt in range(160):
   if readstate('snake_lives',1)==lives:break
   time.sleep(.025)
  else:raise AssertionError(('No life loss',lives))
  time.sleep(2.5);d=Debug();assert d.get('g_fault')==0;assert d.get('c_dialog',1)==0;d.resume()
 key('spc',1);assert readstate('com_active',1)==0;assert readstate('d2_files',1)==1
 print('PASS System File leaves game File unchanged; all three deaths and game over without DOS fault; PC Speaker mutes for question and stops after collision/exit',flush=True)
finally:
 if q.poll() is None:cmd('quit')
 q.wait(timeout=10);log.close()
