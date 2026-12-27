import base64
import json
import os
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

raw = os.environ.pop('HOOSH_SIGNING', '')
if not raw:
    raise SystemExit('Missing HOOSH_SIGNING. See README.md. No fallback signing key will be generated.')
config = json.loads(raw)
root = Path(os.environ['ANDROID_HOME']) / 'build-tools'
tools = max((d for d in root.iterdir() if (d/'apksigner').is_file() and d.name.replace('.', '').isdigit()), key=lambda d: tuple(map(int, d.name.split('.'))))
Path('signed').mkdir(exist_ok=True)
with TemporaryDirectory() as tmp:
    store = Path(tmp) / 'app.keystore'
    store.write_bytes(base64.b64decode(config['store'], validate=True))
    env = dict(os.environ, STORE_PASS=config['password'], KEY_PASS=config.get('keyPassword', config['password']))
    for flavor in ('player', 'admin'):
        apk, = Path(f'app/build/outputs/apk/{flavor}/release').glob('*-unsigned.apk')
        out = Path(f'signed/HooshKadeh-{flavor.title()}-V2.3.apk')
        run([tools/'zipalign', '-c', '4', apk], check=True)
        run([tools/'apksigner', 'sign', '--ks', store, '--ks-type', config.get('type', 'PKCS12'), '--ks-key-alias', config['alias'], '--ks-pass', 'env:STORE_PASS', '--key-pass', 'env:KEY_PASS', '--out', out, apk], check=True, env=env)
        run([tools/'apksigner', 'verify', '--verbose', '--print-certs', out], check=True)
