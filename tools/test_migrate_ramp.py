import json
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).with_name('migrate-ramp.py').resolve()


class MigrationTests(unittest.TestCase):
    def test_import_preserves_source_and_backs_up_destination(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parents[1] / 'work') as folder:
            source, dest = Path(folder) / 'source', Path(folder) / 'destination'
            project = Path(folder) / 'project'
            project.mkdir()
            config = {'mysql': {'branch': '9.7', 'port': 3306, 'rootPassword': 'fixture'},
                      'installed': {'mysql': {'9.7': {'version': '9.7.2'}}, 'php': {'8.4': {'version': '8.4.27'}}},
                      'apache': {'defaultPHP': '8.4'}, 'php': {'branches': {}},
                      'hosts': {'manageHostsFile': False}, 'vhosts': []}
            for root in [source, dest]:
                (root / 'run').mkdir(parents=True)
                (root / 'mysql-data/9.7/mysql').mkdir(parents=True)
                (root / 'redis-data').mkdir()
                (root / 'ramp.json').write_text(json.dumps(config))
            (source / 'mysql-data/9.7/projectdb').mkdir()
            original = b'fixture database data\x00\xff'
            (source / 'mysql-data/9.7/projectdb/table.ibd').write_bytes(original)
            (dest / 'mysql-data/9.7/mysql/before').write_text('destination sentinel')
            config['vhosts'] = [{'domain': 'fixture.test', 'docroot': str(project), 'enabled': True}]
            (source / 'ramp.json').write_text(json.dumps(config))
            run = subprocess.run(['python3', str(SCRIPT), '--source', str(source), '--destination', str(dest), '--apply'], capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertEqual((source / 'mysql-data/9.7/projectdb/table.ibd').read_bytes(), original)
            self.assertEqual((dest / 'mysql-data/9.7/projectdb/table.ibd').read_bytes(), original)
            backup = next((dest / 'backups').iterdir())
            self.assertEqual((backup / '9.7/mysql/before').read_text(), 'destination sentinel')
            imported = json.loads((dest / 'ramp.json').read_text())
            self.assertEqual(imported['vhosts'][0]['phpBranch'], '8.4')
            self.assertEqual(imported['vhosts'][0]['docroot'], str(project))
            self.assertTrue(imported['hosts']['manageHostsFile'])
            self.assertEqual((dest / 'ramp.json').stat().st_mode & 0o777, 0o600)
            repeat = subprocess.run(['python3', str(SCRIPT), '--source', str(source), '--destination', str(dest), '--apply'], capture_output=True, text=True)
            self.assertNotEqual(repeat.returncode, 0)
            self.assertIn('refusing to overwrite', repeat.stderr)


if __name__ == '__main__':
    unittest.main()
