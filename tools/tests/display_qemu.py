"""Display/View checks on disposable images. Python/Pillow are host tools only.
Run from any directory; set NASM and QEMU to override the executable paths.
--full includes all hardware color modes, reboot rollback and hibernation.
"""
from pathlib import Path
import hashlib,os,shutil,subprocess,sys,tempfile
root=Path(__file__).resolve().parents[2]
nasm=os.environ.get('NASM') or shutil.which('nasm')
qemu=os.environ.get('QEMU') or shutil.which('qemu-system-i386')
if os.name=='nt':
    nasm=nasm or str(Path(os.environ['LOCALAPPDATA'])/'bin/NASM/nasm.exe')
    qemu=qemu or 'C:/Program Files/qemu/qemu-system-i386.exe'
if not nasm or not qemu:raise SystemExit('Set NASM and QEMU executable paths.')
images=['pm.img','disk_o.img']
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').digest()
original={n:digest(root/n) for n in images}
stage=Path(tempfile.mkdtemp(prefix='floppy-display-test-'))
(stage/'.display-test-stage').write_text('disposable display test\n',encoding='ascii')
print('Disposable test directory:',stage,flush=True)
env=dict(os.environ,FLOPPY_TEST_QEMU=qemu,NASM=nasm)
env.pop('FLOPPY_TEST_VIEW',None);env.pop('FLOPPY_TEST_NO_EXT',None)
def run(case,args=(),view=None):
    e=env.copy()
    if view is not None:e['FLOPPY_TEST_VIEW']=__import__('json').dumps(view)
    print('Checking '+case+' '+str(view or list(args)),flush=True)
    result=subprocess.run([sys.executable,'tools/tests/'+case+'.py',*args],cwd=stage,env=e,capture_output=True,text=True,timeout=300)
    print(result.stdout,end='',flush=True)
    if result.returncode:print(result.stderr,end='',flush=True);result.check_returncode()
    results.append({'case':case,'args':list(args),'view':view,'passed':True})
    (stage/'results.json').write_text(__import__('json').dumps(results,indent=2),encoding='utf-8')
results=[]
try:
    shutil.copytree(root/'src',stage/'src')
    shutil.copytree(root/'tools/tests',stage/'tools/tests',ignore=shutil.ignore_patterns('__pycache__'))
    for n in images:shutil.copyfile(root/n,stage/n)
    subprocess.run([sys.executable,'tools/tests/build_stage_display.py'],cwd=stage,env=env,check=True)
    for name in ['_paint_rgb_case','_display_apps_case','_display_windows_case','_view_controls_case','_save_cursor_case','_system_outline_case','_view_tabs_case','_wallpaper_settings_case','_wallpaper_background_case','_wallpaper_color_case','_wallpaper_corners_case','_settings_geometry_case','_calc_max_drag_case','_terminal_close_case','_view_confirm_case','_picker_snap_case','_palette_cache_case','_picker_modes_case','_display_native_case','_display_itge_pcf_case','_display_text_case','_display_setup_case','_display_com_case','_display_wallpaper_case']:
        run(name)
    run('_display_paint_view_case',view=[800,600,4,100,100])
    run('_display_paint_view_case',view=[1024,768,4,125,114])
    run('_display_fallback_case')
    if '--full' in sys.argv:
        for mode in [0,1,2]:
            run('_picker_modes_case',view=[1024,768,mode,100,100]);run('_picker_snap_case',view=[1024,768,mode,100,100])
        subprocess.run([sys.executable,'tools/tests/display_modes_suite.py'],cwd=stage,env=env,check=True,timeout=900)
        for name in ['_view_long_list_case','_view_apply_case','_view_font_case','_view_safety_case']:run(name)
        run('_display_hibernate_case');run('_display_hibernate_case',['--keep-hibernate','--keep-window-prefs'])
finally:
    # The helper and all guest mutations are restricted to this marked directory.
    pid=stage/'test-wallpaper/qemu.pid'
    if pid.exists() and os.name=='nt':
        # Match the unique test name before touching a leftover process.
        pid_value=int(pid.read_text())
        query=f"Get-CimInstance Win32_Process -Filter 'ProcessId={pid_value}' | Select-Object -ExpandProperty CommandLine"
        line=subprocess.run(['powershell','-NoProfile','-Command',query],capture_output=True,text=True).stdout
        if '-name '+stage.name+' ' in line:
            subprocess.run(['powershell','-NoProfile','-Command',f'Stop-Process -Id {pid_value} -ErrorAction SilentlyContinue'])
    for n in images+['calendarsys.bin','calendarsys.full.bin']:(stage/n).unlink(missing_ok=True)
    for n in images:assert digest(root/n)==original[n],n+' changed during the test'
print('PASS source images unchanged; PNG evidence remains in',stage/'test-wallpaper',flush=True)
