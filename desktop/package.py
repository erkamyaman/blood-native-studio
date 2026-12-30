import hashlib, os, shutil, subprocess, sys, urllib.request
from pathlib import Path

def run(*cmd):
    subprocess.run(cmd,check=True)

win=os.name=='nt'
out=Path('dist')
out.mkdir(exist_ok=True)
core=out/('studio-core.exe' if win else 'studio-core')
run('blood','build','studio.main','-o',core)
run(sys.executable,'-m','PyInstaller','--noconfirm','--windowed','--onedir','--name','Studio',
    '--add-binary',str(core)+':.','--add-data','LICENSE:.','desktop/studio.py')
if win:
    run(out/'Studio/Studio.exe','--smoke')
    shutil.make_archive('dist/Studio-Windows-x64','zip',out,'Studio')
else:
    app=out/'Studio'
    (app/'AppRun').symlink_to('Studio')
    shutil.copy('assets/icon.png',app/'studio.png')
    (app/'studio.desktop').write_text('[Desktop Entry]\nType=Application\nName=Blood Native Studio\nIcon=studio\nExec=Studio\nCategories=Development;IDE;\n')
    tool=out/'appimagetool'
    urllib.request.urlretrieve('https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage',tool)
    assert hashlib.sha256(tool.read_bytes()).hexdigest()=='e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03'
    tool.chmod(0o755)
    os.environ['ARCH']='x86_64'
    image=out/'Studio-Linux-x86_64.AppImage'
    run(tool,'--appimage-extract-and-run',app,image)
    run('xvfb-run','-a',app/'Studio','--smoke')
    run('xvfb-run','-a',image,'--appimage-extract-and-run','--smoke')
