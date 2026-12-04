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
 p=stage/(name+'.asm');p.write_text('cpu 186\nbits 16\norg 0x100\n'+source)
 subprocess.run([os.environ['FLOPPY_TEST_NASM'],'-f','bin',str(p),'-o',str(stage/(name+'.com'))],check=True)
 return (stage/(name+'.com')).read_bytes()
sym['com_key']=0x90001A
try:
 time.sleep(6);key('ret',14);d=Debug()
 code=assemble('cpu186',"""mov ax,-300
imul dx,ax,10
mov [2000h],dx
pushf
pop ax
and ax,0801h
mov [2002h],ax
mov ax,-300
imul dx,ax,byte 127
mov [2004h],dx
pushf
pop ax
and ax,0801h
mov [2006h],ax
mov ax,3
shl ax,3
mov [2008h],ax
mov ax,1234h
mov bx,5678h
pusha
xor ax,ax
xor bx,bx
popa
mov [200ah],ax
mov [200ch],bx
mov [200eh],sp
lds dx,[far1]
mov [2010h],dx
les bx,[far2]
mov word [es:10h],0beefh
mov ax,[es:10h]
mov [2012h],ax
mov ax,0f000h
mov es,ax
mov al,[es:0fa6eh+48*8]
mov [2014h],al
mov ah,0
int 16h
ret
far1:dw 2222h,1000h
far2:dw 10h,9000h""")
 fixture(d,'cpu186.com',code);launch(d,'cpu186.com');d.resume();time.sleep(.4);d=Debug();assert d.get('g_fault')==0;mem=d.read(0x912000,21);print('CPU186',mem.hex(),flush=True);assert mem[:4]==bytes.fromhex('48f40000');assert mem[4:8]==bytes.fromhex('2c6b0108');assert mem[8:20]==bytes.fromhex('180034127856feff2222efbe');assert mem[20]==d.read(0x971000+48*8,1)[0];d.resume();key('a');assert readstate('com_active',1)==0
 print('PASS 186 signed immediate multiply/overflow, immediate shift, PUSHA/POPA, LDS/LES, private extra buffer and font read',flush=True)
 d=Debug();code=assemble('blocks',"""mov ax,13h
int 10h
mov ax,9000h
mov es,ax
mov al,5ah
stc
mov cx,64000
.fill:mov di,cx
dec di
mov [es:di],al
loop .fill
pushf
pop ax
mov [2000h],ax
mov [2002h],di
mov [2004h],cx
mov ax,9000h
mov ds,ax
mov ax,0a000h
mov es,ax
mov cx,64000
.copy:mov di,cx
dec di
mov al,[ds:di]
mov [es:di],al
loop .copy
push cs
pop ds
mov [2006h],ax
pushf
pop ax
mov [2008h],ax
mov [200ah],di
mov [200ch],cx
mov ah,0
int 16h
ret""");fixture(d,'blocks.com',code);launch(d,'blocks.com');d.resume();time.sleep(.8);d=Debug();assert d.get('g_fault')==0;assert d.read(0x960000,64000)==b'\x5a'*64000;assert d.read(0x920000,64000)==b'\x5a'*64000;assert int.from_bytes(d.read(0x912000,2),'little')&0x8d5==0x45;assert d.read(0x912002,4)==bytes(4);assert d.read(0x912006,1)==b'\x5a';assert int.from_bytes(d.read(0x912008,2),'little')&0x8d5==0x45;assert d.read(0x91200a,4)==bytes(4);d.resume();key('a');assert readstate('com_active',1)==0
 print('PASS checked descending 64K copy/fill, all bytes, final AX/CX/DI and DEC flags/CF',flush=True)
 d=Debug();code=assemble('slices','mov ax,13h\nint 10h\nspin:jmp spin');fixture(d,'slices.com',code);launch(d,'slices.com');d.resume();time.sleep(.2);d=Debug();sym['com_tick']=0x900015;d.write(0x904018,(d.get('ticks')-2).to_bytes(4,'little'));d.write(0x9041c0,b'\0');before=d.get('g_steps');d.call('com_tick');assert d.get('g_steps')-before==1024;budget=int.from_bytes(d.read(0x90415c,4),'little');assert budget==100000-1024;assert d.read(0x9041c0,1)==b'\1';before=d.get('g_steps');d.call('com_tick');assert d.get('g_steps')-before==1024;assert int.from_bytes(d.read(0x90415c,4),'little')==budget-1024;d.resume();key('ctrl-e');key('ret');assert readstate('com_active',1)==0
 print('PASS 1024-instruction UI handoff and preserved per-tick budget across continuations',flush=True)
 d=Debug();code=assemble('speaker',"""mov ax,13h
int 10h
mov al,0b6h
out 43h,al
mov ax,1193
out 42h,al
mov al,ah
out 42h,al
in al,61h
or al,3
out 61h,al
mov ah,0
int 16h
ret""");fixture(d,'speaker.com',code);launch(d,'speaker.com');d.resume();time.sleep(.4);d=Debug();assert d.get('g_fault')==0;assert d.read(0x904282,2)==struct.pack('<H',1193);assert d.read(0x904286,1)==b'\1';sym['speaker_gate_probe']=0x2f4000;d.write(0x2f4000,bytes.fromhex('e4610fb6c083e003c3'));assert d.call('speaker_gate_probe')[0]==3;d.resume();click(776,18);d=Debug();assert d.read(0x904286,1)==b'\0';assert d.call('speaker_gate_probe')[0]==0;d.resume();click(600,576);d=Debug();assert d.read(0x904286,1)==b'\1';assert d.call('speaker_gate_probe')[0]==3;d.resume();key('ctrl-e');d=Debug();assert d.read(0x904286,1)==b'\0';assert d.call('speaker_gate_probe')[0]==0;d.resume();key('esc');d=Debug();assert d.read(0x904286,1)==b'\1';d.resume();key('a');assert readstate('com_active',1)==0;d=Debug();assert d.call('speaker_gate_probe')[0]==0;d.resume()
 print('PASS PC Speaker divisor/gate and native hardware gate; mute on minimize/System/exit and resume on restore/cancel',flush=True)



 d=Debug();code=assemble('irq',"""mov ax,2509h
mov dx,kbd
int 21h
mov ax,251ch
mov dx,timer
int 21h
mov ax,3509h
int 21h
mov [2010h],bx
mov ax,es
mov [2012h],ax
mov ah,2ch
int 21h
mov [2014h],cx
mov [2016h],dx
.wait:cmp byte [2000h],16h
jne .wait
cmp word [2002h],3
jb .wait
mov byte [2004h],1
.hold:jmp .hold
kbd:pusha
in al,60h
test al,80h
jnz .break
mov [cs:2000h],al
.break:mov al,20h
out 20h,al
popa
iret
timer:push ax
inc word [cs:2002h]
pop ax
iret""");fixture(d,'irq.com',code);launch(d,'irq.com');d.resume();key('u',.5);d=Debug();assert d.get('g_fault')==0;assert d.read(0x912000,1)==bytes([0x16]);assert int.from_bytes(d.read(0x912002,2),'little')>=3;assert d.read(0x912004,1)==b'\1';clock=d.read(0x912014,4);assert clock[1]<24 and clock[0]<60 and clock[3]<60;d.resume();d=Debug();before=int.from_bytes(d.read(0x912002,2),'little');[d.call('com_key',eax=ord('u')) for _ in range(12)];d.resume();time.sleep(.4);d=Debug();assert d.get('g_fault')==0;assert int.from_bytes(d.read(0x912002,2),'little')>before;assert d.read(0x90425C,4)==d.read(0x904260,4);d.resume();key('ctrl-e');key('ret');assert readstate('com_active',1)==0
 print('PASS virtual IRQ09/1C, raw keyboard/PIC acknowledgment, IRET, DOS vectors/time and native exit',flush=True)
 for name,body in [('romwrite','mov ax,0f000h\nmov es,ax\nmov byte [es:0fa6eh],0'),('farbound','mov bx,0fffeh\nlds dx,[bx]')]:
  d=Debug();code=assemble(name,body+'\nret');fixture(d,name+'.com',code);launch(d,name+'.com');d.resume();time.sleep(.3);assert readstate('c_dialog',1)==2;key('ret')
 print('PASS ROM write and far-pointer boundary faults remain isolated',flush=True)
 d=Debug();code=assemble('vecbad','mov bx,9000h\nmov ds,bx\nmov ax,2509h\nxor dx,dx\nint 21h\npushf\npop ax\nand ax,1\nmov [cs:2000h],ax\nmov ah,0\nint 16h\nret');fixture(d,'vecbad.com',code);launch(d,'vecbad.com');d.resume();time.sleep(.3);d=Debug();assert d.read(0x912000,2)==b'\1\0';assert d.read(0x904240,4)==bytes.fromhex('50000010');d.resume();key('a')
 for address in (0x940000,0x941000):
  d=Debug();saved=d.read(address,4);d.write(address,b'xxxx');launch(d,'cpu186.com');assert d.get('c_dialog',1)==3;d.write(address,saved);d.resume();key('ret');assert readstate('com_active',1)==0
 print('PASS invalid IRQ vector and incomplete shared extension are rejected without native execution',flush=True)

finally:
 cmd('quit');q.wait(timeout=10);log.close()
