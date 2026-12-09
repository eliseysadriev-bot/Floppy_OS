"""Probe actual BIOS modes and verify indexed/truecolor LFB pixels on QEMU."""
from pathlib import Path
import tempfile,subprocess,time,struct,json,os
from PIL import Image
root=Path(__file__).resolve().parents[2]
stage=Path(tempfile.mkdtemp(prefix='floppy-video-probe-'))
nasm='C:/Users/home2/AppData/Local/bin/NASM/nasm.exe'
qemu='C:/Program Files/qemu/qemu-system-i386.exe'
subprocess.run([nasm,'-f','bin',str(root/'tools/tests/video_modes.asm'),'-o',str(stage/'probe.bin')],check=True)
original=(stage/'probe.bin').read_bytes();offset=original.index(b'VCFG')+4
modes=[]
for bpp in [8,32]:
 data=bytearray(original);data[offset]=bpp
 disk=stage/('video'+str(bpp)+'.img');disk.write_bytes(data+bytes(1440*1024-len(data)))
 log=(stage/('qemu'+str(bpp)+'.log')).open('w')
 q=subprocess.Popen([qemu,'-display','none','-m','96','-vga','std','-nic','none','-drive','file='+str(disk)+',format=raw,if=ide','-monitor','stdio'],stdin=subprocess.PIPE,stdout=log,stderr=log,text=True,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
 def cmd(c):q.stdin.write(c+'\n');q.stdin.flush()
 try:
  blob=stage/('modes'+str(bpp)+'.bin')
  for attempt in range(40):
   time.sleep(.15);blob.unlink(missing_ok=True);cmd('pmemsave 0x10000 2048 "'+blob.as_posix()+'"')
   time.sleep(.1)
   if blob.exists() and blob.stat().st_size==2048 and blob.read_bytes()[8:12]==b'DONE':break
  else:raise AssertionError('BIOS/framebuffer probe failed: '+str(stage))
  raw=blob.read_bytes();assert raw[:4]==b'VBET'
  entries=[]
  for i in range(struct.unpack_from('<H',raw,4)[0]):
   mode,w,h,bits,model,attrs,pitch,lfb=struct.unpack_from('<HHHBBHHI',raw,16+16*i)
   entries.append(dict(mode=hex(mode),width=w,height=h,bpp=bits,model=model,attributes=hex(attrs),pitch=pitch,lfb=hex(lfb)))
  modes=entries
  ppm=stage/('screen'+str(bpp)+'.ppm');cmd('screendump "'+ppm.as_posix()+'"')
  for attempt in range(40):
   try:
    with Image.open(ppm) as im:im.load();rgb=im.convert('RGB');break
   except (OSError,ValueError):time.sleep(.1)
  assert rgb.size==(1024,768),rgb.size
  colors=len(set(rgb.get_flattened_data()))
  assert colors==256 if bpp==8 else colors>65536,(bpp,colors)
  rgb.save(stage/('screen'+str(bpp)+'.png'))
  print('PASS 1024x768',bpp,'bpp;',colors,'distinct displayed RGB colors',flush=True)
 finally:
  if q.poll() is None:cmd('quit')
  q.wait(timeout=10);log.close();disk.unlink(missing_ok=True)
(stage/'modes.json').write_text(json.dumps(modes,indent=2))
print('Mode table and pixel evidence:',stage,flush=True)
