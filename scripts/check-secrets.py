#!/usr/bin/env python3
"""Check tracked/indexed files without printing credential values."""
import re
import subprocess
import sys
from pathlib import PurePosixPath

PATTERNS = {
    'private key': rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    'Google API key': rb'AIza[0-9A-Za-z_-]{35}',
    'AWS access key': rb'AKIA[A-Z0-9]{16}',
    'GitHub token': rb'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}',
    'API secret': rb'\bsk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{30,}',
    'service-account private key': rb'"private_key"\s*:\s*"[^"\r\n]+',
    'credential URL': rb'https?://[^\s/:]+:[^\s/@]+@',
}

def main():
    staged = '--staged' in sys.argv
    paths = subprocess.check_output(['git', 'ls-files', '-z']).decode().split('\0')
    findings = []
    for name in filter(None, paths):
        path = PurePosixPath(name)
        if (path.name == 'GoogleService-Info.plist' or path.suffix in {'.p8', '.p12', '.mobileprovision'}
                or path.name == '.env' or (path.name.startswith('.env.') and path.name != '.env.example')):
            findings.append((name, 'local configuration/signing file must not be tracked'))
            continue
        if staged:
            result = subprocess.run(['git', 'show', ':' + name], capture_output=True)
            if result.returncode:
                continue
            data = result.stdout
        else:
            try:
                with open(name, 'rb') as source:
                    data = source.read()
            except FileNotFoundError:
                continue
        if b'\x00' in data:  # Skip binary assets; filenames above still catch signing files.
            continue
        for label, pattern in PATTERNS.items():
            if re.search(pattern, data):
                findings.append((name, label))
    for name, label in findings:
        print(f'BLOCKED: {name}: {label} (value hidden)')
    if findings:
        return 1
    print('Credential-pattern scan passed. This does not audit Git history or server access rules.')
    return 0

if __name__ == '__main__':
    sys.exit(main())
