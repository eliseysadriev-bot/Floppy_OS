from _display_env import *
try:
    time.sleep(8);key('ret',7)
    d=Debug()
    for ru in [0,1]:
        d.put('ui_ru',ru,1)
        for step in [9,10,11,12,13]:
            d.put('ist_st',step,1);d.call('ist_draw');assert d.get('ist_x')*2+d.get('ist_w')==1024;assert d.get('ist_y')*2+d.get('ist_h')==768
            if step==13:
                assert d.get('ist_choice_x')==d.get('ist_x')+24
                assert d.get('ist_nav_y')+36<d.get('ist_y')+d.get('ist_h')
                d.put('m_x',d.get('ist_choice_x')+10);d.put('m_y',d.get('ist_option_y')+17);assert d.call('ist_mouse_hit')[0]&255==1
            raw_shot('setup-'+str(ru)+'-'+str(step))
    d.put('ist_st',0,1);d.resume()
    print('PASS centered native installer languages/layout/time zone/startup/profiles at1024',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
