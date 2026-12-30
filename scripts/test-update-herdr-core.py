import runpy
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch

update = runpy.run_path(str(Path(__file__).with_name('update-app-hash.py')))['update_file']
targets = {'linux-x86_64': {'sha256': 'a' * 64}, 'linux-aarch64': {'sha256': 'b' * 64}}
release = {'version': '1.2.3', 'targets': targets}
with TemporaryDirectory() as tmp, patch.dict(update.__globals__, fetch_json=lambda url: release):
    path = Path(tmp) / 'herdr-core.nix'
    path.write_bytes((Path(__file__).resolve().parents[1] / 'homes/apps/herdr-core.nix').read_bytes())
    update(path)
    result = path.read_text()
    assert 'version = "1.2.3";' in result
    assert f'x86_64-linux = "{"a" * 64}";' in result
    assert f'aarch64-linux = "{"b" * 64}";' in result
    release['version'] = '1.2.4'
    del targets['linux-aarch64']
    try:
        update(path)
    except RuntimeError:
        assert path.read_text() == result
    else:
        raise AssertionError('accepted incomplete release')

    check = TestCase()
    path = Path(tmp) / 'github.nix'
    release = {'tag_name': 'v1.2.3', 'assets': []}
    for package, asset, version, field in [
        ('multica', 'multica-cli-1.2.3-linux-amd64.tar.gz', '1.2.3', 'hash'),
        ('orca-ide', 'orca-linux.AppImage', '1.2.3', 'hash'),
        ('speakoflow', 'SpeakoFlow_1.2.3_amd64.AppImage', '1.2.3', 'hash'),
        ('zen', 'zen-x86_64.AppImage', 'latest', 'sha256'),
    ]:
        original = (Path(__file__).resolve().parents[1] / 'homes/apps' / f'{package}.nix').read_text()
        path.write_text(original)
        release['assets'] = [{'name': asset, 'digest': 'sha256:' + '00' * 32}]
        update(path)
        result = path.read_text()
        assert f'version = "{version}";' in result
        assert f'{field} = "sha256-{"A" * 43}=";' in result
        assert next(line for line in original.splitlines() if 'url = ' in line) in result

    for duplicate in ['version = "other";', 'url = "other";', 'hash = "other";']:
        ambiguous = original + '\n' + duplicate
        path.write_text(ambiguous)
        with check.assertRaises(RuntimeError):
            update(path)
        assert path.read_text() == ambiguous

    path.write_text(original)
    for digest in [None, 'sha256:00']:
        release['assets'][0]['digest'] = digest
        with check.assertRaises((RuntimeError, ValueError)):
            update(path)
        assert path.read_text() == original
