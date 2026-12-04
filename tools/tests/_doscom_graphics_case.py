from pathlib import Path
import subprocess,time,re,shutil,socket,struct,os
from PIL import Image
import faulthandler
faulthandler.dump_traceback_later(150,repeat=True)
print('DOS COM graphics QEMU tests',flush=True)
stage=Path.cwd();out=stage/'test-native';out.mkdir(exist_ok=True)
core=b''.join(Path(n+'.bin').read_bytes() for n in ['boot','kernel32','calcsys','textsys','paintsys','filesys','boilsys','itgesys'])+Path('calendarsys.bin').read_bytes()[:8192+27*512]
Path('core.bin').write_bytes(core)
shutil.copyfile('pm.img',out/'test.img')
with (out/'test.img').open('r+b') as f:
 f.write(core);f.seek(483*512);f.write(Path('calendarsys.bin').read_bytes()[23552:38400]);f.seek(480*512);f.write(b'CMAN'+bytes(508));f.seek(482*512);f.write(b'SETG'+bytes([0,0,2,1,0,0,0,1,68,0])+bytes(498));f.seek(64*1024*1024+512);f.write(bytes(512))
log=(out/'qemu.log').open('w')
q=subprocess.Popen([os.environ['FLOPPY_TEST_QEMU'],'-display','none','-monitor','stdio','-gdb','tcp:127.0.0.1:'+os.environ['FLOPPY_TEST_PORT'],'-nic','none','-m','96','-drive','file=test.img,format=raw,if=ide,index=0'],cwd=out,stdin=subprocess.PIPE,stdout=log,stderr=log,text=True)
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
  assert int.from_bytes(bytes.fromhex(self.req('g'))[32:36],'little')==bp, 'Native call stopped before its return';assert self.req(f'z0,{bp:x},1')=='OK';result=struct.unpack('<II',self.read(0x2F0800,8));assert self.req('G'+r.hex())=='OK';return result
 def resume(self):self.req('D');self.s.close();cmd('cont');time.sleep(.1)

def shot(n):time.sleep(.5);cmd('screendump '+n+'.ppm');time.sleep(.4);Image.open(out/(n+'.ppm')).save(out/(n+'.png'))

def readstate(name,n=4):
 p=out/'state.bin';p.unlink(missing_ok=True);cmd(f'pmemsave {sym[name]:#x} {n} state.bin')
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
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,name.encode()+b'\0')
 for i in range(0,len(code),512):d.write(0x400000+i,code[i:i+512])
 r=d.call('file_write',esi=0x2F1000,ecx=len(code));assert not r[1]&1,r

def launch(d,name,args=b''):
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,name.encode()+b'\0');d.write(0x2F1100,args+b'\0');r=d.call('com_try_open',eax=0,esi=0x2F1000,edx=0x2F1100);assert not r[1]&1,r

def assemble(name,source):
 p=stage/(name+'.asm');p.write_text('cpu 8086\nbits 16\norg 0x100\n'+source)
 subprocess.run([os.environ['FLOPPY_TEST_NASM'],'-f','bin',str(p),'-o',str(stage/(name+'.com'))],check=True)
 return (stage/(name+'.com')).read_bytes()
try:
 time.sleep(6);key('ret',14);d=Debug()
 # Native DAC snapshot, independent from the virtual guest palette.
 native='bits 32\norg 0x2f2000\npushad\nmov dx,0x3c7\nxor al,al\nout dx,al\nmov dx,0x3c9\nmov edi,0x2f3000\nmov ecx,768\n.read:in al,dx\nstosb\nloop .read\npopad\nret'
 Path('dac.asm').write_text(native);subprocess.run([os.environ['FLOPPY_TEST_NASM'],'-f','bin','dac.asm','-o','dac.bin'],check=True);sym['dac']=0x2F2000;d.write(sym['dac'],Path('dac.bin').read_bytes());d.call('dac');hostpal=d.read(0x2F3000,768)
 code=assemble('palette',"""mov ax,13h
int 10h
mov ax,0a000h
mov es,ax
xor di,di
mov cx,32000
mov ax,0101h
rep stosw
; Set index 1 to bright red via virtual DAC ports.
mov dx,3c8h
mov al,1
out dx,al
inc dx
mov al,63
out dx,al
xor al,al
out dx,al
out dx,al
; Read the three components back.
mov dx,3c7h
mov al,1
out dx,al
mov dx,3c9h
in al,dx
mov [300h],al
in al,dx
mov [301h],al
in al,dx
mov [302h],al
; Virtual retrace polling must make forward progress.
mov dx,3dah
.low:in al,dx
test al,8
jnz .low
.high:in al,dx
test al,8
jz .high
; BIOS single and block DAC set/query.
mov ax,1010h
mov bx,2
mov dh,0
mov ch,63
mov cl,0
int 10h
mov ax,1015h
int 10h
mov [304h],cx
mov [306h],dx
push ds
pop es
mov ax,1012h
mov bx,3
mov cx,1
mov dx,pal
int 10h
mov ax,1017h
mov dx,308h
int 10h
mov ah,0
int 16h
; A second frame changes one pixel, not the header or toolbar.
mov ax,0a000h
mov ds,ax
mov byte [160*320+40],2
mov ah,0
int 16h
mov ax,4c00h
int 21h
pal:db 0,0,63""")
 fixture(d,'colors.com',code);launch(d,'colors.com');d.resume();time.sleep(2);move(740,100);shot('graphics-palette')
 d=Debug();assert d.get('g_fault')==0;assert d.read(0x910300,3)==bytes([63,0,0]);assert d.read(0x910304,2)==bytes([0,63]);assert d.read(0x910307,1)==bytes([0]);assert d.read(0x910308,3)==bytes([0,0,63]);d.call('dac');assert d.read(0x2F3000,768)==hostpal;assert d.read(0x904200,16).split(b'\0')[0]==b'colors';d.resume()
 before=Image.open(out/'graphics-palette.png').convert('RGB');assert before.getpixel((90,150))[0]>200;assert before.getpixel((90,150))[1]<100
 key('a');shot('graphics-one-pixel');after=Image.open(out/'graphics-one-pixel.png').convert('RGB');from PIL import ImageChops;box=ImageChops.difference(before,after).getbbox();assert box==(100,496,103,499),box
 print('PASS virtual DAC ports/readback/retrace, BIOS single/block palette, host palette unchanged and exact nearest-neighbour pixel-only update',flush=True)
 # A partial commit outside the pointer must not hide it, even briefly.
 d=Debug();assert d.get('cu_on',1)==1;d.call('frame_begin');d.put('r_x',16);d.put('r_y',300);d.put('r_w',8);d.put('r_h',1);d.put('r_c',0);d.call('fill_rect');hide=sym['cursor_hide'];assert d.req(f'Z0,{hide:x},1')=='OK';d.call('frame_end');assert d.req(f'z0,{hide:x},1')=='OK';assert d.get('cu_on',1)==1;d.call('redraw');d.resume()
 print('PASS changed pixels outside cursor do not call cursor_hide',flush=True)
 # File/Help, held press cancellation, System cancel and minimize/restore.
 click(130,58);shot('graphics-help');key('esc');move(30,58);down();shot('graphics-file-held');move(300,100);up();assert readstate('c_menu',1)==0
 click(30,58);click(50,102);assert readstate('c_dialog',1)==1;shot('graphics-system');key('esc');assert readstate('c_dialog',1)==0
 click(776,18);assert readstate('com_paused',1)==1;shot('graphics-minimized');click(600,576);assert readstate('com_paused',1)==0;shot('graphics-restored');assert Image.open(out/'graphics-restored.png').convert('RGB').getpixel((100,496))==after.getpixel((100,496))
 key('a');assert readstate('com_active',1)==0
 print('PASS graphic File/Help and native button cancel, System cancel, minimize/restore and normal return',flush=True)
 # Reject writes outside the private VGA aperture and unrelated hardware ports.
 for name,body in [('badport','mov dx,1f0h\nout dx,al'),('badvga','mov ax,0b000h\nmov ds,ax\nmov byte [0],1'),('wordedge','mov ax,0a000h\nmov es,ax\nmov word [es:0ffffh],1')]:
  d=Debug();code=assemble(name,'mov ax,13h\nint 10h\n'+body+'\nret');fixture(d,name+'.com',code);launch(d,name+'.com');d.resume();time.sleep(.4);assert readstate('c_dialog',1)==2;key('ret');assert readstate('com_active',1)==0
 print('PASS graphics memory bounds and forbidden host I/O stop safely',flush=True)
 d=Debug();code=assemble('modes',"""mov ax,13h
int 10h
mov ax,0a000h
mov es,ax
mov byte [es:0],12
mov ax,93h
int 10h
mov ax,0d00h
xor cx,cx
xor dx,dx
int 10h
mov [300h],al
mov ax,0c0ah
mov cx,319
mov dx,199
int 10h
mov ax,0d00h
int 10h
mov [301h],al
mov ax,0f00h
int 10h
mov [302h],ax
mov ah,0
int 16h
mov ax,3
int 10h
mov ax,0f00h
int 10h
mov [304h],ax
mov ah,0
int 16h
ret""");fixture(d,'hello.com',code);launch(d,'hello.com');d.resume();time.sleep(.6);shot('graphics-mode13')
 d=Debug();assert d.get('g_fault')==0;assert d.read(0x910300,4)==bytes([12,10,19,40]);assert d.read(0x904200,16).split(b'\0')[0]==b'hello';d.resume();key('a');shot('graphics-back-to-text');d=Debug();assert d.read(0x910304,2)==bytes([3,80]);d.resume();key('a');assert readstate('com_active',1)==0
 print('PASS BIOS pixel bounds/readback, no-clear mode13, mode queries, title without extension and return to text mode',flush=True)

 # Exiting after a VRAM write in the same execution slice must not repaint
 # the old game over the restored desktop.
 shot('graphics-host-before-exit');host=Image.open(out/'graphics-host-before-exit.png').convert('RGB').crop((80,140,720,540))
 d=Debug();code=assemble('fastout','mov ax,13h\nint 10h\nmov ah,0\nint 16h\nmov ax,0a000h\nmov ds,ax\nmov byte [0],14\nmov ax,4c00h\nint 21h');fixture(d,'fastout.com',code);launch(d,'fastout.com');d.resume();time.sleep(.4);key('a');assert readstate('com_active',1)==0;shot('graphics-host-after-exit');assert Image.open(out/'graphics-host-after-exit.png').convert('RGB').crop((80,140,720,540)).tobytes()==host.tobytes()
 print('PASS final VRAM write plus immediate DOS exit restores host without stale graphic overlay',flush=True)

 d=Debug();code=assemble('fresh','mov ax,93h\nint 10h\nmov ax,0a000h\nmov es,ax\nmov al,[es:0]\nmov [300h],al\nmov ah,0\nint 16h\nret');fixture(d,'fresh.com',code);launch(d,'fresh.com');d.resume();time.sleep(.4);d=Debug();assert d.get('g_fault')==0;assert d.read(0x910300,1)==b'\0';d.resume();key('a');assert readstate('com_active',1)==0
 print('PASS fresh guest cannot retain the preceding program video memory through no-clear mode',flush=True)

finally:
 cmd('quit');q.wait(timeout=10);log.close()
