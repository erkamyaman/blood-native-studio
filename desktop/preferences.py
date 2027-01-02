"""Local workbench preferences. Never read configuration from the project."""
import json
import os
from pathlib import Path
import tempfile

DEFAULT = dict(theme='Graphite', size=14, sidebar='Left', width=236, output=4,
               last_side='Left', tab_size=4, numbers=True, wrap=False, folded=False)
THEMES = {
    'Graphite': ('#101115', '#eeeeF4', '#393149', '#8990a3', '#ff5369'),
    'Midnight': ('#0b182b', '#e4efff', '#264a71', '#8aa5c7', '#75c7ff'),
    'Ink': ('#000000', '#ffffff', '#594500', '#cccccc', '#ffdd62'),
}
OPTIONS = dict(theme=tuple(THEMES), size=range(11,25), sidebar=('Left','Right','Hidden'),
               last_side=('Left','Right'), tab_size=(2,4,8), width=range(220,401), output=range(2,13), numbers=(False,True),
               wrap=(False,True), folded=(False,True))


def read(path):
    try:
        data = json.loads(path.read_text(encoding='utf8'))
    except (OSError, ValueError, RecursionError):
        return DEFAULT.copy()
    result = DEFAULT.copy()
    if isinstance(data,dict):
        for key, choices in OPTIONS.items():
            value = data.get(key)
            if type(value) is type(DEFAULT[key]) and value in choices:
                result[key] = value
    return result


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', dir=path.parent, delete=False) as out:
        temp = Path(out.name)
        try:
            json.dump(data,out,indent=2)
            out.close()
            os.replace(temp,path)
        finally:
            out.close()
            temp.unlink(missing_ok=True)


def location():
    folder = 'APPDATA' if os.name == 'nt' else 'XDG_CONFIG_HOME'
    base = Path(os.environ.get(folder) or Path.home()/'.config')
    if not base.is_absolute():
        base = Path.home()/'.config'
    return base/'Blood Native Studio'/'workbench.json'
