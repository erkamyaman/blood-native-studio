import json, os, subprocess, sys, tempfile, tkinter as tk
from pathlib import Path
from tkinter import filedialog, messagebox, simpledialog

base = Path(__file__).resolve().parent
binary = base / ('studio-core.exe' if os.name == 'nt' else 'studio-core')
flags = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
def core(event, *args):
    return subprocess.run([str(binary), event], input=json.dumps(args,ensure_ascii=False).encode(),
        stdout=subprocess.PIPE, check=True, creationflags=flags).stdout.decode()

ui = json.loads(core('window'))
root = tk.Tk()
root.title(ui['title'])
root.geometry(f"{ui['width']}x{ui['height']}")
root.minsize(620,400)
bar = tk.Frame(root,bg=ui['panel'])
bar.pack(fill='x')
status = tk.StringVar(value='Open a Plasma project file or save this starter as src/main.blood')
tk.Label(root,textvariable=status,anchor='w',bg=ui['panel'],fg=ui['foreground'],padx=16,pady=8).pack(side='bottom',fill='x')
editor = tk.Text(root,undo=True,wrap='none',bg=ui['background'],fg=ui['foreground'],
                 insertbackground=ui['accent'],font=('TkFixedFont',13),padx=18,pady=16,borderwidth=0)
scroll = tk.Scrollbar(root,command=editor.yview)
scroll.pack(side='right',fill='y')
editor.configure(yscrollcommand=scroll.set)
editor.pack(fill='both',expand=True)
path = None
saved = ''
def text():
    return editor.get('1.0','end-1c')
def load(value, file=None):
    global path,saved
    path,saved = file,value if file else ''
    editor.delete('1.0','end')
    editor.insert('1.0',value)
    editor.edit_reset()
    root.title(ui['title']+'   /   '+(str(file) if file else 'Untitled'))

def leave():
    return text()==saved or messagebox.askyesno('Unsaved edits','Discard your unsaved changes?')

def save(file):
    global path,saved
    value=text()
    expected=saved if path==file else ''
    previous=file.read_bytes().decode() if file.exists() else ''
    if path==file and not file.exists():
        raise ValueError('File removed outside Studio. Save to another location.')
    choice=core('save',previous,expected,value)
    if choice=='conflict':
        raise ValueError('File changed or already exists. Your buffer is untouched.')
    if path is None:
        with file.open('xb') as stream:
            stream.write(value.encode())
    elif choice=='write':
        file.write_bytes(value.encode())
    saved,path=value,file
    root.title(ui['title']+'   /   '+str(path))
    status.set('Saved '+str(file))

def action(event):
    try:
        if event=='open' and leave():
            name=filedialog.askopenfilename(filetypes=[('Blood','*.blood')])
            if name:
                file=Path(name)
                load(file.read_bytes().decode(),file)
                status.set(str(file))
        elif event=='save':
            name=path or filedialog.asksaveasfilename(defaultextension='.blood')
            if name: save(Path(name))
        elif event=='design':
            title=simpledialog.askstring('Design','Title for a new starter screen')
            if title and leave(): load(core('design',title))
        elif event in ('check','test','verify'):
            if not path or text()!=saved: raise ValueError('Save your work first.')
            project=next((p for p in path.parents if (p/'src/package.blood').is_file()),None)
            if not project: raise ValueError('Open a project with src/package.blood.')
            plan=json.loads(core(event,str(project),'rules' if (project/'verify.json').is_file() else 'none'))
            cmd=[plan['tool'],*plan['args']]
            if plan['tool']=='node':
                runtime=os.getenv('BLOOD_NATIVE')
                if not runtime: raise ValueError('Set BLOOD_NATIVE to your Blood Native checkout for Verify.')
                cmd.insert(1,str(Path(runtime).resolve()/'packages/blood-native/bin/blood-native.mjs'))
            if not messagebox.askyesno('Run project code?',str(project)+'\n'+str(cmd)): return
            out=tempfile.TemporaryFile()
            proc=subprocess.Popen(cmd,cwd=project,stdout=out,stderr=subprocess.STDOUT,creationflags=flags)
            status.set(event+' running…')
            def finish():
                if proc.poll() is None:
                    root.after(100,finish)
                    return
                out.seek(0)
                result=out.read(64000).decode(errors='replace')
                out.close()
                status.set(event+' exited '+str(proc.returncode))
                panel=tk.Toplevel(root)
                panel.title(event)
                log=tk.Text(panel,wrap='word')
                log.pack(fill='both',expand=True)
                log.insert('end',result)
                log.configure(state='disabled')
            finish()
    except (OSError,ValueError,subprocess.SubprocessError) as error:
        messagebox.showerror('Studio',str(error))

for title,event in ui['actions']:
    tk.Button(bar,text=title,command=lambda key=event: action(key),fg=ui['foreground'],
              bg=ui['panel'],relief='flat',padx=12,pady=8).pack(side='left')
root.protocol('WM_DELETE_WINDOW',lambda: leave() and root.destroy())
load(ui['screen'])
if '--smoke' in sys.argv:
    root.update()
    with tempfile.TemporaryDirectory() as tmp:
        file=Path(tmp)/'main.blood'
        load(core('design','Merhaba 🩸'))
        save(file)
        assert 'Merhaba' in file.read_text(encoding='utf8')
        file.write_bytes(b'external edit')
        try: save(file)
        except ValueError: pass
        else: raise AssertionError('conflicting write allowed')
        assert file.read_bytes()==b'external edit'
    root.destroy()
else:
    root.mainloop()
