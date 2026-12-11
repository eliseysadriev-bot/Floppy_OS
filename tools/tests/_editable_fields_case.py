from _display_env import *
sym['tr_in']=0x1A8000
sym['clip_buf']=0x190000
sym['d2_nm']=0x42102
sym.update({'d2_text':0x34100,'d2_itge':0x48100,'d2_paint':0x38100})
sym.update(symbols('paintsys.lst',0x38000));sym.update(symbols('itgesys.lst',0x48000))
def name(d):return d.read(sym['dl_name'],15).split(b'\0')[0]
def type_text(text):
    for c in text:key('dot' if c=='.' else 'spc' if c==' ' else c)
def check_name(expected,caret=None):
    d=Debug();assert name(d)==expected,(name(d),expected)
    if caret is not None:assert d.get('dl_car',1)==caret,(d.get('dl_car',1),caret)
    d.resume()
try:
    time.sleep(8);key('ret',7)
    d=Debug();d.put('ui_ru',0,1);d.put('kb_ru',0,1);d.call('text_open');d.resume()
    type_text('secret floppy')
    for opener,suffix in [('dlg_open',b'.txt'),('dlg_open_p',b'.pcf'),('dlg_open_i',b'.sga'),('dlg_open_x',b'.sga')]:
        d=Debug();d.call(opener,eax=1);assert name(d)==suffix,(opener,name(d));assert d.get('dl_len',1)==4;d.resume()
        key('end');key('shift-left');key('shift-left');key('shift-left');key('ctrl-c')
        d=Debug();assert d.get('clip_len')==3;assert d.read(sym['clip_buf'],3)==suffix[1:],(opener,d.read(sym['clip_buf'],3),suffix);d.resume()
        key('ctrl-x');check_name(b'.',1);key('ctrl-v');check_name(suffix,4)
        key('home');key('a');check_name(b'a'+suffix,1)
        key('right');key('delete');check_name(b'a.'+suffix[2:],2)
        key('home');key('shift-end');key('b');check_name(b'b',1)
        key('ctrl-a');key('backspace');check_name(b'',0)
        d=Debug();d.call('dlg_cancel');d.resume()
    print('PASS all Save to dialogs expose editable suffix, arrows, Shift selection, Delete and shared clipboard',flush=True)
    # Save the real secret text with the edited .sec suffix and reopen it.
    key('ctrl-t',.5);key('ctrl-a');type_text('egg.sec');shot('save-editable-sec');key('ret',.8)
    if readstate('d2_conf',1):key('ret',.8)
    shot('after-secret-save');d=Debug();assert d.get('d2_dlg',1)==0,{'dialog':d.get('d2_dlg',1),'error':d.get('d2_err',1),'confirm':d.get('d2_conf',1),'name':name(d),'nm':d.get('d2_nm',1)};assert not d.call('fs_setdisk',eax=0)[1]&1;d.put('fs3_folder_id',0);d.write(0x2F1000,b'egg.sec\0');assert not d.call('file_read',esi=0x2F1000)[1]&1;assert d.read(0x400000,13)==b'secret floppy'
    d.call('text_open_named',eax=0,esi=0x2F1000);assert d.get('d2_egg',1)==1;d.resume();shot('saved-secret-opened');time.sleep(1.2);key('spc',.4)
    print('PASS Save to .sec writes text and reopening activates the secret',flush=True)
    d=Debug();d.call('files_open');d.put('fl_disk',0,1);d.call('nm_open',eax=2);assert name(d)==b'.txt';d.resume()
    key('end');key('left');key('delete');check_name(b'.tx',3);key('home');key('a');check_name(b'a.tx',1);key('esc')
    print('PASS FloFile Name shares navigation and deletion',flush=True)
    d=Debug();d.put('d2_files',0,1);d.put('d2_text',0,1);d.call('tr_open');d.resume()
    type_text('abcd');key('left');key('left');key('x')
    d=Debug();assert d.read(sym['tr_in'],5)==b'abxcd';assert d.get('tr_caret',1)==3;d.resume()
    key('delete');key('backspace')
    d=Debug();assert d.read(sym['tr_in'],3)==b'abd';assert d.get('tr_inlen',1)==3;d.resume()
    key('home');key('shift-right');key('shift-right');key('ctrl-x')
    d=Debug();assert d.read(sym['tr_in'],1)==b'd';assert d.read(sym['clip_buf'],2)==b'ab';d.resume()
    key('ctrl-v');key('end');key('z');key('home');shot('terminal-caret-home')
    d=Debug();assert d.read(sym['tr_in'],4)==b'abdz';assert d.get('tr_caret',1)==0;d.resume()
    key('ctrl-a');key('backspace');type_text('a'*70);key('home');key('right');key('b');key('end');key('backspace')
    d=Debug();assert d.get('tr_inlen',1)==70;assert d.read(sym['tr_in'],70)==b'ab'+b'a'*68;d.call('tr_exit');d.resume()
    print('PASS terminal insertion, forward/back deletion, arrows, Shift clipboard and wrapped command edits',flush=True)
    d=Debug();d.call('paint_open');d.put('pa_text',1,1);d.put('pa_tx',80);d.put('pa_ty',80);d.put('pa_tx0',80);d.call('pa_textkey',eax=0x93);assert d.get('pa_tx')==72;d.call('pa_textkey',eax=0x90);assert d.get('pa_ty')==64;d.call('pa_textkey',eax=0x94);assert d.get('pa_tx')==80;d.call('pa_textkey',eax=0x91);assert d.get('pa_ty')==80;d.call('pa_endtext');d.call('paint_close');d.resume()
    print('PASS Paint bitmap-text insertion cursor moves without drawing glyphs',flush=True)
finally:
    if q.poll() is None:cmd('quit')
    q.wait(timeout=10);log.close()
