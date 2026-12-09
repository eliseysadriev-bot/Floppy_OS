from _display_env import *
sym.update(symbols('paintsys.lst',0x38000));sym.update({'pa_tool':0x38102,'pa_drag':0x38101})
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.call('paint_open');mode=int.from_bytes(d.read(0x63020,4),'little');d.resume()
    count=[2,4,16,36,180][mode];seen={}
    for row in sorted(set([0,179]+[min(179,i*180//count+2) for i in range(count)][:16])):
        d=Debug();d.put('m_y',366+row);d.call('pa_colset');col=d.get('pa_col');pos=d.get('pa_pick_pos');d.resume()
        if col in seen:assert seen[col]==pos
        seen[col]=pos
    if mode<3:assert len(set(seen.values()))==[2,4,16][mode],seen
    d=Debug();sample=d.call('pa_rainbow_color',eax=125)[0];w=d.get('pa_w');d.write(0x2400000+(10*w+10)*4,struct.pack('<I',sample));d.call('redraw');d.resume()
    click(24,240);assert readstate('pa_tool',1)==6;click(118,100)
    d=Debug();assert d.get('pa_col')==sample,(hex(d.get('pa_col')),hex(sample));pos=d.get('pa_pick_pos');assert d.call('pa_rainbow_color',eax=pos)[0]==sample;d.resume()
    click(24,108);click(200,150)
    d=Debug();assert d.read(0x2400000+(60*w+92)*4,4)==struct.pack('<I',sample);d.resume()
    click(972,18)
    d=Debug();x,y,ww,hh=struct.unpack('<4I',d.read(sym['aw_rect']+48,16));newcolor=d.call('pa_rainbow_color',eax=60)[0];d.write(0x2400000+(20*w+20)*4,struct.pack('<I',newcolor));d.call('redraw');d.resume()
    click(x+24,y+226);assert readstate('pa_tool',1)==6;click(x+130,y+112)
    d=Debug();assert d.get('pa_col')==newcolor,(hex(d.get('pa_col')),hex(newcolor));assert d.call('pa_rainbow_color',eax=d.get('pa_pick_pos'))[0]==newcolor;assert d.read(0x2400000+(20*w+20)*4,4)==struct.pack('<I',newcolor);d.resume();shot('pipette-snapped-'+str(mode))
    print('PASS mode',mode,'stable color stops, real pipette selection/marker, brush color and windowed pipette',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
