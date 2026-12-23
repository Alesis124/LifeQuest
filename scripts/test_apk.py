"""Audit an ARM64 test APK and run its actual Python modules on CPython 3.13."""
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

from check_installer_dex import verify_installer

root = Path(__file__).resolve().parents[1]
apk, pack = [Path(p).resolve() for p in sys.argv[1:]]
verify_installer(apk)
assert sys.version_info[:2] == (3, 13)
with tempfile.TemporaryDirectory() as td:
    dest = Path(td)
    engine = dest/'app.imy'
    data = dest/'data'
    with zipfile.ZipFile(apk) as z:
        assert z.testzip() is None
        meta = json.loads(z.read('assets/paquete.json'))
        assert meta == json.loads((root/'android/app/src/main/assets/paquete.json').read_text(encoding='utf-8'))
        assert {k.split('/')[1] for k in z.namelist() if k.startswith('lib/')} == {'arm64-v8a'}
        assert 'lib/arm64-v8a/libapp.so' in z.namelist()
        assert 'lib/arm64-v8a/libonnxruntime.so' in z.namelist()
        has_data = {'lenguaje.json', 'LifeQuest-IA44.json'} | {e['name'] for e in meta['files'] if not e['name'].endswith('.txt')}
        def no_model(archive):
            names = {Path(p).name for p in archive.namelist()}
            assert not (names & has_data), names & has_data
        no_model(z)
        for k in z.namelist():
            if k.endswith('.imy'):
                with zipfile.ZipFile(io.BytesIO(z.read(k))) as p:
                    no_model(p)
        engine.write_bytes(z.read('assets/chaquopy/app.imy'))
        with zipfile.ZipFile(engine) as app:
            assert {'pack_path.pyc','mobile40.pyc','boot_local.pyc','language_pack.pyc'} <= set(app.namelist())
            print('APK verified, model absent, %d Python modules' % len(app.namelist()),flush=True)
    assert pack.stat().st_size == meta['size'] < 100000000
    with pack.open('rb') as stream:
        assert hashlib.file_digest(stream,'sha256').hexdigest() == meta['sha256']
    with zipfile.ZipFile(pack) as z:
        assert sorted(z.namelist()) == sorted(e['name'] for e in meta['files'])
        data.mkdir()
        for e in meta['files']:
            assert Path(e['name']).name == e['name']
            blob=z.read(e['name'])
            assert len(blob)==e['size'] and hashlib.sha256(blob).hexdigest()==e['sha256']
            (data/e['name']).write_bytes(blob)
    env = os.environ.copy()
    env.update(LIFEQUEST_ONNX='1', LIFEQUEST_TEST_ENGINE=str(engine), LIFEQUEST_DATA=str(data))
    subprocess.run([sys.executable,str(root/'pruebas40/test_motor.py')],env=env,check=True)

