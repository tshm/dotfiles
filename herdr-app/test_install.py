import json
from pathlib import Path
from tempfile import TemporaryDirectory

from install import install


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
        for asset in ('herdr-md/render/render.mjs', 'preview-plus/mermaid.bundle.js',
                      'files-plus/tree.js', 'reviewer/dialog.js'):
            assert (home / 'mods' / asset).read_bytes() == (Path(__file__).parent / 'mods' / asset).read_bytes()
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
    test_install()
    test_default_layout()
