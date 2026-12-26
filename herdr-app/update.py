import hashlib
import json
from io import BytesIO
from pathlib import Path
from urllib.request import urlopen
from zipfile import ZipFile


def update():
    path = Path(__file__).with_name('mods.json')
    text = path.read_text()
    sources = json.loads(text)
    repo = 'tshm/herdr-mods'
    source = next(s for s in sources if s['repo'] == repo)
    with urlopen(f'https://api.github.com/repos/{repo}/commits/main', timeout=30) as response:
        rev = json.load(response)['sha']
    if rev == source['rev']:
        print(f'{repo}: already at {rev[:10]}')
        return

    with urlopen(f'https://codeload.github.com/{repo}/zip/{rev}', timeout=30) as response:
        data = response.read()
    with ZipFile(BytesIO(data)) as archive:
        for mod in source['mods']:
            root = f'herdr-mods-{rev}/{mod}/'
            json.loads(archive.read(root + 'mod.json'))
            archive.getinfo(root + 'main.js')

    digest = hashlib.sha256(data).hexdigest()
    # Preserve the compact lists and every other source's formatting.
    updated = text.replace(source['rev'], rev).replace(source['sha256'], digest)
    source.update(rev=rev, sha256=digest)
    if json.loads(updated) != sources:
        raise ValueError(f'Could not uniquely update {repo} in {path}')
    path.write_text(updated)
    print(f'{repo}: updated to {rev[:10]}')


if __name__ == '__main__':
    update()
