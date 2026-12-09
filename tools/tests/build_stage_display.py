from pathlib import Path
import subprocess,os
nasm=os.environ.get('NASM',r'C:/Users/home2/AppData/Local/bin/NASM/nasm.exe')
modules={'boot':'boot/boot.asm','kernel32':'kernel/kernel32.asm','calcsys':'apps/flocalc/calcsys.asm','textsys':'apps/flotext/textsys.asm','paintsys':'apps/flopaint/paintsys.asm','filesys':'apps/flofile/filesys.asm','boilsys':'apps/flotasks/boilsys.asm','itgesys':'apps/floitge/itgesys.asm'}
for n,p in modules.items():subprocess.run([nasm,'-f','bin','src/'+p,'-o',n+'.bin','-l',n+'.lst'],check=True)
s=Path('src/apps/flocalendar/calendarsys.asm').read_text(encoding='utf-8-sig').split('section .tail')[0]
s+='\nsection .view start=38400 vstart=VIDUI_BASE align=1\n%include "src/kernel/display_manager.asm"\ntimes VIDUI_BYTES-($-$$) db 0\n'
Path('tools/tests/calendar_display_build.asm').write_text(s,encoding='utf-8')
subprocess.run([nasm,'-f','bin','tools/tests/calendar_display_build.asm','-o','calendarsys.bin','-l','calendarsys.lst'],check=True)
subprocess.run([nasm,'-f','bin','tools/tests/build_display_module.asm','-o','display_manager.bin','-l','display_manager.lst'],check=True)
print('Built all display-stage modules',flush=True)
