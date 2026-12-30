#!/bin/sh
# Xcode Cloud restores local Firebase configuration from a secret workflow variable.
# Do not enable shell tracing: the environment contains build credentials.
set -eu

thrifty_repository="${CI_PRIMARY_REPOSITORY_PATH:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}"
python3 - "$thrifty_repository/Thrifty/GoogleService-Info.plist" <<'PY'
import base64
import os
import pathlib
import plistlib
import sys
import tempfile

config_path = pathlib.Path(sys.argv[1])
encoded = os.environ.get('THRIFTY_FIREBASE_CONFIG_BASE64', '')
if not encoded:
    if config_path.is_file() and not os.environ.get('CI'):
        print('Using existing local Firebase configuration.')
        sys.exit(0)
    sys.exit('Missing THRIFTY_FIREBASE_CONFIG_BASE64. Add it as a secret Xcode Cloud workflow variable; do not commit the Firebase plist.')

try:
    if len(encoded) > 262144:
        raise ValueError()
    payload = base64.b64decode(''.join(encoded.split()), validate=True)
    config = plistlib.loads(payload)
    required = ('API_KEY', 'BUNDLE_ID', 'PROJECT_ID', 'GOOGLE_APP_ID', 'CLIENT_ID', 'REVERSED_CLIENT_ID')
    if not isinstance(config, dict) or any(not isinstance(config.get(key), str) or not config[key].strip() for key in required):
        raise ValueError()
    if config['BUNDLE_ID'] != 'jasunlichee.Thrifty':
        raise ValueError()
except Exception:
    sys.exit('Invalid Firebase build configuration. Supply base64-encoded GoogleService-Info.plist for regular Thrifty. Values are hidden.')

config_path.parent.mkdir(parents=True, exist_ok=True)
temporary = None
try:
    with tempfile.NamedTemporaryFile(dir=config_path.parent, prefix='.firebase-', delete=False) as output:
        temporary = pathlib.Path(output.name)
        os.chmod(temporary, 0o600)
        output.write(payload)
    temporary.replace(config_path)
finally:
    if temporary is not None:
        temporary.unlink(missing_ok=True)
print('Firebase build configuration restored; values hidden.')
PY
