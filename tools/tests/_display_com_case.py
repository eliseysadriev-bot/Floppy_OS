from _display_env import *
sym.update({'com_active':0x904000,'c_dialog':0x904002,'g_fault':0x904144,'c_open':0x900010})
def down():
    cmd('mouse_button 1');time.sleep(.4)
def up():
    cmd('mouse_button 0');time.sleep(.4)
def click(x,y):move(x,y);down();up()
source='cpu 8086\nbits 16\norg 0x100\nmov ax,0x13\nint 0x10\nmov ax,0xa000\nmov es,ax\nxor di,di\nmov cx,64000\nxor ax,ax\n.fill:stosb\ninc ax\nloop .fill\n.wait:mov ah,0\nint 0x16\njmp .wait\n'
Path('display-guest.asm').write_text(source,encoding='ascii')
subprocess.run([os.environ.get('NASM',r'C:/Users/home2/AppData/Local/bin/NASM/nasm.exe'),'-f','bin','display-guest.asm','-o','display-guest.com'],check=True)
try:
    time.sleep(8);key('ret',8)
    d=Debug();d.put('ui_ru',0,1);fixture(d,'display.com',Path('display-guest.com').read_bytes());d.write(0x2F1100,b'\0');d.call('c_open',eax=0,esi=0x2F1000,edx=0x2F1100);d.resume();time.sleep(8)
    d=Debug();assert d.get('com_active',1)==1;assert d.get('g_fault')==0
    expected=d.read(0x930300+255,1);assert d.read(0x1F00000+687*1024+1023,1)==expected
    d.resume();shot('com-graphics-1024')
    click(1000,18);assert readstate('c_dialog',1)==1;shot('com-system-close-1024');key('esc');assert readstate('c_dialog',1)==0;key('ctrl-e');key('ret');assert readstate('com_active',1)==0
    print('PASS DOS graphics fills1024x688 content, title X and Ctrl+E retain native confirmation',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
