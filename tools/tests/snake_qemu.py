"""Build and exercise supplied Snake COM on a disposable copy of the local image.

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
game = Path(sys.argv[1]) if len(sys.argv)>1 else root/'exchange/snake.com'
if not game.is_file():
    raise SystemExit('Provide the tested Snake COM path; the game binary is not bundled.')
if hashlib.sha256(game.read_bytes()).hexdigest() != '219bd7c706d49eed7563f2137c3dddc29d8c1e231600631c150731d61106cb6e':
    raise SystemExit('This control test is for the documented Snake version only.')
if not (root / "pm.img").is_file():
    raise SystemExit("A locally built pm.img is required; build it before running this test.")
nasm = os.environ.get("NASM") or shutil.which("nasm")
qemu = os.environ.get("QEMU") or shutil.which("qemu-system-i386")
if os.name == "nt":
    nasm = nasm or str(Path(os.environ["LOCALAPPDATA"]) / "bin/NASM/nasm.exe")
    qemu = qemu or "C:/Program Files/qemu/qemu-system-i386.exe"
if not nasm or not qemu:
    raise SystemExit("NASM and qemu-system-i386 are required (or set NASM and QEMU).")
stage = Path(tempfile.mkdtemp(prefix="floppy-snake-test-"))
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
(stage/'exchange').mkdir()
shutil.copyfile(game,stage/'exchange/snake.com')
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
env = dict(os.environ, FLOPPY_TEST_NASM=nasm, FLOPPY_TEST_QEMU=qemu,
           FLOPPY_TEST_PORT=str(port), FLOPPY_AUDIO_DRIVER='wav,path=speaker.wav')
try:
    subprocess.run([sys.executable, str(Path(__file__).with_name("_snake_case.py"))],
                   cwd=stage, env=env, check=True)
finally:
    assert hashlib.sha256((root / "pm.img").read_bytes()).digest() == original
print("PASS source image unchanged; screenshots remain in", stage / "test-native")

# QEMU can leave zero RIFF/data length placeholders on monitor quit. Finalize
# only those metadata fields using the PCM bytes it actually recorded.
import wave
import struct
from array import array
recording=stage/'launcher with spaces/speaker.wav'
raw=bytearray(recording.read_bytes())
assert raw[:4]==b'RIFF' and raw[8:12]==b'WAVE' and raw[36:40]==b'data'
if struct.unpack_from('<I',raw,4)[0]==0:
    struct.pack_into('<I',raw,4,len(raw)-8)
    struct.pack_into('<I',raw,40,len(raw)-44)
    recording.write_bytes(raw)
with wave.open(str(recording),'rb') as sound:
    assert sound.getsampwidth()==2
    channels=sound.getnchannels()
    rate=sound.getframerate()
    samples=array('h',sound.readframes(sound.getnframes()))[::channels]
assert any(samples), 'PC Speaker WAV is silent'
print('PASS PC Speaker WAV contains nonzero PCM audio; rate:',rate)
