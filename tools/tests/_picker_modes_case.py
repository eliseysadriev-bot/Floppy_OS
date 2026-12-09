from _display_env import *
sym.update(symbols('paintsys.lst',0x38000));sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.call('paint_open');mode=int.from_bytes(d.read(0x63020,4),'little');d.resume();move(400,200);shot('picker-mode-'+str(mode))
    if mode<3:
        allowed=[{0,15},{0,1,7,15},set(range(16))][mode]
        count=len(allowed)
        with Image.open(out/('picker-mode-'+str(mode)+'.png')) as im:assert len(im.convert('RGB').crop((10,366,58,546)).getcolors(180*48))==count
        with Image.open(out/('picker-mode-'+str(mode)+'.png')) as im:
            for y in range(366,546):assert len({im.getpixel((x,y)) for x in range(10,58)})==1,('Palette artifact',mode,y)
        d=Debug();values=[]
        for i in range(count):values.append(d.call('pa_rainbow_color',eax=(i*180//count+(i+1)*180//count)//2)[0])
        assert set(values)=={0x80000000|i for i in allowed},values
        d.resume()
    else:
        for i,y in enumerate([368,385,407,430,455,480,505,530,544]):
            click(32,y);click(300+i*30,250);move(400,200);shot('picker-color-'+str(i))
            with Image.open(out/('picker-color-'+str(i)+'.png')) as im:assert im.getpixel((30,y))==im.getpixel((300+i*30,250))
    print('PASS picker mode',mode,'matches available colors and painted pixels',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
