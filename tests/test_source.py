"""Source-only checks, including the fully merged Compose profiles."""
import json
import os
from pathlib import Path
import re
import subprocess
import unittest
import xml.etree.ElementTree as ET


class SourceTests(unittest.TestCase):
    def test_python_and_embedded_scripts(self):
        for path in Path('deploy').glob('*.py'):
            compile(path.read_text(), str(path), 'exec')
        for name in ('upgrade.Dockerfile', 'deploy/check-nfs-locks.sh'):
            code = Path(name).read_text().split("<<'PY'\n", 1)[1].split('\nPY\n', 1)[0]
            compile(code, name, 'exec')

    def test_locks(self):
        expected = set('unifi-protect ai-feature-console ai-feature-controller ds ms msp '
                       'msr mst protect-verify unifi-face-shared-lib unifi-user-assets'.split())
        for distro, suffix in [(11, ''), (13, '-deb13')]:
            path = Path(f'deploy/protect-7.4.119{suffix}.lock')
            packages = set()
            self.assertTrue(path.read_bytes().endswith(b'\n'))
            for line in path.read_text().splitlines():
                sha, name, url = line.split()
                self.assertRegex(sha, r'^[a-f0-9]{64}$')
                self.assertNotIn(name, packages)
                packages.add(name)
                self.assertTrue(url.startswith('https://fw-download.ubnt.com/data/'))
                self.assertIn(f'-uos-deb{distro}-arm64-', url)
                self.assertTrue(url.endswith('.deb'))
                if name == 'unifi-protect':
                    self.assertIn('-7.4.119-', url)
            self.assertEqual(expected, packages)

    def test_documentation(self):
        ET.parse('docs/assets/protect-lab.svg')
        for page in [*Path('.').glob('*.md'), *Path('docs').glob('*.md')]:
            for url in re.findall(r'\]\(([^)]+)\)', page.read_text()):
                if not url.startswith('https://'):
                    self.assertTrue((page.parent / url.split('#')[0]).is_file(), (page, url))

    def compose(self, *overrides, nfs=None):
        # Do not consume .env, local Compose overrides or real NAS addresses.
        env = {k: v for k, v in os.environ.items() if not k.startswith(('COMPOSE_', 'NFS_'))}
        env.update(nfs or {})
        cmd = ['docker', 'compose', '--env-file', '.env.example']
        if overrides:
            for profile in ('local', *overrides):
                cmd += ['-f', f'compose.{profile}.yaml']
        return subprocess.run(cmd + ['config', '--format', 'json'], env=env,
                              capture_output=True, text=True, timeout=20)

    def test_incomplete_nfs_config(self):
        for var, value in [('NFS_SERVER', '192.0.2.20'), ('NFS_EXPORT', '/example/recorder')]:
            result = self.compose('synology', nfs={var: value})
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('NFS_EXPORT' if var == 'NFS_SERVER' else 'NFS_SERVER', result.stderr)

    def test_profiles(self):
        nfs = {'NFS_SERVER': '192.0.2.20', 'NFS_EXPORT': '/example/recorder'}
        for profiles in [(), ('synology',), ('os6',), ('synology', 'os6')]:
            with self.subTest(profiles=profiles):
                result = self.compose(*profiles, nfs=nfs)
                self.assertEqual(result.returncode, 0, result.stderr)
                config = json.loads(result.stdout)
                self.assertEqual(config['name'], 'unvr')
                service = config['services']['unifi-protect']
                self.assertEqual(service['pull_policy'], 'never')
                self.assertEqual(service['cgroup_parent'], 'unvr.slice')
                self.assertEqual(service['cgroup'], 'private')
                self.assertFalse(service.get('privileged'))
                self.assertFalse(service.get('devices'))
                self.assertIn('mountpoint -q /data', service['command'][-1])
                os6 = 'os6' in profiles
                tag = '6.1.7-7.4.119' if os6 else '5.1.33-7.4.119-nfs2'
                self.assertEqual(service['image'], f'local/unifi-protect:{tag}')
                if os6:
                    self.assertEqual(service['entrypoint'], ['/usr/local/sbin/require-console-data'])
                    self.assertEqual(service['configs'][0]['source'], 'protect-ubv-nfs')
                mounts = {v['target']: v for v in service['volumes']}
                for path in ('/data', '/persistent'):
                    self.assertEqual(mounts[path]['source'], '/srv/unvr' + path)
                if 'synology' not in profiles:
                    self.assertEqual(mounts['/srv']['source'], '/srv/unvr/media/srv')
                    self.assertNotIn('/srv/unifi-protect/video', mounts)
                    continue
                self.assertEqual(service['environment']['UNVR_VIDEO_NFS'], '1')
                opts = config['volumes']['synology-video']['driver_opts']
                self.assertEqual(opts['device'], ':/example/recorder')
                self.assertIn('addr=192.0.2.20,nfsvers=4.1,', opts['o'])
                for path, subpath in [('/srv', 'recorder-root'), ('/srv/unifi-protect/video', 'video')]:
                    self.assertEqual(mounts[path]['source'], 'synology-video')
                    self.assertEqual(mounts[path]['volume']['subpath'], subpath)
                for name in ('ai-feature-console', 'ds', 'ms', 'ulp-go', 'unifi-core', 'unifi-protect'):
                    self.assertEqual(mounts[f'/srv/{name}']['source'], f'/srv/unvr/media/srv/{name}')


if __name__ == '__main__':
    unittest.main(verbosity=2)
