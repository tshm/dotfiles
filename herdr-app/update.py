import hashlib
import json
import os
from io import BytesIO
from pathlib import Path
from urllib.request import Request, urlopen
from zipfile import ZipFile

from mod_archive import checked_mods, github_root


def update_source(source, text):
    repo = source['repo']
    # The commits list defaults to the repository's default branch (not always main).
    request = Request(f'https://api.github.com/repos/{repo}/commits?per_page=1')
    if token := os.getenv('GH_TOKEN'):
        request.add_unredirected_header('Authorization', f'Bearer {token}')
    with urlopen(request, timeout=30) as response:
        rev = json.load(response)[0]['sha']
    if rev == source['rev']:
        print(f'{repo}: already at {rev[:10]}')
        return text

    with urlopen(f'https://codeload.github.com/{repo}/zip/{rev}', timeout=30) as response:
        data = response.read()
    with ZipFile(BytesIO(data)) as archive:
        checked_mods(archive, source, github_root(repo, rev))

    digest = hashlib.sha256(data).hexdigest()
    # Preserve the compact lists and every other source's formatting.
    updated = text.replace(source['rev'], rev).replace(source['sha256'], digest)
    source.update(rev=rev, sha256=digest)
    return updated


def update():
    path = Path(__file__).with_name('mods.json')
    text = path.read_text()
    sources = json.loads(text)
    updated = text
    for source in sources:
        updated = update_source(source, updated)

    # Don't write partial updates if any upstream check fails.
    if updated == text:
        return
    if json.loads(updated) != sources:
        raise ValueError(f'Could not uniquely update pins in {path}')
    path.write_text(updated)
    print(f'Updated {path.name}')


if __name__ == '__main__':
    update()
