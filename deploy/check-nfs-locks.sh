#!/bin/bash
# Reproduce both combinations of file access mode and flock on a scratch file. Don't
# lock an active recording. Run from the Docker host against the built image.
set -euo pipefail
cd "$(dirname "$0")/.."
image=${1:-$(sudo docker compose config --images)}
sudo docker volume inspect unvr_synology-video >/dev/null
sudo docker run -i --rm --pull never --network none --user ms \
  --mount type=volume,src=unvr_synology-video,dst=/srv/unifi-protect/video,volume-subpath=video,volume-nocopy \
  "$image" env LD_PRELOAD=/usr/local/lib/ubv-nfs.so python3 - <<'PY'
import ctypes as c
import fcntl, os, pathlib, tempfile
base = '/srv/unifi-protect/video'
assert os.path.ismount(base)
libc = c.CDLL(None)
libc.fopen.argtypes = [c.c_char_p, c.c_char_p]
libc.fopen.restype = c.c_void_p
libc.fileno.argtypes = [c.c_void_p]
libc.fclose.argtypes = [c.c_void_p]

def check(fd, path):
    assert os.read(fd, 5) == b'probe'
    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    with open(path, 'r+b') as other:
        try:
            fcntl.flock(other, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            pass
        else:
            raise RuntimeError('conflicting writer was not blocked')
    fcntl.flock(fd, fcntl.LOCK_UN)
    with open(path, 'r+b') as other:
        fcntl.flock(other, fcntl.LOCK_EX | fcntl.LOCK_NB)

with tempfile.TemporaryDirectory(dir=base, prefix='.lock-check-') as tmp:
    path = pathlib.Path(tmp) / 'test.ubv'
    path.write_bytes(b'probe')
    with open(path, 'rb') as reader:
        check(reader.fileno(), path)
    lock_fd = os.open(path, os.O_WRONLY | os.O_CLOEXEC)
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_SH | fcntl.LOCK_NB)
        with open(path, 'r+b') as other:
            fcntl.flock(other, fcntl.LOCK_SH | fcntl.LOCK_NB)
            try:
                fcntl.flock(other, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                pass
            else:
                raise RuntimeError('shared lock did not exclude a writer')
    finally:
        os.close(lock_fd)
    stream = libc.fopen(os.fsencode(path), b'rb')
    assert stream
    try:
        check(libc.fileno(stream), path)
    finally:
        libc.fclose(stream)
    assert path.read_bytes() == b'probe'
    other = path.rename(path.with_suffix('.txt'))
    with open(other, 'rb') as f:
        assert (fcntl.fcntl(f, fcntl.F_GETFL) & os.O_ACCMODE) == os.O_RDONLY
print('NFS: UBV reader lock, competing writer exclusion, unlock and file contents OK')
PY
