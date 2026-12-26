import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile, mkdtemp

SOURCE = Path(__file__).resolve().parent


def merge_keys(keys):
    bindings = json.loads(keys.read_bytes())
    changed = False
    for section, shortcuts in json.loads((SOURCE / 'keys.json').read_bytes()).items():
        existing = bindings.setdefault(section, {})
        for key, action in shortcuts.items():
            if key not in existing:
                existing[key] = action
                changed = True
            elif existing[key] != action:
                print(f'Herdr: keeping existing {section} {key}')

    if changed:
        return (json.dumps(bindings, ensure_ascii=False, indent=2) + '\n').encode()


def running_layout(home, app, env):
    if not (home / 'herdr-app.sock').is_socket():
        return None
    status = subprocess.run([app, 'status'], env=env, capture_output=True)
    if status.returncode and b'no Herdr window' in status.stderr:
        return None  # Stale socket after an unclean exit.
    status.check_returncode()
    return json.loads(status.stdout)['layout']


def install(home, default_app=None):
    # Let Herdr generate platform-specific shortcuts on first launch.
    keys = home / 'keys.json'
    if not keys.exists() and not default_app:
        print(f'No {keys}. Start Herdr once, then run make again.')
        return

    layout = Path('layouts/main-navigation.json')
    first = not (home / layout).exists()
    files = {}
    for mod in ('tab-history', 'space-switcher', 'subscription-limits',
                'herdr-md', 'preview-plus', 'files-plus', 'reviewer'):
        folder = SOURCE / 'mods' / mod
        # Publish placement before discovery and the entry point after its assets.
        manifest = folder / 'mod.json'
        entry = folder / 'main.js'
        files[manifest.relative_to(SOURCE)] = manifest.read_bytes()
        for asset in folder.rglob('*'):
            if asset not in (manifest, entry) and asset.is_file():
                files[asset.relative_to(SOURCE)] = asset.read_bytes()
        files[entry.relative_to(SOURCE)] = entry.read_bytes()
    files[layout] = (SOURCE / layout).read_bytes()
    if default_app:
        navigation = json.loads(files[layout])
        navigation['font'] = 'Herdr Mono JP'
        files[layout] = (json.dumps(navigation, ensure_ascii=False, indent=2) + '\n').encode()
    if keys.exists() and (merged := merge_keys(keys)):
        files[Path('keys.json')] = merged

    # A running window owns shared.json. Use its API rather than racing its saves.
    switch = False
    if default_app:
        env = dict(os.environ, HERDR_APP_HOME=str(home))
        active = running_layout(home, default_app, env)
        if active is None:
            shared = home / 'shared.json'
            state = json.loads(shared.read_bytes()) if shared.exists() else {}
            if state.get('layout') != layout.stem:
                state['layout'] = layout.stem
                files[Path('shared.json')] = (json.dumps(state, ensure_ascii=False, indent=2) + '\n').encode()
        else:
            switch = active != layout.stem

    backup = None
    for path, content in files.items():
        dest = home / path
        if dest.exists():
            if dest.read_bytes() == content:
                continue
            if backup is None:
                backup = Path(mkdtemp(prefix='backup-', dir=home))
                print(f'Herdr backup: {backup}')
            (backup / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(dest, backup / path)
        dest.parent.mkdir(parents=True, exist_ok=True)
        with NamedTemporaryFile(dir=dest.parent, delete=False) as tmp:
            tmp.write(content)
        Path(tmp.name).replace(dest)
    if switch:
        subprocess.run([default_app, 'do', 'layout.switch', '--name', layout.stem], env=env, check=True)
    return first


if __name__ == '__main__':
    if sys.argv[1] == '--wsl':
        profile = subprocess.check_output(['powershell.exe', '-NoProfile', '-Command',
            '[Console]::OutputEncoding = [Text.Encoding]::UTF8; $env:USERPROFILE']).decode('utf-8-sig').strip()
        home = Path(subprocess.check_output(['wslpath', '-u', profile], text=True).strip()) / '.config/herdr-app'
        app = 'herdr-app.exe'
    else:
        home = Path(sys.argv[1])
        app = 'herdr-app'
    default_app = sys.argv[3] if sys.argv[2:3] == ['--default-layout'] else None
    if install(home, default_app) and not default_app:
        if not shutil.which(app) or subprocess.run([app, 'do', 'layout.switch', '--name', 'main-navigation']).returncode:
            print('Herdr: select main-navigation with Ctrl+Shift+L on first launch.')
