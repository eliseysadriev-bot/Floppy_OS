from pathlib import Path
import subprocess,time,re,shutil,socket,struct,os
from PIL import Image
import faulthandler
faulthandler.dump_traceback_later(150,repeat=True)
print('FAT12 QEMU regression tests',flush=True)
stage=Path.cwd();out=stage/'test-native';out.mkdir(exist_ok=True)
core=b''.join(Path(n+'.bin').read_bytes() for n in ['boot','kernel32','calcsys','textsys','paintsys','filesys','boilsys','itgesys'])+Path('calendarsys.bin').read_bytes()[:8192+27*512]
Path('core.bin').write_bytes(core)
shutil.copyfile('pm.img',out/'test.img')
with (out/'test.img').open('r+b') as f:
 f.write(core);f.seek(483*512);f.write(Path('calendarsys.bin').read_bytes()[23552:38400]);f.seek(480*512);f.write(b'CMAN'+bytes(508));f.seek(482*512);f.write(b'SETG'+bytes([0,0,2,1,0,0,0,1,68,0])+bytes(498));f.seek(64*1024*1024+512);f.write(bytes(512))
log=(out/'qemu.log').open('w')
q=subprocess.Popen([os.environ['FLOPPY_TEST_QEMU'],'-display','none','-monitor','stdio','-gdb','tcp:127.0.0.1:'+os.environ['FLOPPY_TEST_PORT'],'-nic','none','-m','96','-device','loader,file='+str(stage/'exchange-test.img')+',addr=0x4000000,force-raw=on','-device','loader,file='+str(stage/'partition-test.img')+',addr=0x4400000,force-raw=on','-drive','file=test.img,format=raw,if=ide,index=0','-drive','file='+str(stage/'exchange-test.img')+',format=raw,if=ide,index=3'],cwd=out,stdin=subprocess.PIPE,stdout=log,stderr=log,text=True)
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
  cmd('stop');time.sleep(.1);self.s=socket.create_connection(('127.0.0.1',int(os.environ['FLOPPY_TEST_PORT'])));self.s.setsockopt(socket.IPPROTO_TCP,socket.TCP_NODELAY,1);self.s.setsockopt(socket.IPPROTO_TCP,socket.TCP_NODELAY,1);self.s.settimeout(45);self.req('?')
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
 return [name.lower() for name in names].index(n.lower())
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
import hashlib
original_fat_hash=hashlib.sha256((stage/'exchange-test.img').read_bytes()).digest()

try:
 time.sleep(6);key('ret',14);d=Debug();assert d.read(0x940000,4)==b'F12R';print('disks',d.read(sym['dk_present'],4),'mount',d.get('fs_state',1),'known',d.read(0x945000,24).hex(),flush=True)
 r=d.call('fs_setdisk',eax=3);print('fat select',r,'state',d.get('fs_state',1),'ready',d.read(0x945000,96).hex(),flush=True)
 assert not r[1]&1,r;assert d.get('fs_state',1)==6;assert int.from_bytes(d.read(0x945004,4),'little')==5
 d.put('fs3_folder_id',0);d.write(0x2F1000,b'notes.txt\0');r=d.call('file_read',esi=0x2F1000);assert not r[1]&1,r;assert r[0]==1300;assert d.read(0x400000,1300)==Path('expected-notes.bin').read_bytes()
 d.write(0x2F1000,b'DOCS\0');r=d.call('dir_find',esi=0x2F1000);assert not r[1]&1,r;folder=d.call('dir_last_id')[0];d.put('fs3_folder_id',folder);d.write(0x2F1000,b'INNER.TXT\0');r=d.call('file_read',esi=0x2F1000);assert not r[1]&1,r;assert d.read(0x400000,9)==b'Inside!\r\n'
 print('PASS FAT12 BPB/mirrors, packed cross-sector FAT entry, fragmented reads and nested lookup',flush=True)
 d.call('files_open');d.call('files_press',eax=153);d.resume();shot('fat12-root');assert readstate('fl_cnt',1)==4
 print('PASS FloFile FAT12 directory view',flush=True)
 d=Debug();d.call('fs_setdisk',eax=3);d.put('fs3_folder_id',0);d.write(0x2F1000,b'NOTES.TXT\0');r=d.call('fs3_paste_from',eax=0,edx=0,ebx=3,ecx=0x100,esi=0x2F1000);assert not r[1]&1,r
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);r=d.call('file_read',esi=0x2F1000);assert not r[1]&1,r;assert r[0]==1300;assert d.read(0x400000,1300)==Path('expected-notes.bin').read_bytes()
 d.call('fs_setdisk',eax=3);d.put('fs3_folder_id',0);r=d.call('fs3_paste_from',eax=0,edx=0,ebx=3,ecx=0x100,esi=0x2F1000);assert r[1]&1;d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.call('file_read',esi=0x2F1000);assert d.read(0x400000,1300)==Path('expected-notes.bin').read_bytes()
 print('PASS streamed FAT12 to FSM3 copy, duplicate refusal and unchanged destination bytes/CRC',flush=True)
 d.call('files_open');d.call('files_press',eax=153);i=selectfile(d,'DOCS');d.put('fl_sel',i,1);d.put('fl_ct',d.get('ticks'));d.call('files_press',eax=80+i);assert d.get('fl_cnt',1)==1;assert d.get('fl_fs3parent',2)>0;d.call('files_press',eax=29);assert d.get('fl_fs3parent',2)==0;assert d.get('fl_cnt',1)==4
 # Direct syscall-level writes and format must both be denied.
 d.call('fs_setdisk',eax=3);d.write(0x2F1000,b'NEW.TXT\0');d.write(0x400000,b'no');assert d.call('file_write',esi=0x2F1000,ecx=2)[1]&1;assert d.call('fs3_format')[1]&1
 d.call('fs_setdisk',eax=3);d.put('fs3_folder_id',0);d.write(0x2F1000,b'HELLO.COM\0');r=d.call('com_try_open',eax=3,esi=0x2F1000,edx=0);assert not r[1]&1;d.resume();time.sleep(.4);assert readstate('com_active',1)==0;assert readstate('c_dialog',1)==0
 print('PASS native folder navigation, direct FAT12 COM execution and read-only guards',flush=True)
 d=Debug();d.call('files_open');d.call('files_press',eax=153);d.resume();shot('fat12-root-readonly')
 print('PASS final readonly FAT12 view',flush=True)

 # End-user route: right click Copy, switch disk, right click Paste.
 d=Debug();d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,b'NOTES.TXT\0');d.call('file_delete',esi=0x2F1000);d.call('files_open');d.call('files_press',eax=153);i=selectfile(d,'NOTES.TXT');d.put('fl_sel',i,1);d.resume();right(80,140+i*32);time.sleep(.2);x=readstate('ctx_x');y=readstate('ctx_y');k=readstate('ctx_k',1);assert readstate('d2_ctx',1)==1;move(x+40,y+k*40+8);assert readstate('t_id',1)==0;shot('fat12-context-readonly');click(x+45,y+(k+2)*40+8);assert readstate('fclip_ok',1)==1
 d=Debug();d.call('files_press',eax=29);d.call('files_press',eax=150);d.resume();right(500,400);x=readstate('ctx_x');y=readstate('ctx_y');click(x+40,y+130);time.sleep(.4);assert readstate('d2_err',1)==0
 print('PASS native right-click Copy/Paste and disabled Rename/Delete',flush=True)
 # Both terminal modes can traverse/read the same FAT12 catalog.
 d=Debug();d.call('tr_open');d.put('tr_dsk',3,1);d.put('tr_fs3par',0,2);d.write(0x2F1000,b'DOCS\0');d.put('tr_arg',0x2F1000);d.call('cmd_cd');assert d.get('tr_fs3par',2)==3;d.call('cmd_dir');d.resume()
 print('PASS FloTerm directory traversal and listing on FAT12',flush=True)

 print('Checking malformed FAT12 media',flush=True)
 d=Debug()
 table=[m[1] for l in Path('src/include/kapilist.inc').read_text(encoding='utf-8-sig').splitlines() if (m:=re.match(r'KAPI\s+(\w+)',l))]
 asm=f"""bits 32
 org 0x970000
 read_hook:
 cmp byte [{sym['cur_drive']}],3
 jne native_read
 pushad
 cmp eax,[0x970804]
 jae bad
 shl eax,9
 add eax,[0x970800]
 mov esi,eax
 mov edi,ebx
 mov ecx,128
 cld
 rep movsd
 popad
 clc
 ret
 bad:popad
 stc
 ret
 native_read:jmp {sym['lba_read']}
 geometry_hook:
 cmp byte [{sym['cur_drive']}],3
 jne native_geometry
 movzx esi,byte [{sym["fs3sw_active"]}]
 mov eax,[0x970804]
 xor ebx,ebx
 xor ecx,ecx
 mov edx,3
 ret
 native_geometry:jmp {sym['fat12_geometry']}
 """
 Path('hooks.asm').write_text(asm);subprocess.run([os.environ['FLOPPY_TEST_NASM'],'-f','bin','hooks.asm','-o','hooks.bin','-l','hooks.lst'],check=True);hooks=Path('hooks.bin').read_bytes();d.write(0x970000,hooks);hs=symbols('hooks.lst',0x970000)
 for name,target in [('lba_read',hs['read_hook']),('fat12_geometry',hs['geometry_hook'])]:
  address=0x10010+table.index(name)*5;d.write(address,b'\xe9'+struct.pack('<i',target-address-5))
 d.write(0x970800,struct.pack('<II',0x4000000,2880));d.put('cur_drive',3,1);d.put('cur_base',0);d.put('cur_size',0)
 sym['fat12_mount']=0x940010
 original=Path('exchange-test.img').read_bytes()
 def check(name,edits,valid=False):
  for off,data in edits:d.write(0x4000000+off,data)
  d.write(0x945002,b'\0');d.put('fat_ro_mask',d.get('fat_ro_mask')&~8);r=d.call('fs_setdisk',eax=3)
  assert (not r[1]&1)==valid,(name,r,d.read(0x945000,24).hex())
  if not valid:assert d.get('fs_state',1)==4;assert d.get('fat_ro_mask')&8
  for off,data in edits:d.write(0x4000000+off,original[off:off+len(data)])
  print('PASS',name,flush=True)
 check('valid FAT12',[],True)
 check('root entry count boundary',[(17,struct.pack('<H',1))],True);assert int.from_bytes(d.read(0x945004,4),'little')==1
 packed=((2026-1980)<<25)|(12<<21)|(3<<16)|(14<<11)|(27<<5)
 check('DOS timestamp conversion',[(19*512+32+22,struct.pack('<I',packed))],True)
 assert int.from_bytes(d.read(0x950000+64+28,4),'little')==((((6<<4|12)<<5|3)<<5|14)<<6|27)
 check('restored valid FAT12',[],True)
 for name,off,b in [('bad signature',510,b'xx'),('bad sector size',11,b'\x00\x04'),('zero cluster size',13,b'\0'),('non-power cluster size',13,b'\x03'),('oversized cluster',13,b'\x80'),('missing FAT copies',16,b'\0'),('missing FAT size',22,b'\0\0'),('root count zero',17,b'\0\0'),('volume outside disk',19,b'\xff\xff'),('FAT16 boundary',19,struct.pack('<H',4118)),('high FAT12 cluster word',19*512+20,b'\1\0')]:
  check(name,[(off,b)])
 check('mismatching FAT mirrors',[(10*512+7,b'xx')])
 def fat_edits(cluster,value):
  offset=cluster+cluster//2;w=int.from_bytes(original[512+offset:514+offset],'little');w=(w&15)|(value<<4) if cluster&1 else (w&0xF000)|value
  return [(512+offset,w.to_bytes(2,'little')),(10*512+offset,w.to_bytes(2,'little'))]
 for name,k,v in [('file cycle',5,5),('early end of chain',5,0xFFF),('overlong chain',9,10),('bad cluster link',5,0xFF7),('directory cycle',20,20)]:check(name,fat_edits(k,v))
 check('crosslinked files',[(19*512+3*32+26,struct.pack('<HI',5,1300))])
 check('duplicate short names',[(19*512+3*32,original[19*512:19*512+11])])
 # A type-01 MBR partition is read relative to its own validated bounds.
 d.write(0x970800,struct.pack('<II',0x4400000,len(Path('partition-test.img').read_bytes())//512));d.write(0x945002,b'\0');r=d.call('fat12_mount');assert not r[1]&1,r;d.put('fs_state',6,1);d.put('fs3_folder_id',0);d.write(0x2F1000,b'NOTES.TXT\0');r=d.call('file_read',esi=0x2F1000);assert not r[1]&1,r;assert d.read(0x400000,1300)==Path('expected-notes.bin').read_bytes()
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);d.write(0x2F1000,b'notes.txt\0');assert not d.call('file_delete',esi=0x2F1000)[1]&1
 d.call('fs_setdisk',eax=3);d.put('fs3_folder_id',0);r=d.call('fs3_paste_from',eax=0,edx=0,ebx=3,ecx=0x100,esi=0x2F1000);assert not r[1]&1,r
 d.call('fs_setdisk',eax=0);d.put('fs3_folder_id',0);r=d.call('file_read',esi=0x2F1000);assert not r[1]&1;assert d.read(0x400000,1300)==Path('expected-notes.bin').read_bytes()
 print('PASS MBR FAT12 partition bounds, fragmented bytes and streaming copy',flush=True)
 for name in ('lba_read','fat12_geometry'):
  address=0x10010+table.index(name)*5;d.write(address,b'\xe9'+struct.pack('<i',sym[name]-address-5))
 d.resume()
 d=Debug();d.write(sym['dk_present']+3,b'\0');d.call('scan_disks');d.call('fs_setdisk',eax=0);d.write(sym['f_name'],b'F\0');d.put('f_vsize',4096);r=d.call('add_core');assert not r[1]&1,(r,d.get('fs_state',1),d.get('fat_ro_mask'),d.get('f_start'),d.get('fs_vslot'));d.write(sym['dk_present']+3,b'\1');d.call('scan_disks');table_bytes=d.read(sym['dtab'],96);assert table_bytes[36:38]==b'F\0';assert table_bytes[48:50]==b'G\x03';r=d.call('fs_setdisk',eax=4);assert not r[1]&1,r;assert d.get('fs_state',1)==6;d.resume()
 print('PASS existing virtual F retained; physical FAT exchange assigned G without collision',flush=True)

 d=Debug();d.put('ui_ru',1,1);d.put('d2_files',0,1);d.call('files_open');d.call('files_press',eax=154);d.call('redraw');d.resume();shot('fat12-root-ru')

except BaseException:
 cmd('stop');cmd('info registers');cmd('screendump failure.ppm');time.sleep(.4);raise
finally:
 cmd('quit');q.wait(timeout=10);log.close()
 assert hashlib.sha256((stage/'exchange-test.img').read_bytes()).digest()==original_fat_hash
 print('PASS FAT12 image is byte-for-byte unchanged',flush=True)
