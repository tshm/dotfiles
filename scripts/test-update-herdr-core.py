import runpy
from pathlib import Path
from tempfile import TemporaryDirectory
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
