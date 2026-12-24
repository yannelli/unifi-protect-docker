// NFS emulates flock via byte-range locks: LOCK_SH needs read access and
// LOCK_EX needs write access. Protect uses separate file descriptions for
// locking and actual I/O, including O_WRONLY lock handles for readers. Keep
// real kernel locking and allow both lock modes on existing NFS media.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/magic.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <sys/vfs.h>
#include <unistd.h>

#define VIDEO "/srv/unifi-protect/video"
static bool on_nfs;

// Docker establishes the mounts before the service starts. No per-frame stat.
__attribute__((constructor)) static void check_mount(void)
{
    struct statfs fs;
    on_nfs = statfs(VIDEO, &fs) == 0 && fs.f_type == NFS_SUPER_MAGIC;
}

static bool recording(const char *path)
{
    if (!on_nfs || strncmp(path, VIDEO "/", sizeof(VIDEO)) != 0)
        return false;
    const char *suffix = strrchr(path, '.');
    return suffix && !strcmp(suffix, ".ubv") && !strstr(path, "/../");
}

// On arm64 open/open64 have the same ABI. Forward via openat, preserving all
// flags and any creation mode. Never create or truncate a file for a reader.
int open(const char *path, int flags, ...)
{
    mode_t mode = 0;
    if (flags & O_CREAT || (flags & O_TMPFILE) == O_TMPFILE) {
        va_list ap;
        va_start(ap, flags);
        mode = va_arg(ap, mode_t);
        va_end(ap);
    } else if ((flags & O_ACCMODE) != O_RDWR &&
               !(flags & (O_TRUNC | O_PATH | O_DIRECTORY)) && recording(path)) {
        int fd = openat(AT_FDCWD, path, (flags & ~O_ACCMODE) | O_RDWR | O_NOFOLLOW);
        if (fd >= 0)
            return fd;
        // A read-only archive may still be usable for ordinary, unlocked reads.
    }
    return openat(AT_FDCWD, path, flags, mode);
}
extern __typeof__(open) open64 __attribute__((alias("open")));

// C++ file streams may open via stdio, which calls glibc's internal open.
FILE *fopen(const char *path, const char *mode)
{
    FILE *(*next)(const char *, const char *) = dlsym(RTLD_NEXT, "fopen");
    if (!next) {
        errno = ENOSYS;
        return NULL;
    }
    if (mode[0] == 'r' && strspn(mode + 1, "be") == strlen(mode + 1) && recording(path)) {
        int flags = O_RDWR | O_NOFOLLOW;
        if (strchr(mode, 'e'))
            flags |= O_CLOEXEC;
        int fd = openat(AT_FDCWD, path, flags);
        if (fd >= 0) {
            FILE *stream = fdopen(fd, "r");
            if (stream)
                return stream;
            close(fd);
        }
    }
    return next(path, mode);
}
extern __typeof__(fopen) fopen64 __attribute__((alias("fopen")));
