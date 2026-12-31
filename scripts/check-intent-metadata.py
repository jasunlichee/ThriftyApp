#!/usr/bin/env python3
"""Check compiled App Intent descriptions for device-specific wording.

This catches the ITMS-90626 regression seen in Thrifty; it is not Apple's full validator.
Accepts an .app directory or an .xcarchive path. No credentials are read.
"""
import json
import re
import sys
from pathlib import Path

if len(sys.argv) != 2:
    sys.exit('Usage: python3 scripts/check-intent-metadata.py <app-or-xcarchive>')
root = Path(sys.argv[1])
if root.suffix == '.xcarchive':
    apps = list((root / 'Products/Applications').glob('*.app'))
    if len(apps) != 1:
        sys.exit('Expected one app in the archive.')
    root = apps[0]
metadata = root / 'Metadata.appintents/extract.actionsdata'
try:
    data = json.loads(metadata.read_text())
except (OSError, ValueError):
    sys.exit('Compiled App Intent metadata is missing or unreadable.')

forbidden = re.compile(r'\b(?:iphone|ipad|ipod|homepod|apple watch|apple tv)\b', re.I)
failures = []
checked = 0

def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for item in value.values():
            yield from strings(item)
    elif isinstance(value, list):
        for item in value:
            yield from strings(item)

def visit(value, path=''):
    global checked
    if isinstance(value, dict):
        for key, item in value.items():
            location = path + '/' + key
            if 'description' in key.lower():
                for text in strings(item):
                    checked += 1
                    if forbidden.search(text):
                        failures.append(location)
            else:
                visit(item, location)
    elif isinstance(value, list):
        for index, item in enumerate(value):
            visit(item, path + '/' + str(index))

visit(data)
for path in sorted(set(failures)):
    print('FAIL: device-specific wording in compiled intent description at ' + path)
if failures:
    sys.exit(1)
if not checked:
    sys.exit('No intent descriptions found; cannot validate the expected metadata.')
print(f'PASS: checked {checked} compiled intent description strings, including hidden intents.')
