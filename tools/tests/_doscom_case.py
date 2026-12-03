from pathlib import Path
import subprocess,time,re,shutil,socket,struct,os
from PIL import Image
import faulthandler
faulthandler.dump_traceback_later(150,repeat=True)
print('DOS COM QEMU regression tests',flush=True)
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
  assert self.req(f'z0,{bp:x},1')=='OK';result=struct.unpack('<II',self.read(0x2F0800,8));assert self.req('G'+r.hex())=='OK';return result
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
 time.sleep(6);key('ret',13);d=Debug();assert d.read(0x900000,4)==b'FCOM',d.read(0x900000,32)
 code=assemble('hello',"mov dx,msg\nmov ah,9\nint 21h\nmov ah,1\nint 21h\nmov ax,4c00h\nint 21h\nmsg db 'Hello from DOS! Press a key.$'")
 fixture(d,'hello.com',code);launch(d,'hello.com');d.resume();time.sleep(1)
 d=Debug();print('state',d.get('com_active',1),d.get('g_wait',1),d.get('c_dialog',1),hex(d.get('G_IP',2)),d.read(0x905000,80),flush=True);d.resume();shot('hello')
 assert readstate('g_wait',1)==1;assert readstate('c_dialog',1)==0;assert readstate('com_active',1)==1
 key('a',1);assert readstate('com_active',1)==0
 print('PASS DOS print, keyboard echo, normal exit',flush=True)
 d=Debug()
 code=assemble('check',r"""
 mov ax,7fffh
 add ax,1
 jno fail
 cmp ax,8000h
 jne fail
 mov bx,0ffffh
 stc
 inc bx
 jnc fail
 test bx,bx
 jnz fail
 mov al,80h
 mov cl,1
 sar al,cl
 cmp al,0c0h
 jne fail
 mov ax,1234
 mov bx,10
 xor dx,dx
 div bx
 cmp ax,123
 jne fail
 cmp dx,4
 jne fail
 mov ax,-123
 cwd
 mov bx,10
 idiv bx
 cmp ax,-12
 jne fail
 cmp dx,-3
 jne fail
 mov al,-3
 mov bl,4
 imul bl
 cmp ax,-12
 jne fail
 mov ax,123
 mov bx,10
 mul bx
 cmp ax,1230
 jne fail
 mov ax,4444h
 push ax
 xor ax,ax
 pop bx
 cmp bx,4444h
 jne fail
 call subroutine
 mov si,msg
 mov di,copy
 mov cx,5
 cld
 rep movsb
 mov si,copy
 lodsw
 cmp ax,4150h
 jne fail
 mov dx,copy
 mov ah,9
 int 21h
 mov ah,8
 int 21h
 ret
 subroutine:
 mov word [marker],0beefh
 ret
 fail:mov dx,bad
 mov ah,9
 int 21h
 mov ah,8
 int 21h
 ret
 msg db 'PASS$'
 bad db 'FAIL$'
 copy times 8 db 0
 marker dw 0
 """)
 fixture(d,'check.com',code);launch(d,'check.com');d.resume();time.sleep(.7)
 d=Debug();assert d.get('c_dialog',1)==0,(hex(d.get('G_IP',2)),d.get('g_fault',1));assert d.read(0x905000,4)==b'PASS',d.read(0x905000,40);d.resume();key('a',.6)
 print('PASS 8086 arithmetic/flags, multiply/divide, shifts, ModRM, stack, call/ret, REP strings',flush=True)
 d=Debug();code=assemble('args',"mov si,81h\nxor cx,cx\nmov cl,[80h]\nagain:lodsb\nmov dl,al\nmov ah,2\nint 21h\nloop again\nmov ah,8\nint 21h\nret")
 fixture(d,'args.com',code);launch(d,'args.com',b'one two');d.resume();time.sleep(.6);d=Debug();assert d.read(0x905000,8)==b' one two';assert d.read(0x910080,10)==b'\x08 one two\r';d.resume();key('a',.6)
 print('PASS DOS command tail with multiple arguments and PSP',flush=True)
 # Infinite guest loop must yield to native keyboard/mouse and remain paused.
 d=Debug();code=assemble('spin','inc word [300h]\njmp $-4');fixture(d,'spin.com',code);launch(d,'spin.com');d.resume();time.sleep(.5)
 click(775,18);assert readstate('com_paused',1)==1
 d=Debug();d.call('files_open');d.call('files_draw');d.call('cursor_show');d.resume();shot('com-paused-over-file-repaint')
 steps=readstate('g_steps');time.sleep(.5);assert readstate('g_steps')==steps;shot('com-minimized')
 click(630,575);assert readstate('com_paused',1)==0;time.sleep(.3);assert readstate('g_steps')>steps
 key('ctrl-e');assert readstate('c_dialog',1)==1;shot('com-close-question')
 key('esc');assert readstate('com_active',1)==1;assert readstate('c_dialog',1)==0
 key('ctrl-e');click(500,376);assert readstate('com_active',1)==0
 print('PASS endless loop yields; minimize pauses, restore resumes, System confirms exit',flush=True)
 d=Debug();code=assemble('bad','mov ax,0\nmov ds,ax\nmov al,[0]');fixture(d,'bad.com',code);launch(d,'bad.com');d.resume();time.sleep(.4);assert readstate('c_dialog',1)==2;assert readstate('com_active',1)==1;shot('com-unsupported');key('ret');assert readstate('com_active',1)==0
 d=Debug();code=assemble('zero','mov ax,1\nxor bx,bx\ndiv bx');fixture(d,'zero.com',code);launch(d,'zero.com');d.resume();time.sleep(.3);assert readstate('c_dialog',1)==2;key('ret')
 print('PASS invalid guest address and divide-by-zero stop safely in System',flush=True)
 d=Debug();fixture(d,'empty.com',b'');launch(d,'empty.com');d.resume();assert readstate('c_dialog',1)==3;key('ret')
 # Exercise existing app command dispatch, not just the loader API.
 d=Debug();d.call('tr_open');d.put('tr_dsk',0,1);d.put('tr_fs3par',0,2);d.write(0x2F1000,b'args.com from terminal\0');d.put('tr_arg',0x2F1000);d.call('cmd_run');d.resume();time.sleep(.5)
 d=Debug();assert d.get('com_active',1)==1;assert d.read(0x905000,14)==b' from terminal';d.resume();key('a',.5)
 assert readstate('d2_tr',1)==1
 d=Debug();d.put('tv_active',1,1);d.write(0x2F1000,b'args.com from tvos\0');d.put('tr_arg',0x2F1000);d.call('tv_run',esi=0x2F1000);d.resume();time.sleep(.4)
 d=Debug();assert d.get('com_active',1)==1;assert d.read(0x905000,10)==b' from tvos';d.resume();key('a',.6);assert readstate('tv_active',1)==1
 d=Debug();d.put('tv_active',0,1);d.call('files_open');d.call('files_press',eax=150);d.call('files_list');i=selectfile(d,'hello.com');d.put('fl_sel',i,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80+i);d.resume();time.sleep(.5);assert readstate('com_active',1)==1;key('a',.6);assert readstate('d2_files',1)==1
 print('PASS run with arguments in FloTerm/TVOS and FloFile double-click dispatch; return to prior context',flush=True)

 d=Debug();code=assemble('keys','mov ah,1\nint 21h\nmov [300h],al\nint 21h\nmov [301h],al\nmov ah,8\nint 21h\nret');fixture(d,'keys.com',code);launch(d,'keys.com');d.resume();time.sleep(.3);key('a');key('b');d=Debug();assert d.read(0x910300,2)==b'ab';d.resume();key('c',.4);assert readstate('com_active',1)==0
 d=Debug();code=assemble('line','mov dx,buf\nmov ah,0ah\nint 21h\nmov ah,8\nint 21h\nret\nbuf db 6,0\ntimes 6 db 0');fixture(d,'line.com',code);launch(d,'line.com');d.resume();time.sleep(.2)
 for k in ['a','b','c','backspace','d','ret']:key(k,.18)
 d=Debug();ptr=int.from_bytes(d.read(0x904014,4),'little');assert d.read(ptr,6)==b'\x06\x03abd\r',d.read(ptr,8);d.resume();key('a',.4)
 print('PASS repeated DOS character reads preserve AH; buffered input, Backspace and Enter',flush=True)
 d=Debug();launch(d,'hello.com');d.resume();time.sleep(.3)
 move(785,110);assert readstate('cu_kind',1)==1;down();assert readstate('c_top')==0;move(500,580);assert readstate('cu_kind',1)==1;assert readstate('c_top')==11;up()
 move(100,552);down();move(770,400);assert readstate('cu_kind',1)==1;assert readstate('c_left')==32;up()
 d=Debug();d.put('c_top',0);d.put('c_left',0);d.call('redraw');d.resume()
 move(40,60);down();assert readstate('c_menu',1)==0;shot('com-file-held');move(400,60);up();assert readstate('c_menu',1)==0
 click(40,60);assert readstate('c_menu',1)==1;click(120,102);assert readstate('c_dialog',1)==1;click(300,376);assert readstate('c_dialog',1)==0
 click(130,60);shot('com-help');key('a');assert readstate('com_active',1)==1
 d=Debug();d.put('ui_ru',1,1);d.call('redraw');d.resume();key('ctrl-e');shot('com-system-ru');key('ret');assert readstate('com_active',1)==0
 print('PASS native button press/cancel, File/Help, scrollbar drag with hand outside, Russian System',flush=True)
 d=Debug();launch(d,'args.com',b'a'*125);d.resume();time.sleep(.3);assert readstate('c_dialog',1)==0;key('a',.4)
 d=Debug();launch(d,'args.com',b'a'*126);d.resume();assert readstate('c_dialog',1)==3;key('ret')
 print('PASS maximum PSP command tail accepted; overflow rejected before guest loading',flush=True)

 d=Debug();d.put('ui_ru',0,1);code=assemble('bios','xor ax,ax\nint 16h\nmov [300h],ax\nxor ax,ax\nint 16h\nmov [302h],ax\nmov ah,8\nint 21h\nret');fixture(d,'bios.com',code);launch(d,'bios.com');d.resume();time.sleep(.3);key('a');key('up');d=Debug();assert d.read(0x910300,4)==b'a\x1e\x00\x48',d.read(0x910300,4);d.resume();key('a',.4)
 # The interpreter must consume already queued keyboard input too.
 d=Debug();code=assemble('queued','mov cx,20000\nagain:loop again\nmov ah,8\nint 21h\nmov [300h],al\nmov ah,8\nint 21h\nret');fixture(d,'queued.com',code);launch(d,'queued.com');d.resume();key('z',1);d=Debug();assert d.read(0x910300,1)==b'z';d.resume();key('a',.4)
 print('PASS BIOS ASCII/scan pairs, arrow input and queued DOS input',flush=True)

 d=Debug();d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,b'dosfolder\0');d.call('dir_mkdir',esi=0x2F1000);d.call('dir_find',esi=0x2F1000);folder=d.call('dir_last_id')[0]
 code=assemble('nested','mov ah,8\nint 21h\nret');d.put('fs3_folder_id',folder);d.write(0x2F1000,b'nested.com\0');d.write(0x400000,code);assert not d.call('file_write',esi=0x2F1000,ecx=len(code))[1]&1
 d.call('files_open');d.put('fl_disk',0,1);d.put('fl_view',1,1);d.put('fl_fs3parent',folder,2);d.call('files_list');i=selectfile(d,'nested.com');d.put('fl_insys',1,1);d.put('fl_sel',i,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80+i);d.resume();time.sleep(.4);assert readstate('com_active',1)==1;assert readstate('c_dialog',1)==0;key('a',.4)
 d=Debug();d.put('fx_mode',1,1);d.write(sym['fx_query'],b'nested.com\0');d.put('fx_qlen',10,1);d.call('fx_collect');n=d.get('fx_count');assert n>=1
 rows=[d.read(0x290000+i*32,32) for i in range(n)];i=next(i for i,row in enumerate(rows) if int.from_bytes(row[24:26],'little')==folder);d.put('fx_selected',i);d.call('fx_open_result');d.resume();time.sleep(.3);assert readstate('com_active',1)==1;assert readstate('c_dialog',1)==0;key('a',.4)
 print('PASS nested directory parent retained in regular/protected and search-result dispatch',flush=True)

 d=Debug();d.put('ui_ru',1,1);ext=Path('calendarsys.bin').read_bytes()[8192:8192+27*512];help_ptr=0x900000+ext.index(b'Help\0');exit_ptr=0x900000+ext.index(b'Exit\0')
 sym['probe']=0x2F2000;d.write(sym['probe'],b'\xe8'+struct.pack('<i',sym['strlen']-(sym['probe']+5))+b'\x89\xc8\xc3');assert d.call('probe',esi=help_ptr)[0]==6;assert d.call('probe',esi=exit_ptr)[0]==5;assert d.call('probe',esi=sym['s_hp_help'])[0]==6;d.resume()
 print('PASS high-address COM UI strings and existing kernel labels translate correctly',flush=True)

except BaseException:
 cmd('stop');cmd('info registers');cmd('screendump failure.ppm');time.sleep(.4);raise
finally:
 cmd('quit');q.wait(timeout=10);log.close()
