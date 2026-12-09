from _display_env import *
sym.update(symbols('display_manager.lst',0xE20000))
try:
    time.sleep(8);key('ret',6)
    d=Debug();d.put('ui_ru',0,1);d.call('redraw');d.resume()
    move(900,690);cmd('mouse_button 2');time.sleep(.25);cmd('mouse_button 0');time.sleep(.25)
    assert readstate('wu_menu',1)==1
    mx=readstate('wu_menu_x');my=readstate('wu_menu_y');click(mx+50,my+20)
    assert readstate('d2_st',1)==1 and readstate('st_sec',1)==4
    x=readstate('st_x');y=readstate('st_y');shot('wallpaper-settings-en')
    for i in [1,2,0]:
        click(x+70+i*184,y+210)
        assert readstate('wu_style',1)==i,(i,readstate('wu_style',1))
        assert readstate('wp_active',1)==0
    move(x+80,y+210);down();move(x+580,y+245);up()
    assert readstate('wu_style',1)==0,'Outside release activated preset'
    move(x+80,y+340);down();move(x+570,y+340);assert readstate('cu_kind',1)==1;up()
    assert readstate('wu_color')>>24==1
    d=Debug();cfg=d.read(0x400000,1);d.call('st_save');d.put('ui_ru',1,1);d.call('redraw');d.resume();shot('wallpaper-settings-ru')
    # The five tabs, and one-click return from an open View dropdown.
    for ru in [0,1]:
        d=Debug();d.put('ui_ru',ru,1);d.call('redraw');d.resume()
        for tab,dx in [(0,50),(1,150),(2,250),(4,480)]:
            click(x+350,y+106);assert readstate('st_sec',1)==3
            click(x+530,y+155);assert readstate('vu_drop',1)==1
            click(x+dx,y+106);assert readstate('st_sec',1)==tab,(ru,tab,readstate('st_sec',1))
            assert readstate('vu_drop',1)==0
    click(x+480,y+106);click(x+80,y+371)
    assert readstate('d2_dlg',1)==2 and readstate('dl_app',1)==4
    d=Debug();d.put('d2_dlg',0,1);d.put('d2_st',0,1);d.put('wu_style',1,1);d.put('wu_color',0x0140cfcf);d.put('render_desktop_valid',0,1);d.call('redraw');d.resume();shot('wallpaper-shapes')
    d=Debug();d.put('wu_style',2,1);d.put('wu_color',0x01ffffff);d.put('render_desktop_valid',0,1);d.call('redraw');d.resume();shot('wallpaper-logo')
    print('PASS desktop menu, EN/RU tabs, preset release/cancel, captured snapped slider, image dialog and native logo wallpaper',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
