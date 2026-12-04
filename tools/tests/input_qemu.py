"""Build and exercise input disk I on a disposable copy of the local image.

Run with Python 3 and Pillow. Set NASM/QEMU to override executable locations.
The source pm.img, including its files/settings/hibernation, is never patched.
"""
from pathlib import Path
import hashlib
import os
import shutil
import socket
import subprocess
import sys
import tempfile

if os.name != 'nt':
    raise SystemExit('This actual run.bat launcher check requires Windows; run FAT12 backend tests on other platforms.')
root = Path(__file__).resolve().parents[2]
if not (root / "pm.img").is_file():
    raise SystemExit("A locally built pm.img is required; build it before running this test.")
nasm = os.environ.get("NASM") or shutil.which("nasm")
qemu = os.environ.get("QEMU") or shutil.which("qemu-system-i386")
if os.name == "nt":
    nasm = nasm or str(Path(os.environ["LOCALAPPDATA"]) / "bin/NASM/nasm.exe")
    qemu = qemu or "C:/Program Files/qemu/qemu-system-i386.exe"
if not nasm or not qemu:
    raise SystemExit("NASM and qemu-system-i386 are required (or set NASM and QEMU).")
stage = Path(tempfile.mkdtemp(prefix="floppy-input-test-"))
print("Disposable test directory:", stage, flush=True)
original = hashlib.sha256((root / "pm.img").read_bytes()).digest()
shutil.copytree(root / "src", stage / "src")
shutil.copyfile(root / "pm.img", stage / "pm.img")
modules = {
    "boot": "boot/boot.asm", "kernel32": "kernel/kernel32.asm",
    "calcsys": "apps/flocalc/calcsys.asm", "textsys": "apps/flotext/textsys.asm",
    "paintsys": "apps/flopaint/paintsys.asm", "filesys": "apps/flofile/filesys.asm",
    "boilsys": "apps/flotasks/boilsys.asm", "itgesys": "apps/floitge/itgesys.asm",
    "calendarsys": "apps/flocalendar/calendarsys.asm",
}
for name, source in modules.items():
    command = [nasm, "-f", "bin", "src/" + source, "-o", name + ".bin"]
    if name in ("kernel32", "filesys"):
        command += ["-l", name + ".lst"]
    subprocess.run(command, cwd=stage, check=True)
shutil.copyfile(root/'run.bat',stage/'run.bat')
(stage/'exchange/NEST').mkdir(parents=True)
(stage/'exchange/inhost.txt').write_bytes((b'Floppy input disk I from host folder.\r\n'*80))
(stage/'exchange/NEST/READ.TXT').write_bytes(b'Nested input file\r\n')
(stage/'exchange/MyGame.COM').write_bytes(b'Mixed-case fixture\r\n')
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
env = dict(os.environ, FLOPPY_TEST_NASM=nasm, FLOPPY_TEST_QEMU=qemu,
           FLOPPY_TEST_PORT=str(port))
try:
    subprocess.run([sys.executable, str(Path(__file__).with_name("_input_case.py"))],
                   cwd=stage, env=env, check=True)
finally:
    assert hashlib.sha256((root / "pm.img").read_bytes()).digest() == original
print("PASS source image unchanged; screenshots remain in", stage / "test-native")
