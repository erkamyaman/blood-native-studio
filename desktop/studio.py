import preferences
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
sans = 'Segoe UI' if os.name=='nt' else 'DejaVu Sans'
mono = font.nametofont('TkFixedFont').actual('family')
root.option_add('*Font', (sans, 10))


def label(parent, title, color=muted, size=10, bold=False):
    return tk.Label(parent, text=title, bg=parent['bg'], fg=color, anchor='w',
                    font=(sans, size, 'bold' if bold else 'normal'))


def button(parent, title, callback, primary=False):
    widget = tk.Button(parent, text=title, command=callback, cursor='hand2', relief='flat',
                       font=(sans, -13, 'bold' if primary else 'normal'), bg=accent if primary else parent['bg'],
                       fg=bg if primary else fg, activebackground=focus, activeforeground=accent,
                       highlightthickness=0, bd=0, padx=12, pady=7)
    widget.bind('<Enter>', lambda _: widget.configure(bg=fg if primary else border))
    widget.bind('<Leave>', lambda _: widget.configure(bg=accent if primary else parent['bg']))
    return widget


from tkinter import ttk

theme = ttk.Style()
theme.theme_use('clam')
theme.configure('TScrollbar', background='#42434e', troughcolor=bg, bordercolor=bg,
                arrowcolor=muted, lightcolor=bg, darkcolor=bg, arrowsize=10, gripcount=0)
theme.map('TScrollbar',background=[('active','#68697b'),('pressed','#88899b')])
bar = tk.Frame(root, bg=panel)
bar.pack(fill='x', pady=(0, 1))
mark = tk.Canvas(bar, width=24, height=32, bg=panel, highlightthickness=0)
mark.pack(side='left', padx=(16, 5))
mark.create_polygon(12, 3, 22, 19, 2, 19, fill=accent)
mark.create_oval(2, 9, 22, 29, fill=accent, outline='')
label(bar, ui['title'], fg, -15, True).pack(side='left')
for name, event in reversed(ui['actions']):
    prefix={'design':'▦   ','check':'✓   ','test':'▷   ','verify':'▶   '}
    action_button=button(bar,prefix.get(event,'')+name,lambda key=event:action(key),event=='verify')
    if event=='design':
        action_button.configure(fg='#c7baff')
    action_button.pack(side='right',padx=(1,14 if event=='verify' else 1),pady=11)

foot = tk.Frame(root, bg=panel)
foot.pack(side='bottom', fill='x', pady=(1, 0))
label(foot, '●   Plasma', '#73d9b7', -12, True).pack(side='left', padx=16, pady=6)
cursor = label(foot, '', muted, -12)
cursor.pack(side='right', padx=16)
status = label(foot, 'Starter screen', fg, -12)
status.pack(fill='x')
side = tk.Frame(root, bg=panel, width=236)
side.pack(side='left', fill='y', padx=(0, 1))
side.pack_propagate(False)
label(side, 'Workspace', fg, -14, True).pack(fill='x', padx=16, pady=(18, 9))
symbols={'new':'+','commands':'›_','open':'↗','copy':'▣','find':'⌕','devices':'▯','prompt':'✧'}
for name, event, key in ui['sidebar']:
    row = tk.Frame(side, bg=panel,height=34,cursor='hand2',takefocus=1)
    row.pack(fill='x',padx=10)
    row.pack_propagate(False)
    label(row,symbols.get(event,'•'),'#b6a6ff',-15,True).pack(side='left',padx=(6,0))
    label(row,name,fg,-13).place(x=32,rely=.5,anchor='w')
    label(row,key,muted,-11).pack(side='right',padx=7)
    def shade(r,color):
        for widget in [r,*r.winfo_children()]:
            widget.configure(bg=color)
    for piece in [row,*row.winfo_children()]:
        piece.bind('<Button-1>',lambda e,a=event:action(a))
        piece.bind('<Enter>',lambda e,r=row:shade(r,border))
        piece.bind('<Leave>',lambda e,r=row:shade(r,panel))
    row.bind('<Return>',lambda e,a=event:action(a))
    row.bind('<FocusIn>',lambda e,r=row:shade(r,border))
    row.bind('<FocusOut>',lambda e,r=row:shade(r,panel))
tk.Frame(side, bg=border, height=1).pack(fill='x',pady=14)
project_name = label(side,'Files',fg,-13,True)
project_name.pack(fill='x', padx=16, pady=(2,10))
files=tk.Listbox(side,bd=0,bg=panel,fg='#d2d2dd',highlightthickness=0,activestyle='none',
                 font=(sans,-13),selectbackground='#393149',selectforeground='#e5ddff',
                 exportselection=False,selectborderwidth=0,cursor='hand2')
files.pack(fill='both',expand=True,padx=10)
tab=tk.Frame(root,bg=panel)
tab.pack(fill='x',pady=(0,1))
active=tk.Frame(tab,bg=bg)
active.pack(side='left')
tk.Frame(active,bg=accent,height=2).pack(fill='x')
label(active,'◆',accent,-11).pack(side='left',padx=(16,6))
crumb=label(active,'',fg,-13)
crumb.pack(side='left',padx=(0,18),pady=10)
def fold():
    adjust('folded',not prefs['folded'])


def wrap_lines():
    adjust('wrap',not prefs['wrap'])


wrap_button=button(tab,'Wrap lines',wrap_lines)
wrap_button.configure(fg=muted,font=(sans,-12))
wrap_button.pack(side='right',padx=5)
output=tk.Frame(root,bg=panel)
output.pack(side='bottom',fill='x')
outputbar=tk.Frame(output,bg=panel)
outputbar.pack(fill='x')
label(outputbar,'Output',fg,-13,True).pack(side='left',padx=16)
collapse=button(outputbar,'Hide output',fold)
collapse.configure(fg=muted,font=(sans,-12))
collapse.pack(side='right',padx=6)
log=tk.Text(output,font=(mono,-13),height=4,bg=panel,fg='#c4c6d1',bd=0,
            highlightthickness=0,padx=18,pady=6,wrap='word')


last_result = None
revision = 0


def report(title, content, color=fg):
    global last_result
    last_result = None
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
                 font=(mono, -14), padx=9, pady=10, bd=0, highlightthickness=0,
                 selectbackground=focus, selectforeground=fg, spacing3=3)
gutter = tk.Canvas(area, width=48, bg=bg, highlightthickness=0)
gutter.pack(side='left', fill='y')
scroll = ttk.Scrollbar(area, command=editor.yview)
scroll.pack(side='right', fill='y')
horizontal = ttk.Scrollbar(area, command=editor.xview, orient='horizontal')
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
        gutter.create_text(int(gutter['width'])-7, info[1], text=index.split('.')[0],
                           fill=preferences.THEMES[prefs['theme']][3], anchor='ne',font=(mono,-prefs['size']))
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


def invalidate_result():
    global revision
    revision += 1
    if last_result is not None:
        title, output = last_result
        report('Outdated result', title+' (earlier revision)\n'+output, '#ffbc71')


def report_result(snapshot, action, code, output):
    global last_result
    file, basis, source = snapshot
    title = f'{action} · {file.name} · exit {code}'
    try:
        current = (file == path and revision == basis and text() == source
                   and file.read_bytes() == source.encode())
    except OSError:
        current = False
    if not current:
        report('Outdated result', title+' (file changed or switched)\n'+output, '#ffbc71')
        return
    report(title, output, accent if code else ui['palette'][1])
    last_result = (title, output)


def changed(_=None):
    global pending
    if not editor.edit_modified():
        return
    editor.edit_modified(False)
    invalidate_result()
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
    project_name.configure(text='▾   '+(project.name if project else 'Files'))
    files.delete(0, 'end')
    for file in entries:
        title = file.relative_to(project).as_posix() if project else file.name if file else 'Untitled.blood'
        files.insert('end', '  '+title)
    files.selection_set(entries.index(path))
    root.title(ui['title']+'   /   '+(str(path) if path else 'Untitled'))
    crumb.configure(text=path.name if path else 'Untitled.blood')


def load(value, file=None):
    global path, saved
    invalidate_result()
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
    if path != file:
        invalidate_result()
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
    dialog.geometry(f'{min(1230,root.winfo_screenwidth()-36)}x{min(816,root.winfo_screenheight()-80)}')
    dialog.minsize(820,550)
    dialog.transient(root)
    dialog.configure(bg=border)
    violet = '#b6a6ff'
    line = '#363741'
    surface = '#24252e'
    paper = '#111217'
    def box(c,x,y,w,h,r,color,stroke='',tag=()):
        r = min(r,w/2,h/2)
        return c.create_polygon(x+r,y,x+w-r,y,x+w,y,x+w,y+r,x+w,y+h-r,x+w,y+h,
            x+w-r,y+h,x+r,y+h,x,y+h,x,y+h-r,x,y+r,x,y,smooth=True,splinesteps=16,
            fill=color,outline=stroke,tags=tag)
    def title(parent,value,px=13,bold=False,color=fg):
        return tk.Label(parent,text=value,bg=parent['bg'],fg=color,anchor='w',bd=0,
                        font=(sans,-px,'bold' if bold else 'normal'))
    def rule(parent):
        tk.Frame(parent,bg=border,height=1).pack(fill='x',pady=14)
    def chip(parent,text,fn,width,primary=False,ink=fg,fill=surface):
        c = tk.Canvas(parent,width=width,height=32,highlightthickness=0,bg=parent['bg'],
                      cursor='hand2',takefocus=1)
        shape = box(c,1,1,width-2,30,7,accent if primary else fill)
        message = c.create_text(width/2,16,text=text,font=(sans,-12,'bold' if primary else 'normal'),
                                fill=bg if primary else ink)
        def activate(e):
            command(fn)
            return 'break'
        for ev in ('<ButtonRelease-1>','<Return>','<space>'):
            c.bind(ev,activate)
        c.bind('<FocusIn>',lambda _: c.itemconfigure(shape,outline=violet))
        c.bind('<FocusOut>',lambda _: c.itemconfigure(shape,outline=''))
        c.bind('<Enter>',lambda _:c.itemconfigure(shape,fill='#ff8295' if primary else '#383944'))
        c.bind('<Leave>',lambda _:c.itemconfigure(shape,fill=accent if primary else fill))
        c.set_text=lambda value:c.itemconfigure(message,text=value)
        return c
    top = tk.Frame(dialog,bg=panel,height=56)
    top.pack(fill='x',pady=(0,1))
    top.pack_propagate(False)
    logo=tk.Canvas(top,width=24,height=32,bg=panel,highlightthickness=0)
    logo.pack(side='left',padx=(16,6))
    logo.create_polygon(12,3,22,19,2,19,fill=accent)
    logo.create_oval(2,9,22,29,fill=accent,outline='')
    title(top,'Studio',16,True).pack(side='left')
    title(top,'  /  Screen designer',13,False,muted).pack(side='left')
    chip(top,'Use screen  →',lambda:apply(),118,True).pack(side='right',padx=(4,14))
    code_btn = chip(top,'‹ ›   Blood code',lambda:toggle(),112)
    code_btn.pack(side='right',padx=4)
    play_btn = chip(top,'▶   Try screen',lambda:play(),110,ink=violet)
    play_btn.pack(side='right',padx=4)
    chip(top,'↷  Redo',lambda:history(redo,undo),70,fill=panel).pack(side='right',padx=(0,12))
    chip(top,'↶  Undo',lambda:history(undo,redo),70,fill=panel).pack(side='right')
    left = tk.Frame(dialog,bg=panel,width=238)
    left.pack(side='left',fill='y',padx=(0,1))
    left.pack_propagate(False)
    right = tk.Frame(dialog,bg=panel,width=232)
    right.pack(side='right',fill='y',padx=(1,0))
    right.pack_propagate(False)
    title(left,'Components',14,True).pack(anchor='w',padx=16,pady=(19,13))
    grid = tk.Frame(left,bg=panel)
    grid.pack(anchor='w',padx=12)
    icons = ['T','≡','◉','▭','☑','◔','↺','▤']
    for i,name in enumerate(ui['controls']):
        c=chip(grid,'',lambda j=i:edit('add',j),103,fill='#21222b')
        c.create_text(17,16,text=icons[i],font=(sans,-15,'bold'),fill=violet)
        c.create_text(32,16,text=name,anchor='w',font=(sans,-12),fill=fg)
        c.grid(row=i//2,column=i%2,padx=2,pady=2)
    rule(left)
    title(left,'Layers',14,True).pack(anchor='w',padx=16)
    title(left,'Drag to reorder',11,False,muted).pack(anchor='w',padx=16,pady=(4,10))
    templates=tk.Frame(left,bg=panel)
    templates.pack(side='bottom',pady=12)
    chip(templates,'Blank',lambda:change(dict(items=[],selected=0)),93).pack(side='left',padx=3)
    chip(templates,'Sample',lambda:change(dict(items=ui['form'],selected=0)),93).pack(side='left',padx=3)
    theme.configure('Layer.Treeview',background=panel,fieldbackground=panel,foreground='#d2d2dd',
                    font=(sans,-13),rowheight=32,borderwidth=0,relief='flat')
    theme.layout('Layer.Treeview',[('Treeview.treearea',{'sticky':'nswe'})])
    theme.map('Layer.Treeview',background=[('selected','#393149')],foreground=[('selected','#e5ddff')])
    layers=ttk.Treeview(left,columns=('name',),show='',style='Layer.Treeview',selectmode='browse')
    layers.column('name',width=190,anchor='w')
    guide=tk.Frame(layers,bg=violet,height=2)
    layers.pack(fill='both',expand=True,padx=10,pady=(0,12))
    title(right,'Properties',14,True).pack(anchor='w',padx=16,pady=(19,0))
    rule(right)
    kind = title(right,'',15,True,violet)
    kind.pack(anchor='w',padx=16)
    title(right,'Caption',12,False,muted).pack(anchor='w',padx=16,pady=(18,6))
    caption=tk.Entry(right,bg=paper,fg=fg,insertbackground=fg,relief='flat',font=(sans,-13),
                     highlightthickness=1,highlightcolor=violet,highlightbackground=line)
    caption.pack(fill='x',padx=16,ipady=8)
    sizes=tk.Frame(right,bg=panel)
    sizes.pack(fill='x',padx=16,pady=(14,18))
    title(sizes,'Text size',12,False,muted).pack(side='left')
    def resize(delta):
        if state['items']:
            edit('style',size=max(12,min(40,state['items'][state['selected']]['size']+delta)))
    chip(sizes,'+',lambda:resize(1),31).pack(side='right')
    size=title(sizes,'',13,True)
    size.pack(side='right',padx=10)
    chip(sizes,'−',lambda:resize(-1),31).pack(side='right')
    color_label=title(right,'',12,False,muted)
    color_label.pack(anchor='w',padx=16)
    colors=tk.Canvas(right,height=38,width=202,bg=panel,highlightthickness=0,cursor='hand2')
    colors.pack(pady=(5,0))
    for i,color in enumerate(ui['palette']):
        x=20+40*i
        colors.create_oval(x-11,8,x+11,30,fill=color,outline='',tags='tone'+str(i))
        colors.tag_bind('tone'+str(i),'<Button-1>',lambda e,j=i:edit('style',tint=j))
    rule(right)
    title(right,'Layer actions',13,True).pack(anchor='w',padx=16,pady=(0,10))
    actions=tk.Frame(right,bg=panel)
    actions.pack()
    for j,(name,op,i) in enumerate([('↑   Up','arrange',0),('↓   Down','arrange',1),
                                   ('Duplicate','duplicate',0),('Remove','arrange',2)]):
        chip(actions,name,lambda a=op,b=i:edit(a,b),96,ink=accent if j==3 else fg).grid(
            row=j//2,column=j%2,padx=3,pady=3)
    hint=title(right,'',12,False,muted)
    hint.configure(wraplength=190,justify='left')
    hint.pack(anchor='w',padx=16,pady=20)
    stage=tk.Frame(dialog,bg=paper)
    stage.pack(fill='both',expand=True)
    preview_bar=tk.Frame(stage,bg=paper)
    preview_bar.pack(fill='x',pady=(8,0))
    presets=[('Phone',360,720),('Compact',320,568),('Wide',720,360)]
    scales=[100,130,160,200]
    profile=scale=0
    def preview(next_profile,next_scale):
        nonlocal profile,scale
        profile,scale=next_profile,next_scale
        name,pw,ph=presets[profile]
        viewport.set_text(f'{name}   {pw} × {ph}  ▾')
        zoom.set_text(f'Text   {scales[scale]}%  ▾')
        canvas.yview_moveto(0)
        draw()
    def choices(anchor,labels,select):
        menu=tk.Menu(anchor,tearoff=False,bg=surface,fg=fg,activebackground=violet,activeforeground=paper)
        for j,value in enumerate(labels):
            menu.add_command(label=value,command=lambda i=j:select(i))
        def dismiss(_):
            menu.after_idle(menu.destroy)
            dialog.after_idle(dialog.grab_set)
        menu.bind('<Unmap>',dismiss)
        menu.tk_popup(anchor.winfo_rootx(),anchor.winfo_rooty()+anchor.winfo_height())
    toolbar=tk.Frame(preview_bar,bg=paper)
    toolbar.pack()
    viewport=chip(toolbar,'Phone   360 × 720  ▾',lambda:choices(viewport,
        [f'{name}   {pw} × {ph}' for name,pw,ph in presets],lambda j:preview(j,scale)),162)
    viewport.pack(side='left',padx=3)
    zoom=chip(toolbar,'Text   100%  ▾',lambda:choices(zoom,
        [f'Text   {n}%' for n in scales],lambda j:preview(profile,j)),111)
    zoom.pack(side='left',padx=3)
    note=title(stage,'',12,False,muted)
    note.pack(side='bottom',pady=12)
    canvas=tk.Canvas(stage,bg=paper,highlightthickness=0,width=260)
    canvas.pack(fill='both',expand=True)
    code=tk.Text(stage,bg=bg,fg=fg,font=(mono,-13),width=30,wrap='word',padx=16,pady=14,
                 highlightthickness=0,bd=0)
    testing=False
    checked=set()
    taps=0
    def play():
        nonlocal testing,taps
        if not testing:
            rename()
        if code.winfo_manager():
            toggle()
        testing=not testing
        checked.clear()
        taps=0
        play_btn.set_text('■   Edit screen' if testing else '▶   Try screen')
        draw()
    def touch(i):
        nonlocal taps
        if not testing:
            edit('select',i)
            return
        k=state['items'][i]['kind']
        if k in ('Task','Switch'):
            checked.symmetric_difference_update([i])
        elif k=='Reset':
            checked.difference_update([j for j in checked if state['items'][j]['kind']=='Task'])
        elif k=='Button':
            taps+=1
        draw()
    def draw():
        layers.delete(*layers.get_children())
        canvas.delete('all')
        items=state['items']
        idx=state['selected']
        current=items[idx] if items else None
        caption.configure(state='normal')
        caption.delete(0,'end')
        caption.insert(0,current['caption'] if current else '')
        if testing:
            caption.configure(state='readonly',readonlybackground=paper)
        kind.configure(text=(icons[ui['controls'].index(current['kind'])]+'   '+current['kind']) if current else 'Choose a component')
        size.configure(text=str(current['size']) if current else '–')
        colors.delete('ring')
        color_label.configure(text='Color')
        if current:
            x=20+40*current['tint']
            colors.create_oval(x-15,4,x+15,34,outline=fg,width=2,tags='ring')
            color_label.configure(text='Color                '+ui['palette'][current['tint']].upper())
        hint.configure(text={'Task':'Tap in Try screen to check this item off.',
                             'Progress':'Counts completed tasks on this screen.',
                             'Reset':'Clears the checkmarks on every task.',
                             'Section':'Groups the layers below it until the next section.',
                             'Button':'Each tap increments the screen counter.',
                             'Switch':'Starts on. Try screen lets you toggle it.'}.get(kind.cget('text').split('   ')[-1],''))
        w,h=canvas.winfo_width(),canvas.winfo_height()
        if w<100 or h<100:
            return
        for x in range(w//2%20,w,20):
            for y in range(10,h,20):
                canvas.create_line(x,y,x+2,y,fill='#2b2c36')
        _,pw,ph=presets[profile]
        ratio=min(1,(w-44)/pw,max(.75,(h-48)/720))
        width=round(pw*ratio)
        x=(w-width)//2
        start=24
        height=round(ph*ratio)
        end=start+height
        shell=box(canvas,x-7,start-7,width+14,height+14,42,'#292a32','#555662')
        face=box(canvas,x,start,width,height,36,'#08090d','#060608')
        canvas.create_text(x+29,start+22,text='9:41',anchor='w',fill=fg,font=(sans,-11,'bold'))
        canvas.create_oval(w/2-6,start+15,w/2+6,start+27,fill='#191a23',outline='#22232a')
        for j in range(4):
            canvas.create_line(x+width-70+j*4,start+26,x+width-70+j*4,start+23-j*2,width=2,fill=fg)
        box(canvas,x+width-49,start+18,17,8,2,fg)
        y=start+62
        nested=False
        total=sum(it['kind']=='Task' for it in items)
        done=sum(items[j]['kind']=='Task' for j in checked)
        def close_section(y):
            b=box(canvas,x+17,section_top,width-34,y-section_top+5,17,'#1b1c22')
            canvas.tag_raise(b,face)
        for i,it in enumerate(items):
            k=it['kind']
            text=it['caption']
            if k=='Section':
                if nested:
                    close_section(y)
                    y+=19
                nested=True
                section_top=y
                y+=15
            ico=icons[ui['controls'].index(k)]
            layers.insert('','end',iid=str(i),values=(('       ' if nested and k!='Section' else '  ')+ico+'    '+(text[:18] or k),))
            tint=ui['palette'][it['tint']]
            buttonlike=k in ('Button','Reset','Task')
            solid=k in ('Button','Reset') or (k=='Task' and i in checked)
            if k=='Progress':
                text+=f'  {done} / {total}'
            a=x+(32 if nested else 20)
            b=w-a
            tag='item'+str(i)
            pad=13 if buttonlike else 4
            centered=buttonlike and k!='Task'
            content=canvas.create_text(w/2 if centered else a+36 if k=='Task' else a,
                y+pad,anchor='n' if centered else 'nw',
                text=text or ' ',fill=paper if solid else fg if k=='Task' else tint,
                width=max(50,b-a-(52 if k=='Switch' else 44 if k=='Task' else 16)),tags=tag,
                font=(sans,-max(11,round(it['size']*ratio*scales[scale]/100)),'normal' if k=='Text' else 'bold'))
            bottom=canvas.bbox(content)[3]+pad
            rect=box(canvas,a,y,b-a,bottom-y,12,tint if solid else '#242631' if buttonlike else '#1b1c22' if nested else '#08090d',tag=tag)
            canvas.tag_lower(rect,content)
            if k=='Task':
                cy=(y+bottom)/2
                if i in checked:
                    canvas.create_line(a+12,cy,a+17,cy+5,a+25,cy-6,width=2,fill=paper,tags=tag)
                else:
                    canvas.create_oval(a+11,cy-7,a+25,cy+7,outline=fg,tags=tag)
            if k=='Switch':
                cy=(y+bottom)/2
                box(canvas,b-40,cy-11,40,22,11,tint if i not in checked else line,tag=tag)
                cx=b-11 if i not in checked else b-29
                canvas.create_oval(cx-8,cy-8,cx+8,cy+8,fill=fg,outline='',tags=tag)
            if i==idx and not testing:
                canvas.create_rectangle(a-4,y-4,b+4,bottom+4,outline=violet,tags=tag)
                for xx in (a-4,b+4):
                    for yy in (y-4,bottom+4):
                        canvas.create_rectangle(xx-2,yy-2,xx+2,yy+2,fill=paper,outline=violet)
            canvas.tag_bind(tag,'<Button-1>',lambda e,j=i:touch(j))
            y=bottom+15
        if nested:
            close_section(y)
            y+=18
        if any(it['kind']=='Button' for it in items):
            canvas.create_text(x+22,y+8,text=f'Taps  {taps}',anchor='w',fill=fg,font=(sans,-13))
            y+=28
        if not items:
            canvas.create_text(w/2,start+height/2,text='Add your first component',fill=muted,font=(sans,-14))
        dialog.overflow=y+36>end
        if dialog.overflow:
            canvas.create_line(x,end-24,x+width,end-24,fill='#ffbc71',dash=(5,4),width=2)
            end=y+36
            for shape in (shell,face):
                coords=canvas.coords(shape)
                canvas.coords(shape,*[v+(end-start-height) if j%2 and v>start+height/2 else v for j,v in enumerate(coords)])
        box(canvas,w/2-48,end-16,96,4,2,'#dddde3')
        canvas.configure(scrollregion=(0,0,w,max(h,end+22)))
        if items:
            layers.selection_set(str(idx))
            layers.see(str(idx))
        note.configure(text='Interactive mockup    ·    Tap the controls' if testing else f'Design preview    ·    {len(items)} layers')
        if dialog.overflow and not code.winfo_manager():
            note.configure(text='Scroll below the amber line',fg='#ffbc71')
        elif code.winfo_manager():
            note.configure(text='Generated Blood  ·  Preview settings excluded',fg=muted)
        else:
            note.configure(fg=muted)
        if code.winfo_manager():
            code.configure(state='normal')
            code.delete('1.0','end')
            if items:
                code.insert('1.0',generate(items))
            code.configure(state='disabled')
    def change(next_state, record=True):
        nonlocal state,testing,taps
        checked.clear()
        taps=0
        testing=False
        play_btn.set_text('▶   Try screen')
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
        guide.place_forget()
        row = layers.identify_row(event.y)
        if row and 0<=event.x<layers.winfo_width():
            edit('move',int(row))
        return 'break'
    def select(event):
        row = layers.identify_row(event.y)
        if row:
            layers.focus_set()
            edit('select',int(row))
        return 'break'
    def dragging(event):
        row = layers.identify_row(event.y)
        guide.place_forget()
        if event.y < 0 or event.y >= layers.winfo_height():
            layers.yview_scroll(-1 if event.y<0 else 1,'units')
        elif row and int(row)!=state['selected']:
            x,y,width,height=layers.bbox(row)
            guide.place(x=x,y=y+(height-2 if int(row)>state['selected'] else 0),width=width)
        return 'break'
    layers.bind('<Button-1>',select)
    layers.bind('<B1-Motion>',dragging)
    layers.bind('<ButtonRelease-1>',drop)
    def step_layer(delta):
        if state['items']:
            edit('select',max(0,min(len(state['items'])-1,state['selected']+delta)))
        return 'break'
    layers.bind('<Up>',lambda _:step_layer(-1))
    layers.bind('<Down>',lambda _:step_layer(1))
    def history(src,dst):
        if src:
            dst.append(state)
            change(src.pop(),False)
    def toggle():
        if code.winfo_manager():
            code.pack_forget()
            preview_bar.pack(before=note,fill='x',pady=(8,0))
            canvas.pack(fill='both',expand=True)
            code_btn.set_text('‹ ›   Blood code')
        else:
            if testing:
                play()
            canvas.pack_forget()
            preview_bar.pack_forget()
            code.pack(fill='both',expand=True)
            code_btn.set_text('Design')
        draw()
    def scroll_canvas(e):
        canvas.yview_scroll(-1 if e.num==4 or e.delta>0 else 1,'units')
    for event in ('<MouseWheel>','<Button-4>','<Button-5>'):
        canvas.bind(event,scroll_canvas)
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
    dialog.preview = preview
    dialog.caption = caption
    dialog.play = play
    dialog.touch = touch
    dialog.checked = checked
    dialog.toggle_code = toggle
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


def logcat_snapshot(adb, serial):
    if not re.fullmatch(r'emulator-[0-9]+',serial):
        raise ValueError('Choose a running emulator.')
    def run(*args):
        return subprocess.check_output([adb,'-s',serial,*args],timeout=8,creationflags=flags,
                                       stdin=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    if run('shell','getprop','ro.kernel.qemu').strip()!=b'1':
        raise ValueError('Choose a running emulator.')
    # A bounded dump avoids an orphaned streaming adb process when the window closes.
    raw = run('logcat','-t','500','-v','threadtime','*:V')
    return raw.decode('utf-8',errors='replace').replace('\0','�').splitlines()


def logcat_rows(lines, level, query):
    threshold = 'VDIWEF'.index(level)
    needle = query.strip().casefold()
    rows = []
    for line in lines:
        match = re.match(r'^\d\d-\d\d\s+[\d:.]+\s+\d+\s+\d+\s+([VDIWEF])\s',line)
        if match and 'VDIWEF'.index(match[1])>=threshold and needle in line.casefold():
            rows.append((match[1],line))
    return rows


def show_logcat(parent, adb, serial):
    window = tk.Toplevel(parent,bg=bg)
    window.title(f'Logcat   /   {serial}')
    window.geometry('840x480')
    window.minsize(560,300)
    tools = tk.Frame(window,bg=panel)
    tools.pack(fill='x')
    label(tools,'Logcat',fg,-15,True).pack(side='left',padx=12)
    query = tk.StringVar(window)
    level = tk.StringVar(window,'Warn')
    levels = ttk.Combobox(tools,textvariable=level,state='readonly',width=8,
                          values=('Verbose','Debug','Info','Warn','Error','Fatal'))
    levels.pack(side='left',padx=(0,10))
    label(tools,'Filter',muted,-12).pack(side='left')
    field = tk.Entry(tools,textvariable=query,bg=bg,fg=fg,insertbackground=fg,bd=0)
    field.pack(side='left',fill='x',expand=True,padx=8,pady=9,ipady=4)
    footer = label(window,'Connecting…',muted,-12)
    footer.pack(side='bottom',anchor='w',padx=12,pady=6)
    output = tk.Text(window,wrap='char',state='disabled',bg=bg,fg=fg,bd=0,
                     highlightthickness=0,padx=12,pady=8,font=(mono,-12))
    scroll = ttk.Scrollbar(window,command=output.yview)
    scroll.pack(side='right',fill='y')
    output.configure(yscrollcommand=scroll.set)
    output.pack(fill='both',expand=True)
    for key,color in [('W','#ffc266'),('E','#ff7889'),('F','#ff7889'),('D',muted),('V',muted)]:
        output.tag_configure(key,foreground=color)
    lines = []
    paused = False
    disconnected = False
    results = queue.Queue()
    def render(*_):
        rows = logcat_rows(lines,level.get()[0],query.get())
        output.configure(state='normal')
        output.delete('1.0','end')
        for tag,line in rows:
            output.insert('end',line+'\n',tag)
        output.configure(state='disabled')
        output.see('end')
        state = 'Disconnected. Resume to retry' if disconnected else ('Paused' if paused else 'Live')
        footer.configure(text=f'{serial}    /    {state}    /    {len(rows)} matches in last 500 entries    /    All apps')
    def toggle():
        nonlocal paused,disconnected
        paused = not paused
        disconnected = False
        pause.configure(text='Resume' if paused else 'Pause')
        if not paused:
            render()
        else:
            footer.configure(text=f'{serial}    /    Paused    /    All apps')
    pause = button(tools,'Pause',toggle)
    pause.pack(side='right',padx=6)
    def read():
        try:
            results.put(logcat_snapshot(adb,serial))
        except (OSError,ValueError,subprocess.SubprocessError):
            results.put(None)
    def start():
        if paused:
            window.after(200,start)
            return
        threading.Thread(target=read,daemon=True).start()
        window.after(75,poll)
    def poll():
        nonlocal lines,disconnected
        try:
            snapshot = results.get_nowait()
        except queue.Empty:
            window.after(75,poll)
            return
        if not paused:
            if snapshot is None:
                toggle()
                disconnected = True
                lines = []
                render()
            elif snapshot!=lines or footer.cget('text')=='Connecting…':
                lines = snapshot
                render()
        window.after(1000,start)
    query.trace_add('write',render)
    levels.bind('<<ComboboxSelected>>',render)
    window.bind('<Escape>',lambda _: window.destroy())
    field.focus_set()
    start()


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
    dialog.geometry('520x640')
    label(dialog,'Android emulators',fg,14,True).pack(anchor='w',padx=16,pady=12)
    status_line = label(dialog,'Start an emulator and select Preview or Logcat.')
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
                status_line.configure(text='Choose an emulator for Preview or Logcat.' if value else 'No running emulators. Boot one and refresh.')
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
    def logs():
        if choices.curselection():
            show_logcat(dialog,adb,choices.get(choices.curselection()[0]))
        else:
            status_line.configure(text='Select a running emulator first.')
    for title,callback in [('Refresh',refresh),('Preview',start),('Pause',stop),('Save PNG',save_png),('Logcat',logs)]:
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
    snapshot = (path, revision, saved)
    task = 'Structure' if '--structure' in cmd else event.capitalize()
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
    report(task+' running…', ' '.join(cmd))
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
        report_result(snapshot, task, code, result)
    finish()


navigation = {'files': 'Quick Open', 'search': 'Find in Project', 'symbols': 'Go to Symbol'}


def navigator(mode):
    commands = [row[:2] for row in ui['sidebar'] + ui['actions'] if row[1] != 'commands']
    commands += [(title, key) for key, title in navigation.items()]
    commands += [('Customize workspace','customize'),('Toggle workspace panel','toggle-side'),
                 ('Toggle line wrapping','toggle-wrap'),('Toggle output','toggle-output'),
                 ('Find and replace','replace')]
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


def find_panel(replacing=False):
    dialog=tk.Toplevel(root,bg=panel)
    dialog.title('Find and replace' if replacing else 'Find in file')
    dialog.transient(root)
    def field(name):
        label(dialog,name).pack(anchor='w',padx=12,pady=(8,3))
        entry=tk.Entry(dialog,width=45,bg=bg,fg=fg,insertbackground=fg,bd=0)
        entry.pack(fill='x',padx=12,ipady=5)
        return entry
    query=field('Find')
    if editor.tag_ranges('sel'):
        query.insert(0,editor.get('sel.first','sel.last').split('\n')[0])
    if replacing:
        replacement=field('Replace with')
    exact=tk.BooleanVar(dialog,False)
    tk.Checkbutton(dialog,text='Match case',variable=exact,bg=panel,fg=fg,selectcolor=bg).pack(anchor='w',padx=10)
    message=label(dialog,'Enter to find next, Shift+Enter for previous')
    message.pack(anchor='w',padx=12,pady=6)
    def search(back=False):
        needle=query.get()
        if not needle:
            return
        start='sel.first' if back and editor.tag_ranges('sel') else 'insert'
        # Use the same literal matcher as Replace All. Tk 8.6 can crash on
        # case-insensitive Text.search with non-BMP characters on Linux.
        value=text()
        offset=len(editor.get('1.0',start))
        regex=re.compile(re.escape(needle),0 if exact.get() else re.I)
        if back:
            match=None
            for candidate in regex.finditer(value):
                if candidate.end()<=offset or match is None or match.end()>offset:
                    match=candidate
        else:
            match=regex.search(value,offset) or regex.search(value)
        if not match:
            message.configure(text='No matches')
            return
        def index(pos):
            line=value.count('\n',0,pos)+1
            prefix=value[value.rfind('\n',0,pos)+1:pos]
            column=editor.tk.call('string','length',prefix)
            return f'{line}.{column}'
        i=index(match.start())
        editor.tag_remove('sel','1.0','end')
        editor.tag_add('sel',i,index(match.end()))
        editor.mark_set('insert','sel.last')
        editor.see(i)
        message.configure(text='Line '+i.split('.')[0])
    def replace_all():
        if not query.get():
            return
        regex=re.compile(re.escape(query.get()),0 if exact.get() else re.I)
        result,n=regex.subn(lambda _:replacement.get(),text())
        if n and messagebox.askyesno('Replace all?',f'Replace {n} matches in this file?',parent=dialog):
            editor.edit_separator()
            editor.replace('1.0','end-1c',result)
            editor.edit_separator()
            message.configure(text=f'Replaced {n} matches')
        elif not n:
            message.configure(text='No matches')
    row=tk.Frame(dialog,bg=panel)
    row.pack(pady=10)
    button(row,'Previous',lambda:search(True)).pack(side='left')
    button(row,'Next',search,True).pack(side='left')
    if replacing:
        button(row,'Replace all',replace_all).pack(side='left')
    dialog.bind('<Return>',lambda _:search())
    dialog.bind('<Shift-Return>',lambda _:search(True))
    dialog.bind('<Escape>',lambda _:dialog.destroy())
    query.selection_range(0,'end')
    dialog.wait_visibility()
    dialog.grab_set()
    query.focus_set()
    return dialog


def action(event, chosen=None):
    try:
        if event == 'commands' or event in navigation:
            navigator(event)
        elif event=='customize':
            customize()
        elif event=='toggle-side':
            toggle_side()
        elif event=='toggle-wrap':
            wrap_lines()
        elif event=='toggle-output':
            fold()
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
        elif event in ('find','replace'):
            find_panel(event=='replace')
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


settings_file = None if '--smoke' in sys.argv else preferences.location()
prefs = preferences.read(settings_file) if settings_file else preferences.DEFAULT.copy()


def persist():
    if settings_file:
        try:
            preferences.write(settings_file,prefs)
        except OSError as exc:
            status.configure(text='Could not save settings: '+str(exc),fg=accent)


def apply_layout():
    surface,ink,selection,_,caret=preferences.THEMES[prefs['theme']]
    editor.configure(font=(mono,-prefs['size']),bg=surface,fg=ink,selectbackground=selection,
                     insertbackground=caret,wrap='char' if prefs['wrap'] else 'none')
    space=font.Font(font=editor['font']).measure(' ')
    editor.configure(tabs=(max(1,space)*prefs['tab_size'],))
    area.configure(bg=surface)
    gutter.configure(bg=surface,width=max(48,prefs['size']*4))
    gutter.pack_forget()
    if prefs['numbers']:
        gutter.pack(side='left',fill='y',before=scroll)
    side.pack_forget()
    if prefs['sidebar']!='Hidden':
        prefs['last_side']=prefs['sidebar']
        side.configure(width=min(prefs['width'],max(220,root.winfo_width()-490)) if root.winfo_width()>1 else prefs['width'])
        side.pack(side=prefs['sidebar'].lower(),fill='y',padx=1,before=tab)
    log.configure(height=prefs['output'])
    if prefs['folded']:
        log.pack_forget()
    elif not log.winfo_manager():
        log.pack(fill='x')
    collapse.configure(text='Show output' if prefs['folded'] else 'Hide output')
    wrap_button.configure(text='Unwrap lines' if prefs['wrap'] else 'Wrap lines')
    redraw(*editor.yview())


def adjust(key,value):
    prefs[key]=value
    apply_layout()
    persist()
    return 'break'


def toggle_side():
    return adjust('sidebar',prefs['last_side'] if prefs['sidebar']=='Hidden' else 'Hidden')


def customize(_=None):
    original=prefs.copy()
    window=tk.Toplevel(root,bg=panel)
    window.title('Customize Studio')
    window.transient(root)
    window.resizable(False,False)
    field_bg='#25262f'
    theme.configure('Settings.TCombobox',padding=5,arrowsize=12,arrowcolor=muted,
                    lightcolor=field_bg,darkcolor=field_bg,bordercolor=border)
    theme.map('Settings.TCombobox',fieldbackground=[('readonly',field_bg)],
              background=[('readonly',field_bg)],foreground=[('readonly',fg)],
              selectbackground=[('readonly',field_bg)],selectforeground=[('readonly',fg)],
              bordercolor=[('focus',accent)])
    window.option_add('*TCombobox*Listbox.background',field_bg)
    window.option_add('*TCombobox*Listbox.foreground',fg)
    body=tk.Frame(window,bg=panel,padx=24,pady=20)
    body.pack(fill='both')
    label(body,'Your workspace',fg,-19,True).grid(row=0,column=0,columnspan=2,sticky='w')
    label(body,'Preview changes here. Save to use them across projects.',muted,-12).grid(
        row=1,column=0,columnspan=2,sticky='w',pady=(3,16))
    fields={}
    def preview(*_):
        prefs.update({key:v.get() for key,v in fields.items()})
        apply_layout()
    picker=tk.Frame(body,bg=panel)
    picker.grid(row=2,column=0,columnspan=2,sticky='ew',pady=(0,8))
    fields['theme']=tk.StringVar(window,prefs['theme'])
    cards={}
    def update_cards(*_):
        for name,card in cards.items():
            card.configure(highlightbackground=preferences.THEMES[name][4]
                           if fields['theme'].get()==name else border)
        preview()
    for i,(name,(surface,ink,_,_,caret)) in enumerate(preferences.THEMES.items()):
        card=tk.Canvas(picker,width=128,height=64,bg=surface,highlightthickness=2,
                       highlightcolor=fg,cursor='hand2',takefocus=1)
        card.grid(row=0,column=i,padx=5 if i==1 else 0)
        card.create_text(12,16,anchor='w',text=name,font=(sans,-12,'bold'),fill=ink)
        card.create_text(12,42,anchor='w',text='fn',font=(mono,-13,'bold'),fill=caret)
        card.create_text(35,42,anchor='w',text='draw()',font=(mono,-13),fill=ink)
        for event in ('<Button-1>','<Return>','<space>'):
            card.bind(event,lambda e,n=name:fields['theme'].set(n))
        cards[name]=card
    fields['theme'].trace_add('write',update_cards)
    update_cards()
    for i,(key,name) in enumerate([('size','Font size (px)'),
                                  ('sidebar','Workspace panel'),('width','Panel width (px)'),
                                  ('output','Output rows'),('tab_size','Tab width (spaces)')],3):
        label(body,name,fg,-13).grid(row=i,column=0,sticky='w',pady=7)
        var=(tk.IntVar if isinstance(prefs[key],int) else tk.StringVar)(window,prefs[key])
        fields[key]=var
        control=ttk.Combobox(body,textvariable=var,state='readonly',width=18,style='Settings.TCombobox',font=(sans,-13),
            values=list(preferences.OPTIONS[key]) if key!='width' else sorted(set([220,236,260,280,320,360,400,prefs[key]])))
        control.grid(row=i,column=1,sticky='ew',padx=(20,0))
        var.trace_add('write',preview)
    for i,(key,name) in enumerate([('numbers','Show line numbers'),('wrap','Wrap long lines'),('folded','Collapse output')],8):
        var=tk.BooleanVar(window,prefs[key])
        fields[key]=var
        tk.Checkbutton(body,text=name,variable=var,bg=panel,fg=fg,selectcolor=bg,activebackground=panel,highlightthickness=1,highlightbackground=panel,highlightcolor=accent,
                       activeforeground=fg,font=(sans,-13)).grid(row=i,column=0,columnspan=2,sticky='w',pady=3)
        var.trace_add('write',preview)
    def reset():
        for key,var in fields.items():
            var.set(preferences.DEFAULT[key])
    def close_settings(save=False):
        window.destroy()
        if save:
            persist()
        else:
            prefs.update(original)
            apply_layout()
        editor.focus_set()
    actions=tk.Frame(body,bg=panel)
    actions.grid(row=11,column=0,columnspan=2,sticky='ew',pady=(16,0))
    button(actions,'Reset defaults',reset).pack(side='left')
    button(actions,'Save',lambda:close_settings(True),True).pack(side='right')
    button(actions,'Cancel',close_settings).pack(side='right',padx=6)
    window.protocol('WM_DELETE_WINDOW',close_settings)
    window.bind('<Escape>',lambda _:close_settings())
    window.wait_visibility()
    window.grab_set()
    window.fields=fields
    window.reset=reset
    window.finish=close_settings
    return window


button(tab,'Customize',customize).pack(side='right',padx=4)
apply_layout()
for widget in (root,editor):
    widget.bind('<Control-comma>',lambda _: (customize(),'break')[1])
    widget.bind('<Control-b>',lambda _:toggle_side())
    for key,step in [('equal',1),('plus',1),('minus',-1)]:
        widget.bind('<Control-'+key+'>',lambda _,d=step:adjust('size',max(11,min(24,prefs['size']+d))))


files.bind('<<ListboxSelect>>', pick)
editor.bind('<<Modified>>', changed)
editor.bind('<KeyRelease>', position)
editor.bind('<ButtonRelease-1>', position)
for key, event in [('n','new'), ('d','devices'), ('k','prompt'), ('Shift-P','commands'), ('p','files'), ('Shift-F','search'), ('Shift-O','symbols'), ('o','open'), ('s','save'), ('Shift-S','copy'), ('f','find'), ('h','replace')]:
    root.bind('<Control-'+key+'>', lambda _, name=event: action(name))
    editor.bind('<Control-'+key+'>', lambda _, name=event: action(name))
root.protocol('WM_DELETE_WINDOW', close)
load(ui['screen'])
if '--smoke' in sys.argv:
    if sys.stderr is not None:
        import faulthandler
        faulthandler.enable()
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
        src = Path(tmp)/'counter'/'src'
        src.mkdir(parents=True)
        (src/'package.blood').write_bytes(b'Package { name: "app" }')
        file = src/'main.blood'
        load(core('design','Merhaba 🩸'))
        print('Checking panel_test=find_panel(True)',flush=True)
        panel_test=find_panel(True)
        fields=[widget for widget in panel_test.winfo_children() if isinstance(widget,tk.Entry)]
        fields[0].delete(0,'end')
        fields[0].insert(0,'merhaba')
        fields[1].insert(0,'Hello')
        controls=[b for child in panel_test.winfo_children() for b in child.winfo_children() if isinstance(b,tk.Button)]
        print('Checking controls[1].invoke()',flush=True)
        controls[1].invoke()
        assert editor.get('sel.first','sel.last')=='Merhaba'
        fields[0].delete(0,'end')
        fields[0].insert(0,'🩸')
        controls[0].invoke()
        assert editor.get('sel.first','sel.last')=='🩸'
        fields[0].delete(0,'end')
        fields[0].insert(0,'merhaba')
        ask=messagebox.askyesno
        try:
            messagebox.askyesno=lambda *args,**kwargs:True
            print('Checking controls[2].invoke()',flush=True)
            controls[2].invoke()
            assert 'Hello' in text()
            print('Checking editor.edit_undo()',flush=True)
            editor.edit_undo()
            assert 'Merhaba' in text()
        finally:
            messagebox.askyesno=ask
            panel_test.destroy()
        save(file)
        assert 'Merhaba' in file.read_text(encoding='utf8')
        assert len(entries)==2
        settings_file=Path(tmp)/'workbench.json'
        settings_file.write_text('{"size":false,"sidebar":"Unknown"}')
        assert preferences.read(settings_file)==preferences.DEFAULT
        original=text()
        settings=customize()
        settings.fields['theme'].set('Midnight')
        settings.fields['size'].set(18)
        settings.fields['numbers'].set(False)
        settings.fields['sidebar'].set('Right')
        settings.fields['width'].set(280)
        settings.fields['wrap'].set(True)
        settings.fields['output'].set(6)
        assert not gutter.winfo_manager() and str(side.pack_info()['side'])=='right'
        assert int(log['height'])==6 and prefs['size']==18
        if os.environ.get('STUDIO_CAPTURE'):
            settings.update()
            subprocess.run(['import','-window',str(settings.winfo_id()),os.environ['STUDIO_CAPTURE'].replace('.png','-settings.png')],check=True)
        settings.finish(True)
        assert preferences.read(settings_file)==prefs and text()==original
        toggle_side()
        assert not side.winfo_manager()
        toggle_side()
        assert str(side.pack_info()['side'])=='right'
        settings=customize()
        settings.reset()
        assert prefs==preferences.DEFAULT
        settings.finish(False)
        assert prefs['theme']=='Midnight'
        if os.environ.get('STUDIO_CAPTURE'):
            highlight()
            editor.yview_moveto(0)
            root.update()
            subprocess.run(['import','-window',str(root.winfo_id()),os.environ['STUDIO_CAPTURE'].replace('.png','-midnight.png')],check=True)
        settings=customize()
        settings.reset()
        settings.finish(True)
        assert preferences.read(settings_file)==preferences.DEFAULT and text()==original
        fold()
        assert not log.winfo_manager()
        fold()
        wrap_lines()
        assert editor.cget('wrap')=='char'
        wrap_lines()
        dialog = navigator('files')
        assert dialog.winfo_children()[1].size() == 2
        dialog.destroy()
        highlight()
        assert editor.tag_ranges('syntax'+str(0xff6481))
        if os.environ.get('STUDIO_CAPTURE'):
            root.update()
            subprocess.run(['import', '-window', str(root.winfo_id()), os.environ['STUDIO_CAPTURE']], check=True)
        assert emulator_ids('List of devices attached\nemulator-5554\tdevice\nusb123 device\nemulator-5556 offline\n')==['emulator-5554']
        sample_logs = ['--------- beginning of main', '12-29 00:00:00.000 123 456 D Studio: Boot',
                       '12-29 00:00:00.001 123 456 W Studio: Slow', '12-29 00:00:00.002 123 456 E App: Crash']
        assert logcat_rows(sample_logs,'W','stuDio')==[('W',sample_logs[2])]
        assert logcat_rows(sample_logs,'E','')==[('E',sample_logs[3])]
        assert not logcat_rows(sample_logs,'F','crash')

        print('Checking dialog=designer()',flush=True)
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
        dialog.edit_layer('add',4)
        dialog.edit_layer('caption',text='Headphones')
        dialog.edit_layer('add',4)
        dialog.edit_layer('caption',text='Charger')
        dialog.edit_layer('add',5)
        dialog.edit_layer('caption',text='Packed')
        dialog.edit_layer('add',6)
        dialog.edit_layer('caption',text='Reset list')
        dialog.update()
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
        dialog.caption.delete(0,'end')
        dialog.caption.insert(0,'Reset checklist')
        dialog.play()
        assert dialog.get_items()[-1]['caption']=='Reset checklist'
        assert str(dialog.caption.cget('state'))=='readonly'
        dialog.caption.insert('end',' accidental edit')
        dialog.touch(2)
        assert dialog.caption.get()=='Reset checklist'
        source=generate(dialog.get_items())
        assert dialog.checked=={2}
        if os.environ.get('STUDIO_CAPTURE'):
            dialog.update()
            subprocess.run(['import','-window',str(dialog.winfo_id()),os.environ['STUDIO_CAPTURE'].replace('.png','-try.png')],check=True)
        print('Checking dialog.preview(1,3)',flush=True)
        dialog.preview(1,3)
        assert dialog.overflow and dialog.checked=={2}
        assert generate(dialog.get_items())==source
        if os.environ.get('STUDIO_CAPTURE'):
            dialog.update()
            subprocess.run(['import','-window',str(dialog.winfo_id()),os.environ['STUDIO_CAPTURE'].replace('.png','-compact.png')],check=True)
        dialog.preview(2,0)
        assert dialog.checked=={2}
        dialog.preview(0,0)
        dialog.touch(7)
        assert not dialog.checked
        dialog.play()
        assert str(dialog.caption.cget('state'))=='normal'
        dialog.toggle_code()
        dialog.toggle_code()
        dialog.destroy()
        load(file.read_bytes().decode(),file)
        root.update()
        snapshot=(file,revision,text())
        report_result(snapshot,'Test',0,'ok')
        assert last_result is not None
        load(snapshot[2],starter)
        root.update()
        report_result(snapshot,'Test',0,'wrong document')
        assert last_result is None
        load(snapshot[2],file)
        root.update()
        snapshot=(file,revision,text())
        report_result(snapshot,'Test',0,'ok')
        editor.insert('end','// edit')
        root.update()
        assert last_result is None and status.cget('text')=='Outdated result'
        editor.edit_undo()
        root.update()
        report_result(snapshot,'Test',0,'old run')
        assert last_result is None
        load(file.read_bytes().decode(),file)
        root.update()
        snapshot=(file,revision,text())
        file.write_bytes(b'external edit')
        report_result(snapshot,'Structure',0,'old run')
        assert last_result is None and 'Structure' in log.get('1.0','end')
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
