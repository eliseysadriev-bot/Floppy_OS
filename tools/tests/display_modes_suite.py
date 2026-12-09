import subprocess,sys
cases=[(1024,768,0,100,100),(1024,768,1,100,100),(1024,768,2,100,100),(1024,768,3,100,100),(1024,768,4,100,100),(800,600,3,100,100),(640,480,4,100,100),(640,400,3,100,100),(320,200,3,100,100),(1024,768,4,125,114)]
for case in cases:subprocess.run([sys.executable,'tools/tests/_display_mode_case.py',*[str(v) for v in case]],check=True,timeout=70)
