#!/usr/bin/env python3
"""Package an existing signed development app without building or changing it."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('app', type=Path)
parser.add_argument('--out', type=Path, default=Path('dist-app'))
args = parser.parse_args()
app = args.app.resolve()
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
if app.name != 'RAMPEnhanced.app' or info.get('CFBundleIdentifier') != 'local.ramp.enhanced':
    parser.error('Expected an existing RAMPEnhanced.app bundle')
version, build = str(info['CFBundleShortVersionString']), str(info['CFBundleVersion'])
if not re.fullmatch(r'\d+\.\d+\.\d+', version) or not re.fullmatch(r'\d+', build):
    parser.error('Invalid application version/build')
for path in app.rglob('*'):
    if path.is_file() and (path.suffix.lower() in {'.pem', '.key', '.p12', '.p8', '.pfx', '.sql', '.mobileprovision', '.provisionprofile'}
                           or path.name in {'ramp.json', 'vault.json', 'sites.json', '.env'}):
        parser.error('Refusing private/runtime data in application bundle: ' + str(path.relative_to(app)))
subprocess.run(['/usr/bin/codesign', '--verify', '--deep', '--strict', str(app)], check=True)
args.out.mkdir(parents=True, exist_ok=True)
archive = args.out / f'RAMPEnhanced-{version}-build{build}-experimental-arm64.zip'
if archive.exists():
    parser.error('Output already exists; move it before packaging again')
subprocess.run(['/usr/bin/ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', str(app), str(archive)], check=True)
digest = hashlib.sha256()
with archive.open('rb') as stream:
    for chunk in iter(lambda: stream.read(1024 * 1024), b''):
        digest.update(chunk)
checksum = archive.with_suffix('.zip.sha256')
checksum.write_text(f'{digest.hexdigest()}  {archive.name}\n')
print(f'Existing app: {version} ({build}); minimum macOS: {info.get("LSMinimumSystemVersion", "unknown")}')
print(archive)
print(checksum)
print('Experimental development build; no notarization or new compilation performed.')
