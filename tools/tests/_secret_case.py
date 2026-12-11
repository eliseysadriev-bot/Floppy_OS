from _display_env import *
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1)
    for name,data,secret in [('plain.txt',b'secret floppy',False),('short.sec',b'secret',False),('x.sec',b'secret floppy',True),('upper.sec',b'SECRET FLOPPY',True)]:
        fixture(d,name,data)
        d.write(0x2F1000,name.encode()+b'\0')
        d.call('text_open_named',eax=0,esi=0x2F1000)
        actual=d.get('d2_egg',1)!=0
        print(name,'secret active:',actual,flush=True)
        assert actual==secret,(name,actual,secret)
        if secret:
            d.resume();shot('secret-'+name);d=Debug()
            d.put('egg_t0',(d.get('ticks')-19)&0xffffffff)
            d.call('egg_close');assert d.get('d2_egg',1)==0
    d.resume();shot('secret-closed')
    print('PASS streamed filesystem load, exact extension, short input, case-insensitive secret and return',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
