import json
from pathlib import Path


def github_root(repo, rev):
    return f"{repo.rsplit('/', 1)[-1]}-{rev}/"


def checked_mods(archive, source, root):
    """Validate upstream files before overrides; keep main.js last for discovery."""
    mods = {}
    for folder in source['mods']:
        prefix = root + folder + '/'
        manifest = archive.read(prefix + 'mod.json')
        json.loads(manifest)
        main = archive.getinfo(prefix + 'main.js')
        assets = {}
        for item in archive.infolist():
            if item.is_dir() or not item.filename.startswith(prefix):
                continue
            name = item.filename[len(prefix):]
            if name in ('mod.json', 'main.js'):
                continue
            path = Path(name)
            if not path.parts or path.is_absolute() or '..' in path.parts or '\\' in name or str(path) != name:
                raise ValueError(f'Herdr: invalid archive path: {item.filename}')
            assets[path] = item
        for notice in source.get('notices', []):
            assets[Path(notice)] = archive.getinfo(root + notice)
        mods[Path(folder).name] = manifest, assets, main
    return mods
