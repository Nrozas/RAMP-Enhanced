#!/usr/bin/env python3
"""Import an offline RAMP installation into Enhanced; keep originals and rollback data.

Default: report only. --apply requires both stacks stopped. No project files are moved.
MySQL physical import requires the exact same server version and an empty destination.
"""
import argparse
import contextlib
import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import uuid

SYSTEM_DATABASES = {'mysql', 'sys', 'performance_schema', 'information_schema'}


def mysql_version(config):
    branch = config['mysql']['branch']
    return config['installed']['mysql'][branch]['version']


def databases(root, config):
    directory = root / 'mysql-data' / config['mysql']['branch']
    return sorted(p.name for p in directory.iterdir()
                  if p.is_dir() and not p.name.startswith(('#', '.')) and p.name not in SYSTEM_DATABASES)


def manifest(directory):
    result = {}
    for path in sorted(directory.rglob('*')):
        if path.is_symlink():
            raise RuntimeError(f'Symlink in data directory: {path}')
        if path.is_file():
            digest = hashlib.sha256()
            with path.open('rb') as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b''):
                    digest.update(chunk)
            result[str(path.relative_to(directory))] = (path.stat().st_size, digest.hexdigest())
    return result


def clone_verified(source, destination):
    # APFS copy-on-write avoids allocating another full datadir on a nearly full disk.
    # Refuse to fall back silently to a large physical copy.
    expected = manifest(source)
    subprocess.run(['/bin/cp', '-cRp', str(source), str(destination)], check=True)
    if manifest(destination) != expected or manifest(source) != expected:
        raise RuntimeError('Source changed or cloned data failed SHA-256 verification')


def save_json(path, config):
    temp = path.with_name('.import-' + uuid.uuid4().hex + '.tmp')
    try:
        fd = os.open(temp, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        with os.fdopen(fd, 'w') as stream:
            json.dump(config, stream, ensure_ascii=False, indent=2)
            stream.write('\n')
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def stopped(*roots):
    processes = subprocess.check_output(['/bin/ps', '-axo', 'pid=,comm='], text=True)
    active = [line.strip() for line in processes.splitlines()
              if any(str(root) + '/' in line for root in roots)]
    if active:
        raise RuntimeError('Stop both applications and all their services before importing. Active services: '
                           + ', '.join(line.split()[0] for line in active))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    base = Path.home() / 'Library/Application Support'
    parser.add_argument('--source', type=Path, default=base / 'RAMP')
    parser.add_argument('--destination', type=Path, default=base / 'RAMPEnhanced')
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    source, destination = args.source.resolve(), args.destination.resolve()
    if source == destination or source in destination.parents or destination in source.parents:
        raise RuntimeError('Source and destination must be separate, existing installations')
    old = json.loads((source / 'ramp.json').read_text())
    new = json.loads((destination / 'ramp.json').read_text())
    if mysql_version(old) != mysql_version(new) or old['mysql']['branch'] != new['mysql']['branch']:
        raise RuntimeError('MySQL versions differ: use logical dump/import instead')
    if databases(destination, new):
        raise RuntimeError('Destination already has project databases; refusing to overwrite them')
    existing_names = {n.lower() for v in new.get('vhosts', []) for n in [v['domain']] + v.get('aliases', [])}
    imported = []
    for site in old.get('vhosts', []):
        names = {n.lower() for n in [site['domain']] + site.get('aliases', [])}
        if names & existing_names:
            raise RuntimeError('Domain conflict: ' + site['domain'])
        if not Path(site['docroot']).is_dir():
            raise RuntimeError('Missing project folder: ' + site['docroot'])
        site = dict(site)
        site['id'] = str(uuid.uuid4()).upper()
        site['phpBranch'] = site.get('phpBranch') or old['apache'].get('defaultPHP')
        site['httpsEnabled'] = False
        site['lanEnabled'] = False
        imported.append(site)
        existing_names |= names
    for branch in {v.get('phpBranch') for v in imported} - {None}:
        if branch not in new.get('installed', {}).get('php', {}):
            raise RuntimeError('Install required PHP branch before importing: ' + branch)
    remote = source / 'remote'
    if remote.exists() and any(remote.iterdir()):
        raise RuntimeError('Source contains saved remote connections: migrate the vault separately first')
    print(json.dumps({'mysql': mysql_version(old), 'databases': databases(source, old),
                      'domains': [v['domain'] for v in imported], 'project_files': 'kept in original folders',
                      'mode': 'apply' if args.apply else 'report only'}, ensure_ascii=False, indent=2))
    if not args.apply:
        return
    with contextlib.ExitStack() as locks:
        for root in sorted([source, destination]):
            for name in ['ramp-app.lock', 'maintenance.lock']:
                fd = os.open(root / 'run' / name, os.O_CREAT | os.O_RDWR, 0o600)
                locks.callback(os.close, fd)
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        stopped(source, destination)
        stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
        backup = destination / 'backups' / ('ramp-import-' + stamp)
        backup.mkdir(mode=0o700, parents=True, exist_ok=False)
        save_json(backup / 'enhanced-before.json', new)
        save_json(backup / 'ramp-source.json', old)
        updated = json.loads(json.dumps(new))
        updated['vhosts'] = new.get('vhosts', []) + imported
        updated['php'] = old['php']
        updated['mysql'] = dict(old['mysql'])
        for field in ['port', 'bindAddress', 'tmpSocketSymlink']:
            if field in new['mysql']:
                updated['mysql'][field] = new['mysql'][field]
        updated['hosts']['manageHostsFile'] = True
        staged, moved = [], []
        try:
            for name in ['mysql-data/' + old['mysql']['branch'], 'redis-data']:
                src, dst = source / name, destination / name
                if not src.is_dir():
                    continue
                stage = dst.with_name(dst.name + '.import-' + stamp)
                staged.append(stage)
                clone_verified(src, stage)
                saved = backup / dst.name
                os.rename(dst, saved)
                moved.append((dst, saved))
                os.rename(stage, dst)
            stopped(source, destination)
            save_json(destination / 'ramp.json', updated)
        except BaseException:
            for dst, saved in reversed(moved):
                if dst.exists():
                    os.rename(dst, backup / (dst.name + '.failed-import'))
                os.rename(saved, dst)
            save_json(destination / 'ramp.json', new)
            raise
        finally:
            for stage in staged:
                if stage.exists():
                    shutil.rmtree(stage)
        print('Import complete. Backup and rollback instructions:', backup)
        (backup / 'RESTORE.txt').write_text(
            'Stop Enhanced and all its services. Keep the current imported datadirs as another backup.\n'
            'Restore mysql and redis directories from this folder to their previous locations,\n'
            'then restore enhanced-before.json as ramp.json with mode 0600.\n'
            'The original RAMP installation and all project folders were not modified.\n')


if __name__ == '__main__':
    try:
        main()
    except (Exception, KeyboardInterrupt) as error:
        print('Import stopped:', error, file=sys.stderr)
        sys.exit(1)
