import math
import queue
import re
import shutil
import threading
import bisect
import json
import os
import subprocess
import sys
import tempfile
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, font, messagebox, simpledialog

base = Path(__file__).resolve().parent
binary = base / ('studio-core.exe' if os.name == 'nt' else 'studio-core')
flags = getattr(subprocess, 'CREATE_NO_WINDOW', 0)


def core(event, *args):
    result = subprocess.run([str(binary), event], input=json.dumps(args, ensure_ascii=False).encode(),
                            stdout=subprocess.PIPE, check=True, creationflags=flags, timeout=15)
    return result.stdout.decode()


ui = json.loads(core('window'))
root = tk.Tk()
root.geometry(f"{min(ui['width'], root.winfo_screenwidth()-48)}x{min(ui['height'], root.winfo_screenheight()-110)}")
root.minsize(780, 500)
bg, panel, fg, accent, muted, focus, border = (
    ui[k] for k in ('background', 'panel', 'foreground', 'accent', 'muted', 'focus', 'border'))
root.configure(bg=border)
sans = font.nametofont('TkDefaultFont').actual('family')
mono = font.nametofont('TkFixedFont').actual('family')
root.option_add('*Font', (sans, 10))


def label(parent, title, color=muted, size=10, bold=False):
    return tk.Label(parent, text=title, bg=parent['bg'], fg=color, anchor='w',
                    font=(sans, size, 'bold' if bold else 'normal'))


def button(parent, title, callback, primary=False):
    widget = tk.Button(parent, text=title, command=callback, cursor='hand2', relief='flat',
                       font=(sans, 10, 'bold'), bg=accent if primary else parent['bg'],
                       fg=bg if primary else fg, activebackground=focus, activeforeground=accent,
                       highlightthickness=0, bd=0, padx=12, pady=7)
    widget.bind('<Enter>', lambda _: widget.configure(bg=fg if primary else border))
    widget.bind('<Leave>', lambda _: widget.configure(bg=accent if primary else parent['bg']))
    return widget


bar = tk.Frame(root, bg=panel)
bar.pack(fill='x', pady=(0, 1))
mark = tk.Canvas(bar, width=25, height=32, bg=panel, highlightthickness=0)
mark.pack(side='left', padx=(17, 6))
mark.create_polygon(12, 2, 22, 19, 2, 19, fill=accent)
mark.create_oval(2, 9, 22, 29, fill=accent, outline='')
label(bar, ui['title'], fg, 12, True).pack(side='left')
for title, event in reversed(ui['actions']):
    button(bar, title, lambda key=event: action(key), event == 'verify').pack(
        side='right', padx=(2, 16 if event == 'verify' else 2), pady=12)

foot = tk.Frame(root, bg=panel)
foot.pack(side='bottom', fill='x', pady=(1, 0))
label(foot, '●   Plasma', accent, 9, True).pack(side='left', padx=16, pady=5)
cursor = label(foot, '', muted, 9)
cursor.pack(side='right', padx=16)
status = label(foot, 'Starter screen', fg, 9)
status.pack(fill='x')
side = tk.Frame(root, bg=panel, width=202)
side.pack(side='left', fill='y', padx=(0, 1))
side.pack_propagate(False)
label(side, 'WORKSPACE', muted, 9, True).pack(fill='x', padx=16, pady=(20, 8))
for title, event, key in ui['sidebar']:
    row = tk.Frame(side, bg=panel)
    row.pack(fill='x', padx=5)
    button(row, title, lambda name=event: action(name)).pack(side='left')
    label(row, key, muted, 8).pack(side='right', padx=6)
tk.Frame(side, bg=border, height=1).pack(fill='x', padx=16, pady=16)
project_name = label(side, 'FILES', muted, 9, True)
project_name.pack(fill='x', padx=16, pady=(0, 8))
files = tk.Listbox(side, bd=0, bg=panel, fg=fg, highlightthickness=0, activestyle='none',
                   selectbackground=focus, selectforeground=accent, exportselection=False,
                   selectborderwidth=4, cursor='hand2')
files.pack(fill='both', expand=True, padx=8)
tab = tk.Frame(root, bg=bg)
tab.pack(fill='x')
crumb = label(tab, '', fg, 10, True)
crumb.pack(side='left', padx=16, pady=10)
label(tab, 'Blood', accent, 9, True).pack(side='right', padx=18)
output = tk.Frame(root, bg=panel)
output.pack(side='bottom', fill='x')
label(output, 'OUTPUT', muted, 9, True).pack(fill='x', padx=16, pady=(10, 3))
log = tk.Text(output, font=(mono, 10), height=4, bg=panel, fg=fg, bd=0,
              highlightthickness=0, padx=18, pady=5, wrap='word')


def report(title, content, color=fg):
    status.configure(text=title, fg=color)
    log.configure(state='normal')
    log.delete('1.0', 'end')
    log.insert('end', content)
    log.configure(state='disabled')


log.pack(fill='x')
report('Starter screen', 'Open src/main.blood to edit a project, or choose Design to customize this starter.')
area = tk.Frame(root, bg=bg)
area.pack(fill='both', expand=True, pady=1)
editor = tk.Text(area, undo=True, wrap='none', bg=bg, fg=fg, insertbackground=accent,
                 font=(mono, 11), padx=9, pady=10, bd=0, highlightthickness=0,
                 selectbackground=focus, selectforeground=fg, spacing3=3)
gutter = tk.Canvas(area, width=48, bg=bg, highlightthickness=0)
gutter.pack(side='left', fill='y')
scroll = tk.Scrollbar(area, command=editor.yview, width=10)
scroll.pack(side='right', fill='y')
horizontal = tk.Scrollbar(area, command=editor.xview, orient='horizontal', width=10)
horizontal.pack(side='bottom', fill='x')
editor.pack(fill='both', expand=True)
path = project = pending = running = None
saved = ''
entries = []


def redraw(first, last):
    scroll.set(first, last)
    gutter.delete('all')
    index = editor.index('@0,0')
    while True:
        info = editor.dlineinfo(index)
        if not info:
            break
        gutter.create_text(41, info[1], text=index.split('.')[0], fill=muted, anchor='ne', font=(mono, 11))
        index = editor.index(index + ' +1line')


editor.configure(yscrollcommand=redraw, xscrollcommand=horizontal.set)


def text():
    return editor.get('1.0', 'end-1c')


def position(_=None):
    line, col = editor.index('insert').split('.')
    cursor.configure(text=f'Ln {line}    Col {int(col)+1}     UTF-8')


def highlight():
    global pending
    pending = None
    for tag in editor.tag_names():
        if tag.startswith('syntax'):
            editor.tag_delete(tag)
    value = text()
    if len(value) > 120000:
        return
    # Blood spans use UTF-16. Convert to Tk character offsets for each token boundary.
    extra = [i+n+1 for n, i in enumerate(i for i, c in enumerate(value) if ord(c) > 65535)]
    def index(offset):
        return f'1.0 + {offset-bisect.bisect_left(extra, offset)} chars'
    try:
        for token in json.loads(core('highlight', value)):
            name = 'syntax'+str(token['color'])
            if name not in editor.tag_names():
                editor.tag_configure(name, foreground=f"#{token['color']:06x}")
            editor.tag_add(name, index(token['start']), index(token['start']+token['length']))
        editor.tag_raise('sel')
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        report('Highlighting unavailable', str(error), accent)


def changed(_=None):
    global pending
    if not editor.edit_modified():
        return
    editor.edit_modified(False)
    crumb.configure(text=(path.name if path else 'Untitled.blood')+('     ●' if text()!=saved else ''))
    if pending:
        root.after_cancel(pending)
    pending = root.after(240, highlight)
    position()


def refresh():
    global project, entries
    project = next((p for p in path.parents if (p/'src/package.blood').is_file()), None) if path else None
    entries = [path]
    if project:
        names = sorted(p.relative_to(project).as_posix() for p in (project/'src').rglob('*.blood')
                       if p.is_file() and p.resolve().is_relative_to(project.resolve()))
        entries = [project/p for p in json.loads(core('project', *names))]
        if path not in entries:
            entries.append(path)
    project_name.configure(text=project.name if project else 'FILES')
    files.delete(0, 'end')
    for file in entries:
        title = file.relative_to(project).as_posix() if project else file.name if file else 'Untitled.blood'
        files.insert('end', '  '+title)
    files.selection_set(entries.index(path))
    root.title(ui['title']+'   /   '+(str(path) if path else 'Untitled'))
    crumb.configure(text=path.name if path else 'Untitled.blood')


def load(value, file=None):
    global path, saved
    path, saved = file, value
    editor.delete('1.0', 'end')
    editor.insert('1.0', value)
    editor.edit_reset()
    editor.mark_set('insert', '1.0')
    editor.see('1.0')
    editor.focus_set()
    refresh()
    position()


def leave():
    return text()==saved or messagebox.askyesno('Unsaved edits','Discard your unsaved changes?')


def save(file):
    global path, saved
    value = text()
    if path != file:
        with file.open('xb') as stream:
            stream.write(value.encode())
    else:
        previous = file.read_bytes().decode()
        choice = core('save', previous, saved, value)
        if choice == 'conflict':
            raise ValueError('File changed outside Studio. Save as a new file to keep your edits.')
        if choice == 'write':
            file.write_bytes(value.encode())
    saved, path = value, file
    refresh()
    status.configure(text='Saved '+file.name, fg=fg)


marker = '// Studio layout '


def generate(items):
    meta = json.dumps(items, ensure_ascii=False, sort_keys=True, separators=(',', ':')).replace('/', r'\/')
    return core('generate', meta) + marker + meta + '\n'


def restore(value):
    if value == ui['screen']:
        return ui['form']
    line = value.rstrip('\n').rsplit('\n', 1)[-1]
    if line.startswith(marker):
        try:
            items = json.loads(line[len(marker):])
            if generate(items) == value:
                return items
        except (ValueError, subprocess.SubprocessError, RecursionError):
            pass
    return []


def designer():
    original = text()
    state = dict(items=restore(original), selected=0)
    undo, redo = [], []
    dialog = tk.Toplevel(root, bg=bg)
    dialog.title('Screen designer')
    dialog.geometry(f'{min(1060,root.winfo_screenwidth()-40)}x{min(680,root.winfo_screenheight()-90)}')
    dialog.transient(root)
    top = tk.Frame(dialog, bg=panel)
    top.pack(fill='x', pady=(0, 1))
    label(top, 'Screen designer', fg, 13, True).pack(side='left', padx=16, pady=14)
    left = tk.Frame(dialog, bg=panel)
    left.pack(side='left', fill='y')
    right = tk.Frame(dialog, bg=panel)
    right.pack(side='right', fill='y')
    label(left, 'ADD CONTROL', muted, 9, True).pack(anchor='w', padx=14, pady=12)
    grid = tk.Frame(left, bg=panel)
    grid.pack(fill='x', padx=10)
    for i, name in enumerate(ui['controls']):
        button(grid, name, lambda k=i: edit('add', k)).grid(row=i//2, column=i%2, sticky='ew')
    label(left, 'LAYERS   /   DRAG TO REORDER', muted, 9, True).pack(anchor='w', padx=14, pady=12)
    layers = tk.Listbox(left, bg=panel, fg=fg, bd=0, highlightthickness=0, width=25,
                        selectbackground=focus, selectforeground=accent, exportselection=False)
    layers.pack(fill='both', expand=True, padx=10, pady=(0,12))
    label(right, 'INSPECTOR', muted, 9, True).pack(anchor='w', padx=14, pady=12)
    kind = label(right, '', fg, 15, True)
    kind.pack(anchor='w', padx=14)
    caption = tk.Entry(right, bg=bg, fg=fg, insertbackground=accent, width=23, relief='flat')
    caption.pack(fill='x', padx=14, pady=14, ipady=7)
    size = tk.Spinbox(right, from_=12, to=40, width=6, state='readonly', readonlybackground=bg,
                      fg=fg, command=lambda: edit('style', size=int(size.get())))
    size.pack(anchor='w', padx=14)
    colors = tk.Frame(right, bg=panel)
    colors.pack(anchor='w', padx=12, pady=14)
    for i, color in enumerate(ui['palette']):
        tk.Button(colors, bg=color, width=2, relief='flat',
                  command=lambda k=i: edit('style', tint=k)).pack(side='left', padx=2)
    for title, op, i in [('Move up','arrange',0),('Move down','arrange',1),
                         ('Duplicate','duplicate',0),('Remove','arrange',2)]:
        button(right, title, lambda a=op,b=i: edit(a,b)).pack(fill='x', padx=10, pady=2)
    note = label(dialog, '', muted, 9)
    note.pack(side='bottom', pady=12)
    canvas = tk.Canvas(dialog, bg=bg, highlightthickness=0, width=300)
    rail = tk.Scrollbar(dialog, command=canvas.yview)
    rail.pack(side='right', fill='y')
    canvas.configure(yscrollcommand=rail.set)
    canvas.pack(fill='both', expand=True, padx=12, pady=10)
    code = tk.Text(dialog, bg=bg, fg=fg, font=(mono,10), width=35, wrap='none')
    def draw():
        layers.delete(0,'end')
        canvas.delete('all')
        items = state['items']
        idx = state['selected']
        current = items[idx] if items else None
        caption.delete(0,'end')
        caption.insert(0,current['caption'] if current else '')
        kind.configure(text=current['kind'] if current else 'Add a control')
        size.configure(state='normal')
        size.delete(0,'end')
        size.insert(0,str(current['size'] if current else 16))
        size.configure(state='readonly')
        y = 20
        width = min(380,max(200,canvas.winfo_width()-24))
        x = (canvas.winfo_width()-width)/2
        nested = False
        count = sum(it['kind']=='Task' for it in items)
        for i,it in enumerate(items):
            k = it['kind']
            title = it['caption']
            layers.insert('end', '  '+k+'   '+title[:14])
            if k=='Section':
                nested = True
                y += 10
            indent = 16 if nested and k!='Section' else 0
            tint = ui['palette'][it['tint']]
            solid = k in ('Button','Reset')
            title = {'Switch':'◉  ', 'Task':'○  '}.get(k,'')+title
            if k=='Progress':
                title += f'   0 / {count}'
            tag = 'item'+str(i)
            start = x+indent
            content = canvas.create_text(start+14,y+12,text=title,anchor='nw',width=width-indent-28,
                                         font=(sans,round(it['size']*.72),'bold' if k!='Text' else 'normal'),
                                         fill=bg if solid else tint,tags=tag)
            bottom = canvas.bbox(content)[3]+12
            rect = canvas.create_rectangle(start,y,x+width,bottom,fill=tint if solid else panel,
                                           outline=accent if i==idx else border,width=2,tags=tag)
            canvas.tag_lower(rect,content)
            canvas.tag_bind(tag,'<Button-1>',lambda e,j=i: edit('select',j))
            y = bottom + 10
        canvas.configure(scrollregion=(0,0,canvas.winfo_width(),y))
        if items:
            layers.selection_set(idx)
            layers.see(idx)
        note.configure(text='Design preview   /   '+str(len(items))+' layers' if items else 'Choose a control or load Sample')
        if code.winfo_manager():
            code.configure(state='normal')
            code.delete('1.0','end')
            if items:
                code.insert('1.0',generate(items))
            code.configure(state='disabled')
    def change(next_state, record=True):
        nonlocal state
        if record and state != next_state:
            undo.append(state)
            del undo[:-80]
            redo.clear()
        state = next_state
        draw()
    def edit(op,index=0,**params):
        if op!='add' and not state['items']:
            return
        if op!='caption':
            rename()
        item = state['items'][state['selected']] if state['items'] else {}
        data = dict(action=op,state=state,index=index,size=item.get('size',16),tint=item.get('tint',0),text='')
        data.update(params)
        change(json.loads(core('edit',json.dumps(data))),op!='select')
    def rename(_=None):
        if state['items'] and caption.get()!=state['items'][state['selected']]['caption']:
            edit('caption',text=caption.get())
    caption.bind('<Return>',rename)
    caption.bind('<FocusOut>',rename)
    def drop(event):
        if state['items'] and 0<=event.y<layers.winfo_height() and 0<=event.x<layers.winfo_width():
            edit('move',layers.nearest(event.y))
        return 'break'
    def select(event):
        if state['items']:
            edit('select',layers.nearest(event.y))
        return 'break'
    layers.bind('<Button-1>',select)
    layers.bind('<ButtonRelease-1>',drop)
    def history(src,dst):
        if src:
            dst.append(state)
            change(src.pop(),False)
    def toggle():
        if code.winfo_manager():
            code.pack_forget()
            canvas.pack(fill='both',expand=True,padx=12,pady=10)
            rail.configure(command=canvas.yview)
        else:
            canvas.pack_forget()
            code.pack(fill='both',expand=True)
            rail.configure(command=code.yview)
            code.configure(yscrollcommand=rail.set)
        draw()
    def apply():
        rename()
        if not state['items'] or text()!=original:
            note.configure(text='Add a control or reopen the designer if the editor changed.')
            return
        result = generate(state['items'])
        if not messagebox.askyesno('Use screen?', 'Replace the editor contents? Review before saving.',parent=dialog):
            return
        dialog.destroy()
        editor.edit_separator()
        editor.replace('1.0','end-1c',result)
        editor.edit_separator()
        report('Screen ready','Review the generated Blood code. Ctrl+Z undoes this change.')
    def command(fn):
        rename()
        fn()
    for title,fn in [('Use screen',apply),('Blood code',toggle),('Redo',lambda: history(redo,undo)),
                     ('Undo',lambda: history(undo,redo)),('Sample',lambda: change(dict(items=ui['form'],selected=0))),
                     ('Blank',lambda: change(dict(items=[],selected=0)))]:
        button(top,title,lambda f=fn: command(f),title=='Use screen').pack(side='right',padx=3)
    size.bind('<ButtonPress-1>',rename)
    dialog.bind('<Escape>',lambda _: dialog.destroy())
    dialog.wait_visibility()
    dialog.grab_set()
    canvas.bind('<Configure>',lambda _: draw() if caption.focus_get()!=caption else None)
    draw()
    dialog.edit_layer = edit
    dialog.get_items = lambda: state['items']
    return dialog


def emulator_ids(data):
    return [m.group(1) for m in re.finditer(r'^(emulator-[0-9]+)\s+device\s*$',data,re.M)]


def devices():
    adb = shutil.which('adb')
    if not adb:
        for env in ('ANDROID_HOME','ANDROID_SDK_ROOT'):
            if os.getenv(env):
                adb = shutil.which('adb',path=str(Path(os.environ[env])/'platform-tools'))
                if adb:
                    break
    if not adb:
        raise ValueError('Install Android platform-tools and set ANDROID_HOME or put adb on PATH.')
    dialog = tk.Toplevel(root,bg=bg)
    dialog.title('Android emulators')
    dialog.geometry('460x640')
    label(dialog,'Android emulators',fg,14,True).pack(anchor='w',padx=16,pady=12)
    status_line = label(dialog,'Start an emulator, select it and choose Preview.')
    status_line.pack(anchor='w',padx=16)
    choices = tk.Listbox(dialog,height=3,exportselection=False,bg=panel,fg=fg,selectbackground=focus,
                         selectforeground=accent,highlightthickness=0,bd=0)
    choices.pack(fill='x',padx=16,pady=10)
    bar = tk.Frame(dialog,bg=panel)
    bar.pack(fill='x')
    screen = label(dialog,'Preview shows the entire emulator screen.')
    screen.configure(anchor='center')
    screen.pack(fill='both',expand=True,pady=10)
    jobs = queue.Queue()
    version = 0
    data = None
    def stop():
        nonlocal version
        version += 1
        status_line.configure(text='Paused')
    def request(serial=None):
        token = version
        def work():
            try:
                def run(*args):
                    return subprocess.check_output([adb,*args],timeout=8,creationflags=flags,
                                                   stderr=subprocess.DEVNULL,stdin=subprocess.DEVNULL)
                if serial is None:
                    value = emulator_ids(run('devices').decode())
                else:
                    if run('-s',serial,'shell','getprop','ro.kernel.qemu').strip()!=b'1':
                        raise ValueError('Choose a running emulator.')
                    value = run(*json.loads(core('capture',serial))['args'])
                    if len(value)>24000000 or not value.startswith(b'\x89PNG\r\n\x1a\n'):
                        raise ValueError('Invalid capture.')
                jobs.put((token,value,None))
            except (OSError,ValueError,subprocess.SubprocessError) as error:
                jobs.put((token,None,str(error)))
        threading.Thread(target=work,daemon=True).start()
        def poll():
            nonlocal data
            if token!=version:
                return
            while True:
                try:
                    generation,value,error = jobs.get_nowait()
                except queue.Empty:
                    dialog.after(60,poll)
                    return
                if generation==token:
                    break
            if error:
                status_line.configure(text='Disconnected. Refresh and select an emulator.')
            elif serial is None:
                choices.delete(0,'end')
                for name in value:
                    choices.insert('end',name)
                status_line.configure(text='Choose a device to preview.' if value else 'No running emulators. Boot one and refresh.')
            else:
                try:
                    frame = tk.PhotoImage(data=value,format='png')
                    factor = max(1,math.ceil(max(frame.width()/max(1,screen.winfo_width()),
                                                 frame.height()/max(1,screen.winfo_height()))))
                    screen.frame = frame.subsample(factor)
                    screen.configure(image=screen.frame,text='')
                except tk.TclError:
                    status_line.configure(text='Could not display the screenshot.')
                    return
                data = value
                status_line.configure(text=f'{serial}   /   {frame.width()} × {frame.height()}')
                dialog.after(500,lambda: request(serial) if token==version else None)
        dialog.after(60,poll)
    def refresh():
        nonlocal data
        stop()
        data = None
        choices.delete(0,'end')
        screen.configure(image='',text='Preview shows the entire emulator screen.')
        status_line.configure(text='Looking for emulators…')
        request()
    def start():
        nonlocal data
        if choices.curselection():
            stop()
            data = None
            screen.configure(image='',text='Connecting…')
            request(choices.get(choices.curselection()[0]))
    def save_png():
        if data:
            image = data
            name = filedialog.asksaveasfilename(parent=dialog,defaultextension='.png',initialfile='screen.png')
            if name:
                try:
                    Path(name).write_bytes(image)
                except OSError as error:
                    messagebox.showerror('Save failed',str(error),parent=dialog)
    for title,callback in [('Refresh',refresh),('Preview',start),('Pause',stop),('Save PNG',save_png)]:
        button(bar,title,callback,title=='Preview').pack(side='left')
    dialog.bind('<Escape>',lambda _: dialog.destroy())
    refresh()


def prompt():
    dialog = tk.Toplevel(root,bg=panel)
    dialog.title('Ask AI')
    label(dialog,'Review before copying. Remove any private information.',fg).pack(padx=16,pady=12)
    content = tk.Text(dialog,bg=bg,fg=fg,insertbackground=fg,width=78,height=22,wrap='word')
    content.pack(fill='both',expand=True,padx=16)
    source = editor.get('sel.first','sel.last') if editor.tag_ranges('sel') else text()
    content.insert('1.0','Help me diagnose this Blood Native app. Suggest a small fix and a regression test.\n\n'
                   +source[:16000]+'\n\nLatest Studio output (may be from an earlier run)\n'+log.get('1.0','end-1c')[:8000])
    def copy():
        root.clipboard_clear()
        root.clipboard_append(content.get('1.0','end-1c'))
        dialog.destroy()
        status.configure(text='Copied for your coding agent. Nothing was sent.')
    button(dialog,'Copy request',copy,True).pack(pady=12)
    dialog.bind('<Escape>',lambda _: dialog.destroy())


def create_project(folder, name):
    if not re.fullmatch('[a-z][a-z0-9]{0,39}',name):
        raise ValueError('Use up to 40 lowercase letters and digits, starting with a letter.')
    destination = folder/name
    destination.mkdir()
    src = destination/'src'
    src.mkdir()
    (destination/'plasma.name').write_bytes((name+'\n').encode())
    (destination/'plasma.json').write_bytes(b'{}\n')
    (src/'package.blood').write_bytes(
        b'Package { name: "app", deps: [Dep { name: "native", source: .Path { path: "../.blood-native/native" } }] }\n')
    file = src/'main.blood'
    file.write_bytes(generate(ui['form']).encode())
    return file


def stage_project(folder, target, runtime):
    if not runtime or not (Path(runtime)/'blood/native/package.blood').is_file():
        raise ValueError('Set BLOOD_NATIVE to your Blood Native checkout to check a Plasma starter.')
    for source, dest in [(folder/'src',target/'src'),(Path(runtime)/'blood/native',target/'.blood-native/native')]:
        if source.is_symlink() or any(p.is_symlink() for p in source.rglob('*')):
            raise ValueError('Use regular source files in Plasma starters.')
        shutil.copytree(source,dest)
    (target/'workspace.blood').write_bytes(
        b'Workspace { members: ["src", ".blood-native/native"], toolchain: "0.0.28" }\n')


def run(event):
    global running
    if running:
        raise ValueError('A task is already running.')
    if not path or text()!=saved or path.read_bytes().decode()!=saved:
        raise ValueError('Save your changes or reopen the file first.')
    if not project:
        raise ValueError('Open a project with src/package.blood.')
    plan = json.loads(core(event, str(project), 'rules' if (project/'verify.json').is_file() else 'none'))
    cmd = [plan['tool'], *plan['args']]
    if plan['tool']=='node':
        runtime = os.getenv('BLOOD_NATIVE')
        if not runtime:
            raise ValueError('Set BLOOD_NATIVE to your Blood Native checkout for Verify.')
        cmd.insert(1, str(Path(runtime).resolve()/'packages/blood-native/bin/blood-native.mjs'))
    if not messagebox.askyesno('Run project code?', str(project)+'\n'+str(cmd)):
        return
    out = tempfile.TemporaryFile()
    temp = None
    cwd = project
    try:
        if plan['tool']=='blood' and not (project/'workspace.blood').exists():
            temp = tempfile.TemporaryDirectory()
            cwd = Path(temp.name)
            stage_project(project,cwd,os.getenv('BLOOD_NATIVE'))
        running = subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                                   stderr=subprocess.STDOUT, creationflags=flags)
    except (OSError,ValueError):
        if temp:
            temp.cleanup()
        out.close()
        raise
    report(event.capitalize()+' running…', ' '.join(cmd))
    def finish():
        global running
        if running.poll() is None:
            root.after(100, finish)
            return
        out.seek(0)
        result = out.read(64000).decode(errors='replace')
        out.close()
        code = running.returncode
        running = None
        if temp:
            temp.cleanup()
        report(event.capitalize()+' exited '+str(code), result, accent if code else ui['palette'][1])
    finish()


navigation = {'files': 'Quick Open', 'search': 'Find in Project', 'symbols': 'Go to Symbol'}


def navigator(mode):
    commands = [row[:2] for row in ui['sidebar'] + ui['actions'] if row[1] != 'commands']
    commands += [(title, key) for key, title in navigation.items()]
    names = [files.get(i).strip() for i in range(len(entries))]
    values = []
    skipped = False
    if mode == 'commands':
        values = [row[0] for row in commands]
    elif mode == 'files':
        values = names
    else:
        budget = 2_000_000
        for file in entries:
            if file == path:
                values.append(text())
                continue
            try:
                if file.stat().st_size > budget or not file.resolve().is_relative_to(project.resolve()):
                    raise ValueError()
                data = file.read_bytes()
                values.append(data.decode())
                budget -= len(data)
            except (OSError, ValueError):
                skipped = True
                values.append('')
    dialog = tk.Toplevel(root, bg=panel)
    dialog.title(navigation.get(mode, 'Commands') + (' (some files skipped)' if skipped else ''))
    dialog.transient(root)
    field = tk.Entry(dialog, bg=bg, fg=fg, insertbackground=fg, width=60)
    field.pack(fill='x', padx=12, pady=12)
    results = tk.Listbox(dialog, bg=bg, fg=fg, selectbackground=focus, selectforeground=accent,
                         exportselection=False, height=14)
    results.pack(fill='both', expand=True, padx=12)
    hint = label(dialog, '')
    hint.pack(pady=8)
    hits = []
    timer = None

    def update():
        nonlocal timer
        timer = None
        results.delete(0, 'end')
        hits.clear()
        try:
            hits.extend(json.loads(core('navigate', mode, field.get(), *values)))
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            hint.configure(text=str(error))
            return
        for hit in hits:
            prefix = f"{names[hit['index']]}:{hit['line']}    " if hit['line'] else ''
            results.insert('end', prefix + hit['title'][:300])
        results.selection_set(0)
        hint.configure(text=('First 200 matches' if len(hits)==200 else f'{len(hits)} matches')
                       + '    ↑ ↓ Select    Enter Open    Esc Close')

    def filter_changed(*_):
        nonlocal timer
        if timer:
            dialog.after_cancel(timer)
        results.delete(0, 'end')
        timer = dialog.after(125, update)

    def move(delta):
        if hits and results.curselection():
            row = max(0, min(len(hits)-1, results.curselection()[0]+delta))
            results.selection_clear(0, 'end')
            results.selection_set(row)
            results.see(row)
        return 'break'

    def accept(_):
        if timer:
            dialog.after_cancel(timer)
            update()
        if not results.curselection():
            return
        hit = hits[results.curselection()[0]]
        dialog.destroy()
        i = hit['index']
        if mode == 'commands':
            return action(commands[i][1])
        target = entries[i]
        if target != path:
            action('open', target)
        if target == path:
            editor.focus_set()
            if hit['line']:
                editor.mark_set('insert', f"{hit['line']}.0")
                editor.see('insert')
                position()

    query = tk.StringVar(dialog)
    field.configure(textvariable=query)
    query.trace_add('write', filter_changed)
    field.query = query
    field.bind('<Down>', lambda _: move(1))
    field.bind('<Up>', lambda _: move(-1))
    dialog.bind('<Return>', accept)
    results.bind('<Double-Button-1>', accept)
    dialog.bind('<Escape>', lambda _: dialog.destroy())
    dialog.wait_visibility()
    dialog.grab_set()
    field.focus_set()
    update()
    return dialog


def action(event, chosen=None):
    try:
        if event == 'commands' or event in navigation:
            navigator(event)
        elif event=='new':
            folder = filedialog.askdirectory(title='Choose a parent folder')
            name = simpledialog.askstring('New Plasma project','Project name') if folder else None
            if name and leave():
                file = create_project(Path(folder),name)
                load(file.read_bytes().decode(),file)
                report('Created '+name,'Choose Design to customize the screen.')
        elif event=='open':
            name = chosen or filedialog.askopenfilename(filetypes=[('Blood','*.blood')])
            if name and leave():
                file = Path(name)
                load(file.read_bytes().decode(), file)
                status.configure(text=str(file), fg=fg)
        elif event in ('save','copy'):
            name = path if event=='save' and path else filedialog.asksaveasfilename(defaultextension='.blood')
            if name:
                save(Path(name))
        elif event=='devices':
            devices()
        elif event=='prompt':
            prompt()
        elif event=='design':
            designer()
        elif event=='find':
            needle = simpledialog.askstring('Find', 'Search this file')
            if needle:
                match = editor.search(needle, 'insert', exact=True)
                if match:
                    editor.tag_remove('sel', '1.0', 'end')
                    editor.tag_add('sel', match, match+f' + {len(needle)} chars')
                    editor.mark_set('insert', 'sel.last')
                    editor.see(match)
                else:
                    status.configure(text='No matches', fg=accent)
        else:
            run(event)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        report('Action failed', str(error), accent)
    return 'break'


def pick(_):
    if files.curselection():
        selected = entries[files.curselection()[0]]
        if selected and selected != path:
            action('open', selected)
            files.selection_clear(0, 'end')
            files.selection_set(entries.index(path))


def close():
    if running:
        status.configure(text='Wait for the running task to finish before closing.', fg=accent)
    elif leave():
        root.destroy()


files.bind('<<ListboxSelect>>', pick)
editor.bind('<<Modified>>', changed)
editor.bind('<KeyRelease>', position)
editor.bind('<ButtonRelease-1>', position)
for key, event in [('n','new'), ('d','devices'), ('k','prompt'), ('Shift-P','commands'), ('p','files'), ('Shift-F','search'), ('Shift-O','symbols'), ('o','open'), ('s','save'), ('Shift-S','copy'), ('f','find')]:
    root.bind('<Control-'+key+'>', lambda _, name=event: action(name))
    editor.bind('<Control-'+key+'>', lambda _, name=event: action(name))
root.protocol('WM_DELETE_WINDOW', close)
load(ui['screen'])
if '--smoke' in sys.argv:
    root.update()
    with tempfile.TemporaryDirectory() as tmp:
        starter = create_project(Path(tmp),'firstapp')
        assert restore(starter.read_text(encoding='utf8'))==ui['form']
        try:
            create_project(Path(tmp),'firstapp')
        except FileExistsError:
            pass
        else:
            raise AssertionError('Duplicate project overwritten')
        src = Path(tmp)/'src'
        src.mkdir()
        (src/'package.blood').write_bytes(b'Package { name: "app" }')
        file = src/'main.blood'
        load(core('design','Merhaba 🩸'))
        save(file)
        assert 'Merhaba' in file.read_text(encoding='utf8')
        assert len(entries)==2
        dialog = navigator('files')
        assert dialog.winfo_children()[1].size() == 2
        dialog.destroy()
        highlight()
        assert editor.tag_ranges('syntax'+str(0xff6481))
        if os.environ.get('STUDIO_CAPTURE'):
            root.update()
            subprocess.run(['import', '-window', str(root.winfo_id()), os.environ['STUDIO_CAPTURE']], check=True)
        assert emulator_ids('List of devices attached\nemulator-5554\tdevice\nusb123 device\nemulator-5556 offline\n')==['emulator-5554']
        dialog=designer()
        dialog.edit_layer('add',0)
        dialog.edit_layer('caption',text='Cabin bag')
        dialog.edit_layer('add',7)
        dialog.edit_layer('caption',text='Before you fly')
        dialog.edit_layer('add',4)
        dialog.edit_layer('caption',text='Boarding pass')
        dialog.edit_layer('duplicate')
        dialog.edit_layer('caption',text='Passport')
        dialog.edit_layer('move',index=2)
        dialog.edit_layer('add',5)
        dialog.edit_layer('caption',text='Packed')
        dialog.edit_layer('add',6)
        dialog.edit_layer('caption',text='Reset list')
        dialog.update_idletasks()
        source = generate(dialog.get_items())
        assert 'Boarding pass' in source and 'done2: bool' in source
        assert restore(source)==dialog.get_items()
        starter.write_bytes(source.encode())
        load(starter.read_bytes().decode(),starter)
        assert restore(text())==dialog.get_items()
        load(file.read_bytes().decode(),file)
        assert restore('// custom edit\n'+source)==[]
        if os.environ.get('STUDIO_CAPTURE'):
            dialog.update()
            subprocess.run(['import','-window',str(dialog.winfo_id()),os.environ['STUDIO_CAPTURE'].replace('.png','-design.png')],check=True)
        dialog.destroy()
        file.write_bytes(b'external edit')
        try:
            save(file)
        except ValueError:
            pass
        else:
            raise AssertionError('conflicting write allowed')
        assert file.read_bytes()==b'external edit'
    root.destroy()
else:
    root.mainloop()
