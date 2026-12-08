"""Build and check native program windows/wallpapers on disposable QEMU disks.
Requires Python 3.11+, Pillow, NASM and QEMU. Set NASM/QEMU to override paths.
No original image is patched. Large test artifacts are removed on exit.
"""
from pathlib import Path
import hashlib,os,shutil,subprocess,sys,tempfile
root=Path(__file__).resolve().parents[2]
nasm=os.environ.get('NASM') or shutil.which('nasm')
qemu=os.environ.get('QEMU') or shutil.which('qemu-system-i386')
if os.name=='nt':
    nasm=nasm or str(Path(os.environ['LOCALAPPDATA'])/'bin/NASM/nasm.exe')
    qemu=qemu or 'C:/Program Files/qemu/qemu-system-i386.exe'
if not nasm or not qemu:raise SystemExit('Set NASM and QEMU executable paths.')
images=['pm.img','disk_o.img']
if any(not (root/n).is_file() for n in images):raise SystemExit('Build local pm.img and disk_o.img first.')
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').digest()
original={n:digest(root/n) for n in images}
stage=Path(tempfile.mkdtemp(prefix='floppy-windows-test-'))
print('Disposable test directory:',stage,flush=True)
modules={'boot':'boot/boot.asm','kernel32':'kernel/kernel32.asm',
 'calcsys':'apps/flocalc/calcsys.asm','textsys':'apps/flotext/textsys.asm',
 'paintsys':'apps/flopaint/paintsys.asm','filesys':'apps/flofile/filesys.asm',
 'boilsys':'apps/flotasks/boilsys.asm','itgesys':'apps/floitge/itgesys.asm',
 'calendarsys':'apps/flocalendar/calendarsys.asm'}
try:
    shutil.copytree(root/'src',stage/'src')
    for n in images:shutil.copyfile(root/n,stage/n)
    for name,source in modules.items():
        subprocess.run([nasm,'-f','bin','src/'+source,'-o',name+'.bin','-l',name+'.lst'],cwd=stage,check=True)
    for case,args in [('_modal_controls_case.py',[]),('_paint_slider_case.py',[]),('_window_content_case.py',[]),('_window_sequence_case.py',[]),('_wallpaper_case.py',[]),('_wallpaper_case.py',['--resume']),('_app_windows_case.py',[]),('_window_chrome_case.py',[]),('_native_scroll_case.py',[]),('_window_fit_case.py',[]),('_editor_layout_case.py',[]),('_window_polish_case.py',[]),('_window_focus_case.py',[]),('_window_focus_case.py',['--window-reboot']),('_window_memory_case.py',[]),('_hibernate_windows_case.py',[]),('_hibernate_windows_case.py',['--keep-hibernate'])]:
        subprocess.run([sys.executable,str(Path(__file__).with_name(case)),*args],cwd=stage,env=dict(os.environ,FLOPPY_TEST_QEMU=qemu),check=True,timeout=300)
finally:
    for n in images+['calendarsys.bin']:(stage/n).unlink(missing_ok=True)
    for n in images:assert digest(root/n)==original[n],n+' changed during the test'
print('PASS source images unchanged; PNG evidence remains in',stage/'test-wallpaper')
