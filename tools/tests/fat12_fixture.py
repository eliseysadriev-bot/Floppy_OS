from pathlib import Path
import struct
N=2880;SPC=1;FATSZ=9;ROOT=19;DATA=33
img=bytearray(N*512)
img[:3]=b'\xeb\x3c\x90';img[3:11]=b'FLOPF12 ';struct.pack_into('<HBHBHHBHHHII',img,11,512,1,1,2,224,2880,0xF0,9,18,2,0,0);img[36]=0;img[38]=0x29;struct.pack_into('<I',img,39,0x12345678);img[43:54]=b'EXCHANGE   ';img[54:62]=b'FAT12   ';img[510:512]=b'\x55\xaa'
fat=bytearray(9*512);fat[:3]=b'\xf0\xff\xff'
def link(k,v):
 i=k+k//2;w=int.from_bytes(fat[i:i+2],'little');w=(w&0x000F)|(v<<4) if k&1 else (w&0xF000)|v;fat[i:i+2]=w.to_bytes(2,'little')
def putcluster(k,data):img[(DATA+k-2)*512:(DATA+k-2)*512+len(data)]=data

def entry(name,cluster,size,attr=0x20):
 b=bytearray(32);base,dot,ext=name.partition('.');b[:8]=base.upper().encode().ljust(8,b' ');b[8:11]=ext.upper().encode().ljust(3,b' ');b[11]=attr;struct.pack_into('<H',b,26,cluster);struct.pack_into('<I',b,28,size);return b
hello=b'\xba\x0c\x01\xb4\x09\xcd\x21\xb4\x4c\xcd\x21\x90Hello, FAT12!$'
entries=[entry('HELLO.COM',2,len(hello)),entry('NOTES.TXT',5,1300),entry('DOCS',20,0,0x10),entry('EMPTY.TXT',0,0)]
for i,e in enumerate(entries):img[ROOT*512+i*32:ROOT*512+(i+1)*32]=e
link(2,0xFFF);putcluster(2,hello)
payload=(b'FAT12 fragmented file\r\n'+bytes(range(256))*6)[:1300]
for i,k in enumerate([5,341,9]):link(k,[341,9,0xFFF][i]);putcluster(k,payload[i*512:(i+1)*512])
link(20,0xFFF);directory=bytearray(512);directory[:32]=entry('DOT',20,0,0x10);directory[:11]=b'.          ';directory[32:64]=entry('DOT',0,0,0x10);directory[32:43]=b'..         ';directory[64:96]=entry('INNER.TXT',21,9);putcluster(20,directory);link(21,0xFFF);putcluster(21,b'Inside!\r\n')
img[512:512+len(fat)]=fat;img[(1+FATSZ)*512:(1+FATSZ)*512+len(fat)]=fat
Path('exchange-test.img').write_bytes(img);Path('expected-notes.bin').write_bytes(payload)

base=Path('exchange-test.img').read_bytes();mbr=bytearray(63*512+len(base));mbr[63*512:]=base;mbr[510:512]=b'\x55\xaa';mbr[446+4]=1;struct.pack_into('<II',mbr,446+8,63,len(base)//512);Path('partition-test.img').write_bytes(mbr)
