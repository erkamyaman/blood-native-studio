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


def designer():
    dialog = tk.Toplevel(root, bg=panel)
    dialog.title('Design a starter screen')
    dialog.transient(root)
    dialog.grab_set()
    fields = tk.Frame(dialog, bg=panel)
    fields.pack(side='left', padx=24, pady=22)
    label(fields, 'Screen controls', fg, 15, True).pack(anchor='w', pady=(0, 8))
    sample = tk.Frame(dialog, bg=bg, width=310, height=400)
    sample.pack(side='right', padx=24)
    sample.pack_propagate(False)
    values = []
    for control in ui['form']:
        value = tk.StringVar(value=control['caption'])
        values.append(value)
        label(fields, control['kind'], muted, 9).pack(anchor='w', pady=(6, 2))
        tk.Entry(fields, textvariable=value, bg=bg, fg=fg, insertbackground=accent, width=30,
                 relief='flat').pack(ipady=5)
        preview = label(sample, '', fg, min(control['size'], 22) - 4, control['kind']=='Title')
        preview.configure(textvariable=value)
        if control['kind']=='Button':
            preview.configure(bg=accent, fg=bg, anchor='center', pady=8)
        if control['kind']=='Switch':
            label(sample, '● ON', ui['palette'][1], 9).pack(anchor='e', padx=20, pady=(12,0))
        preview.pack(fill='x', padx=20, pady=(18,0))
    tint = tk.IntVar(value=0)
    colors = tk.Frame(fields, bg=panel)
    colors.pack(fill='x', pady=12)
    for i, color in enumerate(ui['palette']):
        tk.Button(colors, bg=color, width=4, relief='flat',
                  command=lambda k=i: (tint.set(k),preview.configure(bg=ui['palette'][k]))).pack(side='left', padx=4)
    def apply():
        result = core('design', *(v.get() for v in values), str(tint.get()))
        if leave():
            dialog.destroy()
            load(result)
            report('New screen', 'Save this starter as src/main.blood in a Plasma project.')
    button(fields, 'Create new file', apply, True).pack(fill='x')
    dialog.bind('<Escape>', lambda _: dialog.destroy())
    return dialog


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
    try:
        running = subprocess.Popen(cmd, cwd=project, stdin=subprocess.DEVNULL, stdout=out,
                                   stderr=subprocess.STDOUT, creationflags=flags)
    except OSError:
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
for key, event in [('Shift-P','commands'), ('p','files'), ('Shift-F','search'), ('Shift-O','symbols'), ('o','open'), ('s','save'), ('Shift-S','copy'), ('f','find')]:
    root.bind('<Control-'+key+'>', lambda _, name=event: action(name))
root.protocol('WM_DELETE_WINDOW', close)
load(ui['screen'])
if '--smoke' in sys.argv:
    root.update()
    with tempfile.TemporaryDirectory() as tmp:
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
        dialog=designer()
        dialog.update_idletasks()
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
