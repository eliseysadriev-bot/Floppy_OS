from pathlib import Path
import os,sys,time,json,re,socket,subprocess,struct,hashlib
from PIL import Image

stage=Path.cwd()
assert (stage/'.display-test-stage').read_text(encoding='ascii')=='disposable display test\n', 'Run display_qemu.py; never mutate live images'
out=stage/'test-wallpaper';out.mkdir(exist_ok=True)
def symbols(file,base):
 lines=Path(file).read_text(encoding='utf-8-sig',errors='replace').splitlines();result={}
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


sym={}
for name,addr in [('kernel32',0x10000),('filesys',0x42000),('textsys',0x34000)]:
    if not Path(name+'.lst').exists():continue
    sym.update(symbols(name+'.lst',addr))
off=0x10200
for l in Path('src/include/kvarlist.inc').read_text(encoding='utf-8-sig',errors='replace').splitlines():
    m=re.match(r'KV([DBS])\s+(\w+),\s*(\w+)',l)
    if m:sym[m[2]]=off;off+=4 if m[1]=='D' else 1 if m[1]=='B' else int(m[3],0)
sym.update({'d2_files':0x42100,'d2_err':0x42101,'fl_cnt':0x42103,'fl_scr':0x42104})
sym.update({'fl_view':0x42131,'fx_menu':0x42132,'d2_fmenu':0x42133,'fx_menu_h':0x42134,
 't2_row':0x34114,'t2_col':0x34115,'pa_w':0x38118,'pa_h':0x3811C,'pa_menu':0x38120,
 'it_scroll':0x48120,'it_have':0x48128,'it_menu':0x48129,'it_cp':0x4812A,
 'it_rm':0x4812B,'it_rmx':0x4812C,'it_rmy':0x48130,'it_rmn':0x48134})
index=0
for l in Path('src/include/kapilist.inc').read_text(encoding='utf-8-sig',errors='replace').splitlines():
    m=re.match(r'KAPI\s+(\w+)',l)
    if m:sym.setdefault(m[1],0x10010+5*index);index+=1
class Debug:
 def __init__(self):
  cmd('stop');time.sleep(.1);self.s=socket.create_connection(('127.0.0.1',int(os.environ['FLOPPY_TEST_PORT'])));self.s.setsockopt(socket.IPPROTO_TCP,socket.TCP_NODELAY,1);self.s.settimeout(45);self.req('?')
  # Native filesystem APIs are non-reentrant. Pause only between events,
  # never in a background redraw/mount that the debug call could overwrite.
  kernel=Path('kernel32.bin').read_bytes();idle=next(int(m[1],16)+0x10000 for line in Path('kernel32.lst').read_text(encoding='utf-8-sig',errors='replace').splitlines() if (m:=re.search(r'\b([0-9A-F]{8})\s+F4\s+.*\bhlt\b',line)) and int(m[1],16)+0x10000>=sym['desktop_loop'])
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


raw_move=move
def move(x,y):
    d=Debug();d.resume();raw_move(x,y)

raw_shot=shot
def shot(n):
    d=Debug();raw_shot(n);d.resume()

calendar=Path('calendarsys.bin').open('rb').read(38400)
core=b''.join(Path(n+'.bin').read_bytes() for n in ('boot','kernel32','calcsys','textsys','paintsys','filesys','boilsys','itgesys'))+calendar[:8192+27*512]
assert len(core)==480*512
with Path('pm.img').open('r+b') as f:
    f.write(core);f.seek(483*512);f.write(calendar[23552:38400])
    if '--resume' not in sys.argv:
        f.seek(482*512);f.write(b'SETG'+bytes([0,0,2,1,1,0,0,1,68,0,0])+b'PKG1'+bytes(493))
    if '--keep-window-prefs' not in sys.argv:
        f.seek(482*512+64);f.write(bytes(88))
    if '--keep-hibernate' not in sys.argv:
        f.seek(64*1024*1024+512);f.write(bytes(512))
with Path('pm.img').open('r+b') as vf:
    if os.environ.get('FLOPPY_TEST_NO_EXT'):
        vf.truncate(64*1024*1024)
    else:
        vf.seek(64*1024*1024);vf.write(b'FHSP')
        vf.seek(128*1024*1024)
        vf.write(Path('display_manager.bin').read_bytes())
if os.environ.get('FLOPPY_TEST_VIEW'):
    w,h,c,u,t=json.loads(os.environ['FLOPPY_TEST_VIEW'])
    cfg=struct.pack('<4sBBBBHHHBBHHH',b'VIEW',1,c,0,u,w,h,t,c,u,w,h,t)
    with Path('pm.img').open('r+b') as vf:vf.seek(482*512+160);vf.write(cfg)
with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
os.environ['FLOPPY_TEST_PORT']=str(port)
log=(out/'qemu.log').open('w')
q=subprocess.Popen([os.environ['FLOPPY_TEST_QEMU'],'-name',stage.name,'-display','none','-m','128','-nic','none','-vga','std','-monitor','stdio','-gdb',f'tcp:127.0.0.1:{port}','-drive','file=pm.img,format=raw,if=ide,index=0','-drive','file=disk_o.img,format=raw,if=ide,index=1'],stdin=subprocess.PIPE,stdout=log,stderr=log,text=True,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
(out/'qemu.pid').write_text(str(q.pid))

def cmd(s):q.stdin.write(s+'\n');q.stdin.flush()
def key(s,wait=.14):cmd('sendkey '+s+' 40');time.sleep(wait)
def fixture(d,n,data):
    d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0)
    d.write(0x2F1000,n.encode()+b'\0');d.write(0x400000,data)
    r=d.call('file_write',esi=0x2F1000,ecx=len(data));assert not r[1]&1,r
def rowname(d,n):
    entries=[d.read(0x60400+16*i,16).split(b'\0')[0] for i in range(d.get('dl_cnt',1))]
    return entries.index(n.encode())
def pix(d,x,y):return d.read(0xF20000+y*800+x,1)[0]
def checkpixels(d):
    assert [pix(d,x,y) for x,y in [(0,0),(399,299),(400,0),(0,300),(799,599)]]==[1,1,2,4,15]
