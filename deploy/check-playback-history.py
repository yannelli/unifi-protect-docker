#!/usr/bin/env python3
"""Exercise Protect's native timeline reader for one bounded recording window."""
import argparse
from datetime import datetime
from ipaddress import IPv4Address
import json
from pathlib import PurePosixPath
import subprocess


# The HTTP handler can return 200 with no intervals after an exception. Read
# the same metadata with the same account and NFS adapter, surfacing errors.
CHECK = r'''
const list = require('node:util').promisify(
    require('/usr/share/unifi-protect/app/node_modules/.bin/ufp.node').ubvFileListFragments);
const args = JSON.parse(require('node:fs').readFileSync(0, 'utf8'));
(async () => {
    const results = [];
    for (const query of args) {
        const {elements} = await list(query);
        results.push(elements.map(x => [Number(x.wallClockStart), Number(x.wallClockEnd)]));
    }
    console.log(JSON.stringify(results));
})().catch(err => {
    console.error(err.message === 'Interrupted system call' ? 'Interrupted system call' : 'Fragment lookup failed');
    process.exitCode = 1;
});
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('camera', type=IPv4Address, help='IP of an adopted camera')
    parser.add_argument('at', help='ISO timestamp with time zone inside the recording')
    args = parser.parse_args()
    stamp = datetime.fromisoformat(args.at.replace('Z', '+00:00'))
    if stamp.tzinfo is None:
        parser.error('Include a UTC offset or Z')
    t = int(stamp.timestamp() * 1000)
    start, end = t - 60_000, t + 60_000
    sql = f'''SELECT f.channel, f.folder || '/' || f.file, f.start, f."end"
        FROM "recordingFiles" f JOIN cameras c ON f."cameraId"=c.id
        WHERE c."isAdopted" AND c.host='{args.camera}' AND f.type='rotating'
        AND f.channel IN (0,2) AND f.start <= {end} AND f."end" >= {start}
        ORDER BY f.channel, f.start'''
    rows = subprocess.check_output(['sudo', 'docker', 'exec', '-u', 'postgres', 'unifi-protect',
        'psql', '-XAt', '-v', 'ON_ERROR_STOP=1', '-p', '5433', '-d', 'unifi-protect', '-c', sql],
        text=True, timeout=10).splitlines()
    if not rows:
        raise SystemExit('No indexed files for this interval')
    queries, channels = [], []
    for row in rows:
        channel, filename, first, last = row.split('|')
        path = PurePosixPath(filename)
        if (not path.is_relative_to('/srv/unifi-protect/video') or '..' in path.parts
                or path.suffix != '.ubv'):
            raise SystemExit('Unexpected recording path')
        queries.append(dict(fileName=filename, wallClockStart=max(start, int(first)),
                            wallClockEnd=min(end, int(last))))
        channels.append(channel)
    result = subprocess.run(['sudo', 'docker', 'exec', '-i', '-u', 'unifi-protect', 'unifi-protect',
        'timeout', '12', 'env', 'LD_PRELOAD=/usr/local/lib/ubv-nfs.so', 'node24', '-e', CHECK],
        input=json.dumps(queries), text=True, capture_output=True, timeout=18)
    if result.returncode:
        if 'Interrupted system call' in result.stderr:
            raise SystemExit('Native fragment lookup failed: Interrupted system call')
        raise SystemExit(f'Native fragment lookup failed: exit {result.returncode}')
    intervals = json.loads(result.stdout)
    found = False
    for channel in sorted(set(channels)):
        spans = sorted((a, b) for ch, group in zip(channels, intervals) if ch == channel
                       for a, b in group if a <= end and b >= start)
        covers = any(a <= t <= b for a, b in spans)
        found |= covers
        print(f'{stamp.isoformat()} channel {channel}: {len(spans)} intervals, covers time: {covers}')
    if not found:
        raise SystemExit('No fragment covered the requested instant')


if __name__ == '__main__':
    main()
