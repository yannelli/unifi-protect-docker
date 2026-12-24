#!/usr/bin/env python3
"""Verify a short recorded interval via Protect's native decoder. No frame is saved or printed."""
import argparse
from datetime import datetime
from ipaddress import IPv4Address
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('camera', type=IPv4Address, help='IP of an adopted camera')
    parser.add_argument('at', help='ISO timestamp with UTC offset, inside a recorded event')
    parser.add_argument('--channel', choices=(0, 2), type=int, default=0)
    args = parser.parse_args()
    stamp = datetime.fromisoformat(args.at.replace('Z', '+00:00'))
    if stamp.tzinfo is None:
        parser.error('Timestamp must include a time zone, e.g. Z for UTC')
    start = int(stamp.timestamp()*1000)
    # Substitution is limited to parsed IPv4 and integer values.
    sql = f'''SELECT f.folder || '/' || f.file FROM "recordingFiles" AS f
        JOIN cameras AS c ON c.id=f."cameraId" WHERE c."isAdopted"
        AND c.host='{args.camera}' AND f.type='rotating' AND f.channel={args.channel}
        AND {start} BETWEEN f.start AND f."end" ORDER BY f.start DESC LIMIT 1'''
    docker = ['sudo', 'docker', 'exec', '-u']
    path = subprocess.check_output(docker + ['postgres', 'unifi-protect', 'psql', '-XAt',
        '-v', 'ON_ERROR_STOP=1', '-p', '5433', '-d', 'unifi-protect', '-c', sql],
        timeout=12, text=True).strip()
    if not (path.startswith('/srv/unifi-protect/video/') and path.endswith('.ubv')
            and '..' not in path and '\n' not in path):
        raise SystemExit('No matching recording file. Check the time, event and channel.')
    # A single UBV may contain different codecs over its lifetime. The MP4
    # exporter may carry over an earlier codec label. Test the native MST path.
    script = r'''
        set -euo pipefail
        umask 077
        test "$(findmnt -nro FSTYPE -T /tmp)" = tmpfs
        d=$(mktemp -d /tmp/recorded-frame.XXXXXXXX)
        trap 'rm -rf -- "$d"' EXIT
        ulimit -f 8192
        LD_PRELOAD=/usr/local/lib/ubv-nfs.so timeout -k 3 60 ubvexport -s "$1" -b "$2" -e "$3" \
            -t unix:///var/run/mst/mst -o "$d" >/dev/null 2>&1
        set -- "$d"/*.jpg
        test -s "$1"
        head -c 8388608 "$1"
    '''
    res = subprocess.run(docker + ['ms', 'unifi-protect', 'bash', '-c', script, 'check',
        path, str(start), str(start+400)], capture_output=True, timeout=72)
    if res.returncode or not res.stdout:
        raise SystemExit(f'No recorded frame returned (exit {res.returncode}); try a time inside motion.')
    decoded = subprocess.run(['ffmpeg', '-v', 'error', '-threads', '1', '-f', 'mjpeg',
        '-i', 'pipe:0', '-frames:v', '1', '-an', '-f', 'framemd5', '-'],
        input=res.stdout, capture_output=True, timeout=12)
    lines = decoded.stdout.splitlines()
    if decoded.returncode or not any(line.startswith(b'0,') for line in lines):
        raise SystemExit('Protect returned a JPEG but FFmpeg could not decode it.')
    dimensions = next(line.split()[-1].decode() for line in lines if line.startswith(b'#dimensions'))
    print(f'{stamp.isoformat()} channel {args.channel}: Protect decoded recorded video; JPEG {dimensions} verified')


if __name__ == '__main__':
    main()
