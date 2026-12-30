import hashlib
import json
import os
import shutil
import subprocess
import sys
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile, mkdtemp
from urllib.request import urlopen
from zipfile import ZipFile

SOURCE = Path(__file__).resolve().parent


def github_archive(source):
    cache = Path(os.environ.get('XDG_CACHE_HOME') or Path.home() / '.cache') / 'herdr-app/mods'
    path = cache / (source['sha256'] + '.zip')
    if path.is_file():
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() == source['sha256']:
            return data

    url = f"https://codeload.github.com/{source['repo']}/zip/{source['rev']}"
    with urlopen(url, timeout=30) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != source['sha256']:
        raise ValueError(f'Herdr: SHA-256 mismatch for {url}')
    cache.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=cache, delete=False) as tmp:
        tmp.write(data)
    Path(tmp.name).replace(path)
    return data


def mod_archive(source):
    if 'checkout' in source:
        checkout = SOURCE.parent.parent / source['checkout']
        if (checkout / '.git').exists() and subprocess.run([
            'git', '-C', checkout, 'rev-parse', '--verify', '--quiet', source['rev'] + '^{commit}',
        ], stdout=subprocess.DEVNULL).returncode == 0:
            data = subprocess.check_output([
                'git', '-C', checkout, 'archive', '--format=zip', '--prefix=mods/',
                source['rev'], '--', *source['mods'],
            ])
            return data, 'mods/'

    root = source['repo'].split('/')[-1] + '-' + source['rev'] + '/'
    return github_archive(source), root


def mod_files():
    files = {}
    for source in json.loads((SOURCE / 'mods.json').read_bytes()):
        data, root = mod_archive(source)
        with ZipFile(BytesIO(data)) as archive:
            for folder in source['mods']:
                dest = Path('mods') / Path(folder).name
                prefix = root + folder + '/'
                # Publish placement before discovery and the entry point after its assets.
                def entry(name):
                    override = SOURCE / 'overrides' / dest.name / name
                    return override.read_bytes() if override.is_file() else archive.read(prefix + name)

                files[dest / 'mod.json'] = entry('mod.json')
                for item in archive.infolist():
                    if item.is_dir() or not item.filename.startswith(prefix):
                        continue
                    asset = Path(item.filename.removeprefix(prefix))
                    if asset.is_absolute() or '..' in asset.parts:
                        raise ValueError(f'Herdr: invalid archive path: {item.filename}')
                    if asset in (Path('main.js'), Path('mod.json')):
                        continue
                    content = archive.read(item)
                    if asset.suffix == '.json' and not content.endswith(b'\n'):
                        content += b'\n'
                    files[dest / asset] = content
                for notice in source.get('notices', []):
                    files[dest / notice] = archive.read(root + notice)
                files[dest / 'main.js'] = entry('main.js')
    return files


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
    files = mod_files()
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
