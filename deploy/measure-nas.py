#!/usr/bin/env python3
"""Read client-side NFS and Ethernet counters only. No files on the NAS are opened."""
import argparse
from pathlib import Path
import time


def snapshot(source):
    counters = {}
    src = None
    for line in Path('/proc/self/mountstats').read_text().splitlines():
        if line.startswith('device '):
            src = line.split()[1]
        if src != source:
            continue
        fields = line.split()
        if fields and fields[0] in {'bytes:', 'READ:', 'WRITE:', 'COMMIT:', 'GETATTR:', 'LOCK:', 'LOCKU:', 'age:'}:
            counters[fields[0][:-1]] = [int(x) for x in fields[1:]]
    if 'bytes' not in counters:
        raise SystemExit('Synology export not mounted in this namespace; run on the Docker host')
    eth = Path('/sys/class/net/end0/statistics')
    counters['link'] = [int((eth / name).read_text()) for name in ('rx_bytes', 'tx_bytes')]
    return time.monotonic(), counters


def report(start, end):
    elapsed = end[0] - start[0]
    d = {k: [b-a for a, b in zip(start[1][k], vals)] for k, vals in end[1].items()}
    if any(x < 0 for vals in d.values() for x in vals):
        raise SystemExit('Mount or interface counters reset during measurement; start a new sample')
    # Byte fields 5/6 are server read/write payload, not reads satisfied by the Linux cache.
    read, write = d['bytes'][4:6]
    rx, tx = d['link']
    print(f'{elapsed:.1f}s: NAS reads {read/1048576:.2f} MiB ({read*8/elapsed/1e6:.3f} Mb/s), '
          f'writes {write/1048576:.2f} MiB ({write*8/elapsed/1e6:.3f} Mb/s); '
          f'end0 RX/TX {rx*8/elapsed/1e6:.2f}/{tx*8/elapsed/1e6:.2f} Mb/s')
    for op in ('READ', 'WRITE', 'COMMIT', 'GETATTR', 'LOCK', 'LOCKU'):
        v = d.get(op)
        if v and v[0]:
            print(f'  {op} calls={v[0]}, retransmits={v[1]-v[0]}, timeouts={v[2]}, '
                  f'avg RTT={v[6]/v[0]:.2f} ms, avg completion={v[7]/v[0]:.2f} ms')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', help='Exact NFS source as mounted, e.g. server:/export')
    parser.add_argument('seconds', type=int, nargs='?', default=60)
    args = parser.parse_args()
    if args.seconds < 1:
        parser.error('seconds must be positive')
    start = snapshot(args.source)
    time.sleep(args.seconds)
    report(start, snapshot(args.source))
