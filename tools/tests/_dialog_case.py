from pathlib import Path
import os,sys,time,json,re,socket,subprocess,struct
from PIL import Image

stage=Path.cwd();out=stage/'test-dialogs';out.mkdir(exist_ok=True)
with Path('pm.img').open('r+b') as image:
    image.seek(512);image.write(Path('kernel32.bin').read_bytes())
    image.seek(482*512+8);image.write(bytes([int(os.environ.get('FLOPPY_TEST_RU','0'))]))
    image.seek(482*512+10);image.write(b'\0\1')
    image.seek(64*1024*1024+512);image.write(bytes(512))
with socket.socket() as temp:temp.bind(('127.0.0.1',0));port=temp.getsockname()[1]
os.environ['FLOPPY_TEST_PORT']=str(port)
log=(out/'qemu.log').open('w')
q=subprocess.Popen([os.environ['FLOPPY_TEST_QEMU'],'-display','none','-m','96','-nic','none','-vga','std','-monitor','stdio','-gdb',f'tcp:127.0.0.1:{port}','-drive','file=pm.img,format=raw,if=ide,index=0','-drive','file=disk_o.img,format=raw,if=ide,index=1'],stdin=subprocess.PIPE,stdout=log,stderr=log,text=True,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
def cmd(s):q.stdin.write(s+'\n');q.stdin.flush()
def key(s,wait=.14):cmd('sendkey '+s+' 40');time.sleep(wait)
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

sym=symbols('kernel32.lst',0x10000)|symbols('textsys.lst',0x34000)
off=0x10200
for line in Path('src/include/kvarlist.inc').read_text(encoding='utf-8-sig').splitlines():
    match=re.match(r'KV([DBS])\s+(\w+),\s*(\w+)',line)
    if match:
        sym[match[2]]=off
        off+=4 if match[1]=='D' else 1 if match[1]=='B' else int(match[3],0)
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


def readstate(name,n=4):
    p=out/'state.bin';p.unlink(missing_ok=True)
    cmd(f'pmemsave {sym[name]:#x} {n} "{p.as_posix()}"')
    for i in range(150):
        if p.exists() and p.stat().st_size==n:return int.from_bytes(p.read_bytes(),'little')
        time.sleep(.01)
    raise AssertionError(name)
def move(x,y):
    cx=readstate('m_x');cy=readstate('m_y')
    while (cx,cy)!=(x,y):
        dx=max(-40,min(40,x-cx));dy=max(-40,min(40,y-cy));cmd(f'mouse_move {dx} {dy}');time.sleep(.025);cx+=dx;cy+=dy
    time.sleep(.06)
def down():
    cmd('mouse_button 1');time.sleep(.16)
    limit=time.monotonic()+3
    while readstate('btn_old',1)!=1:
        if time.monotonic()>limit:raise RuntimeError('Mouse press not processed')
        time.sleep(.02)
def up():
    cmd('mouse_button 0');time.sleep(.16)
    limit=time.monotonic()+3
    while readstate('btn_old',1)!=0:
        if time.monotonic()>limit:raise RuntimeError('Mouse release not processed')
        time.sleep(.02)
def click(x,y):move(x,y);down();up()
def shot(n):
    p=out/(n+'.ppm');cmd('screendump "'+p.as_posix()+'"')
    for i in range(200):
        try:
            with Image.open(p) as im:im.load();im.save(out/(n+'.png'))
            p.unlink();return
        except (OSError,FileNotFoundError):time.sleep(.01)
    raise AssertionError(n)
def folderrow():
    d=Debug();n=d.get('dl_cnt',1);base=0x60400
    entries=[d.read(base+16*i,16) for i in range(n)]
    i=next(i for i,e in enumerate(entries) if e[15]==1)
    d.resume();return i
def rowpoint(row):return readstate('qx0')+20,readstate('qy0')+readstate('dl_ly')+row*32+16
def titlepoint(offset):return readstate('qx0')+readstate('dlg_w')-offset,readstate('qy0')+18

try:
    time.sleep(4);key('ret',12)
    d=Debug();d.call('text_open');d.call('dlg_open',eax=2);assert d.get('d2_dlg',1)==2;d.resume()
    i=folderrow();x,y=rowpoint(i)
    click(x,y)
    shot('folder-selected')
    assert readstate('dl_dep',1)==0 and readstate('dl_sel',1)==i, ('First folder click',i,x,y,{n:readstate(n,1) for n in ('dl_dep','dl_sel','d2_dlg','t_id','btn_old','ui_btn_id')})
    time.sleep(.7);click(x,y)
    assert readstate('dl_dep',1)==0,'A slow second click must not navigate'
    click(x,y)
    assert readstate('dl_dep',1)==1,'A quick second click must enter the folder'
    parent=readstate('dl_fs3par',2)
    pos=tuple(readstate(n) for n in ('qx0','qy0','dlg_w','dlg_h'))
    move(*titlepoint(48));down();assert readstate('title_down',1)==213;assert readstate('dl_min',1)==0;shot('open-minus-held');up()
    assert readstate('dl_min',1)==1 and readstate('d2_dlg',1)==2
    shot('open-minimized')
    key('ret');assert readstate('dl_min',1)==1 and readstate('d2_dlg',1)==2
    move(718,414);down();assert readstate('dl_min',1)==1;up()
    assert readstate('dl_min',1)==0 and readstate('dl_fs3par',2)==parent
    assert pos==tuple(readstate(n) for n in ('qx0','qy0','dlg_w','dlg_h'))
    move(*titlepoint(20));down();move(100,450);up();assert readstate('d2_dlg',1)==2
    move(*titlepoint(20));down();assert readstate('d2_dlg',1)==2;up();assert readstate('d2_dlg',1)==0
    print('PASS Open selection/double-click, native minus/X release, restore and folder/geometry preservation',flush=True)
    d=Debug();d.call('dlg_open',eax=1);d.resume()
    for ch in 'walltest.txt':key('dot' if ch=='.' else ch,.08)
    d=Debug();name=d.read(sym['dl_name'],16);assert name.startswith(b'walltest.txt\0'),name;d.resume()
    i=folderrow();point=rowpoint(i);click(*point);shot('save-folder-selected');assert readstate('dl_dep',1)==1, (i,point,{n:readstate(n,1) for n in ('dl_dep','dl_sel','d2_dlg','t_id','btn_old','ui_btn_id')},readstate('m_x'),readstate('m_y'))
    parent=readstate('dl_fs3par',2)
    click(*titlepoint(48));assert readstate('dl_min',1)==1
    click(718,414);assert readstate('dl_min',1)==0
    d=Debug();assert d.read(sym['dl_name'],16)==name;assert d.get('dl_fs3par',2)==parent;d.resume()
    shot('save-to-restored');click(*titlepoint(20));assert readstate('d2_dlg',1)==0
    print('PASS Save to filename, single-click folder navigation, minimize/restore and close',flush=True)
    (out/'result.txt').write_text('PASS Open/Save to native title controls and folder double-click\n')
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
