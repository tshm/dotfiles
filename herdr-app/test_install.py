import json
import subprocess
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch
from zipfile import ZipFile

import update
from install import SOURCE, github_archive, install, mod_archive


def test_archive_checks():
    def zipped(root, entries):
        data = BytesIO()
        with ZipFile(data, 'w') as archive:
            for name, content in entries.items():
                archive.writestr(root + name, content)
        return data.getvalue()

    with TemporaryDirectory() as folder:
        tmp = Path(folder)
        pins = tmp / 'mods.json'
        sources = [
            dict(repo='a/first', rev='old-first', sha256='hash-first', mods=['ok']),
            dict(repo='b/last', rev='old-last', sha256='hash-last',
                 mods=['space-switcher', 'files-plus'], notices=['LICENSE']),
        ]
        original = json.dumps(sources)
        pins.write_text(original)
        valid = {'space-switcher/mod.json': '{}', 'space-switcher/main.js': 'run()',
                 'files-plus/mod.json': '{}', 'files-plus/main.js': 'run()', 'LICENSE': 'terms'}
        first = zipped('first-new/', {'ok/mod.json': '{}', 'ok/main.js': 'ok()'})
        for mod, filename in [('space-switcher', 'main.js'), ('files-plus', 'mod.json')]:
            override = tmp / 'overrides' / mod / filename
            override.parent.mkdir(parents=True)
            override.write_text('{}')

        def refresh(last):
            responses = [BytesIO(b'[{"sha":"new"}]'), BytesIO(first),
                         BytesIO(b'[{"sha":"new"}]'), BytesIO(last)]
            with patch.object(update, '__file__', str(tmp / 'update.py')), \
                    patch.object(update, 'urlopen', side_effect=responses):
                update.update()

        home = tmp / 'home'
        check = TestCase()
        for name, value, error in [
            ('space-switcher/../bad', 'bad', ValueError),
            ('space-switcher//absolute', 'bad', ValueError),
            ('files-plus/mod.json', '{', json.JSONDecodeError),
            ('space-switcher/main.js', None, KeyError),
            ('LICENSE', None, KeyError),
        ]:
            entries = valid.copy()
            if value is None:
                del entries[name]
            else:
                entries[name] = value
            last = zipped('last-new/', entries)
            with check.assertRaises(error):
                refresh(last)
            assert pins.read_text() == original

            with patch('install.mod_archive', side_effect=[(first, 'first-new/'), (last, 'last-new/')]), \
                    patch('install.SOURCE', tmp), check.assertRaises(error):
                install(home, 'herdr-app')
            assert not home.exists()

        refresh(zipped('last-new/', valid))
        assert [s['rev'] for s in json.loads(pins.read_text())] == ['new', 'new']
        with patch.object(update, 'urlopen', side_effect=[BytesIO(b'[{"sha":"old-first"}]')]):
            assert update.update_source(sources[0], original) == original


def test_checkout_missing_revision():
    sources = json.loads((SOURCE / 'mods.json').read_bytes())
    source = next(s for s in sources if 'checkout' in s)
    with TemporaryDirectory() as folder:
        subprocess.run(['git', 'init', '--quiet', folder], check=True)
        data, root = mod_archive({**source, 'checkout': folder})
        with ZipFile(BytesIO(data)) as archive:
            for mod in source['mods']:
                assert archive.read(root + mod + '/main.js')


def test_install():
    with TemporaryDirectory() as folder:
        home = Path(folder)
        keys = home / 'keys.json'
        install(home)
        assert not keys.exists()
        original = '{"global":{"ctrl-tab":"tab.next"},"layout:main-navigation":{"ctrl-tab":"custom"}}'
        keys.write_text(original)
        assert install(home)
        merged = json.loads(keys.read_text())
        assert merged['global']['ctrl-tab'] == 'tab.next'
        assert merged['layout:main-navigation']['ctrl-tab'] == 'custom'
        assert merged['layout:main-navigation']['ctrl-shift-tab'] == 'tab-history.prev'
        assert merged['mod:space-switcher']['ctrl-tab'] == 'space-switcher.next'
        assert next(home.glob('backup-*/keys.json')).read_text() == original
        assets = {
            'tab-history': 'main.js',
            'space-switcher': 'main.js',
            'subscription-limits': 'codex.svg',
            'herdr-md': 'render/render.mjs',
            'preview-plus': 'mermaid.bundle.js',
            'files-plus': 'tree.js',
            'reviewer': 'dialog.js',
        }
        for source in json.loads((SOURCE / 'mods.json').read_bytes()):
            with ZipFile(BytesIO(github_archive(source))) as archive:
                root = archive.namelist()[0]
                for directory in source['mods']:
                    name = Path(directory).name
                    asset = assets.pop(name)
                    if name == 'space-switcher':
                        expected = (SOURCE / 'overrides/space-switcher/main.js').read_bytes()
                    else:
                        expected = archive.read(f'{root}{directory}/{asset}')
                    assert (home / 'mods' / name / asset).read_bytes() == expected
        assert not assets
        selection = Path('space-switcher/selection.js')
        assert (home / 'mods' / selection).read_bytes() == (SOURCE / 'overrides' / selection).read_bytes()
        assert json.loads((home / 'mods/files-plus/mod.json').read_bytes())['place'] == 'none'
        assert (home / 'mods/reviewer/THIRD-PARTY-NOTICES').is_file()
        assert (home / 'mods/herdr-md/LICENSE').is_file()
        mod = home / 'mods/space-switcher/main.js'
        expected = mod.read_bytes()
        mod.write_text('local edit')
        assert not install(home)
        assert mod.read_bytes() == expected
        assert next(home.glob('backup-*/mods/space-switcher/main.js')).read_text() == 'local edit'
        install(home)
        assert len(list(home.glob('backup-*'))) == 2


def test_default_layout():
    with TemporaryDirectory() as folder:
        home = Path(folder) / 'herdr-app'
        shared = home / 'shared.json'
        install(home, 'herdr-app')
        assert (home / 'layouts/main-navigation.json').exists()
        assert json.loads(shared.read_text())['layout'] == 'main-navigation'
        assert not (home / 'keys.json').exists()

        original = '{"layout":"main","space.colors":{"work":"blue"}}'
        shared.write_text(original)
        install(home, 'herdr-app')
        assert json.loads(shared.read_text()) == {'layout': 'main-navigation', 'space.colors': {'work': 'blue'}}
        assert next(home.glob('backup-*/shared.json')).read_text() == original
        install(home, 'herdr-app')
        assert len(list(home.glob('backup-*'))) == 1


if __name__ == '__main__':
    test_archive_checks()
    test_checkout_missing_revision()
    test_install()
    test_default_layout()
