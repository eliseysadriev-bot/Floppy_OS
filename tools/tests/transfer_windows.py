"""Exercise the Windows exchange builder on disposable files only."""
from pathlib import Path
import ctypes
from ctypes import wintypes
import hashlib
import os
import struct
import subprocess
import tempfile

if os.name != "nt":
    raise SystemExit("This test requires Windows PowerShell.")
root = Path(__file__).resolve().parents[2]
with tempfile.TemporaryDirectory(prefix="floppy-transfer-test-") as temp:
    work = Path(temp)
    source = work / "exchange"
    (source / "DOCS").mkdir(parents=True)
    (source / "DOCS/READ.TXT").write_bytes(b"Inside!\r\n")
    payload = bytes(range(256)) * 6
    (source / "NOTES.BIN").write_bytes(payload)
    image = work / "fat12.img"
    command = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
               "-File", str(root / "tools/make_exchange.ps1"),
               "-Source", str(source), "-Image", str(image)]
    subprocess.run(command, check=True)
    data = image.read_bytes()
    assert len(data) == 8388608 and data[54:62] == b"FAT12   "
    entries = [data[13*512+i*32:13*512+(i+1)*32] for i in range(2)]
    entry = next(e for e in entries if e[:11] == b"NOTES   BIN")
    cluster = struct.unpack_from("<H", entry, 26)[0]
    offset = 45*512+(cluster-2)*4096
    assert data[offset:offset+len(payload)] == payload
    digest = hashlib.sha256(data).digest()
    bad = source / "TOO_LONG_NAME.TXT"
    bad.write_bytes(b"test")
    result = subprocess.run(command, capture_output=True)
    assert result.returncode and hashlib.sha256(image.read_bytes()).digest() == digest
    bad.unlink()
    print("PASS file bytes and invalid-name rejection without replacing image")
    api = ctypes.WinDLL("kernel32", use_last_error=True)
    create = api.CreateFileW
    create.argtypes = [wintypes.LPCWSTR,wintypes.DWORD,wintypes.DWORD,
                       ctypes.c_void_p,wintypes.DWORD,wintypes.DWORD,wintypes.HANDLE]
    create.restype = wintypes.HANDLE
    api.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = create(str(image), 0xC0000000, 0, None, 3, 0, None)
    assert handle != ctypes.c_void_p(-1).value
    try:
        result = subprocess.run(command, capture_output=True)
        assert result.returncode
    finally:
        api.CloseHandle(handle)
    assert hashlib.sha256(image.read_bytes()).digest() == digest
    print("PASS mounted/locked image is not overwritten")
