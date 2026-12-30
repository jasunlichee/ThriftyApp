#!/usr/bin/env python3
"""Exercise the cloud config loader using synthetic configuration only."""
import base64
import os
import pathlib
import plistlib
import stat
import subprocess
import tempfile

script = pathlib.Path(__file__).resolve().parents[1] / 'ci_scripts/ci_post_clone.sh'
config = {key: 'synthetic-' + key for key in ('API_KEY', 'PROJECT_ID', 'GOOGLE_APP_ID', 'CLIENT_ID', 'REVERSED_CLIENT_ID')}
config['BUNDLE_ID'] = 'jasunlichee.Thrifty'

def encoded(value):
    return base64.b64encode(plistlib.dumps(value)).decode()

def run(value=None, *, cloud=True, existing=False):
    with tempfile.TemporaryDirectory() as folder:
        env = {key: value for key, value in os.environ.items() if key not in ('CI', 'THRIFTY_FIREBASE_CONFIG_BASE64')}
        env['CI_PRIMARY_REPOSITORY_PATH'] = folder
        if cloud:
            env['CI'] = 'TRUE'
        if value is not None:
            env['THRIFTY_FIREBASE_CONFIG_BASE64'] = value
        target = pathlib.Path(folder) / 'Thrifty/GoogleService-Info.plist'
        if existing:
            target.parent.mkdir(parents=True)
            target.write_bytes(plistlib.dumps(config))
        result = subprocess.run(['sh', str(script)], env=env, capture_output=True, text=True)
        output = result.stdout + result.stderr
        assert config['API_KEY'] not in output, 'Configuration value exposed'
        data = target.read_bytes() if target.exists() else None
        mode = stat.S_IMODE(target.stat().st_mode) if target.exists() else None
        return result.returncode, data, mode

code, data, mode = run(encoded(config))
assert code == 0 and plistlib.loads(data) == config and mode == 0o600
assert run()[0] != 0
assert run('not-valid-base64!')[0] != 0
assert run(base64.b64encode(b'not a plist').decode())[0] != 0
assert run(encoded(dict(config, BUNDLE_ID='example.wrong-app')))[0] != 0
incomplete = dict(config); del incomplete['API_KEY']
assert run(encoded(incomplete))[0] != 0
assert run('A' * 262145)[0] != 0
assert run(cloud=False, existing=True)[0] == 0
assert run(cloud=True, existing=True)[0] != 0
print('PASS: 9 synthetic cloud configuration checks; no configuration values printed.')
