"""Exercise native Open/Save to on disposable images; requires Python/Pillow, NASM and QEMU.
Set FLOPPY_TEST_RU=1 to check Russian labels. Original disks are never changed.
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
if any(not (root/n).is_file() for n in images):raise SystemExit('Locally built pm.img and disk_o.img are required.')
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').digest()
original={n:digest(root/n) for n in images}
stage=Path(tempfile.mkdtemp(prefix='floppy-dialog-test-'))
print('Disposable test directory:',stage,flush=True)
try:
    shutil.copytree(root/'src',stage/'src')
    for n in images:shutil.copyfile(root/n,stage/n)
    for name,source in [('kernel32','kernel/kernel32.asm'),('textsys','apps/flotext/textsys.asm')]:
        subprocess.run([nasm,'-f','bin','src/'+source,'-o',name+'.bin','-l',name+'.lst'],cwd=stage,check=True)
    subprocess.run([sys.executable,str(Path(__file__).with_name('_dialog_case.py'))],cwd=stage,env=dict(os.environ,FLOPPY_TEST_QEMU=qemu),check=True,timeout=240)
finally:
    for n in images:
        (stage/n).unlink(missing_ok=True)
        assert digest(root/n)==original[n],n+' changed during the test'
print('PASS source images unchanged; screenshots remain in',stage/'test-dialogs')
