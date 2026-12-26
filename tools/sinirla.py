"""Bir programı, yalnız verilen dizine yazabilecek ve TCP kullanamayacak biçimde başlatır.

    python3 -I tools/sinirla.py YAZILABİLİR-DİZİN PROGRAM [ARGÜMAN...]

Başka yerde dosya oluşturma, yazma, taşıma ve silme çekirdeğin Landlock özelliğiyle
(ABI 4+, Linux 6.7+), izin, sahip, zaman ve ek öznitelik değiştirme ise seccomp ile
(her yerde) reddedilir.  Yetki gerekmez; sınır alt süreçlere de geçer.  Kurulamazsa
program hiç başlatılmaz (çıkış 126).  Yalnız x86-64.

Güvenilmeyen programlar için korumalı alan değildir: okuma, UDP, unix soketleri ve
aygıtlara ioctl sınırlanmaz.
"""
import ctypes
import os
import struct
import sys

READ = 1 << 0 | 1 << 2 | 1 << 3   # execute, read_file, read_dir
FILES = (1 << 15) - 1             # ABI 3'teki bütün dosya hakları
TCP = 3                           # bind, connect
# Landlock'un kapsamadığı üst veri çağrıları (x86-64 numaraları).
METADATA = (
    90, 91, 268, 452,                  # chmod, fchmod, fchmodat, fchmodat2
    92, 93, 94, 260,                   # chown, fchown, lchown, fchownat
    132, 235, 261, 280,                # utime, utimes, futimesat, utimensat
    188, 189, 190, 197, 198, 199,      # setxattr..., removexattr...
    463, 466, 469,                     # setxattrat, removexattrat, file_setattr
    425)                               # io_uring_setup: aynı işleri dolaylı yapabilir
IOCTL, SETFLAGS = 16, (0x40086602, 0x40046602, 0x401c5820)
libc = ctypes.CDLL(None, use_errno=True)


def call(number, *args):
    result = libc.syscall(number, *args)
    if result < 0:
        raise OSError(ctypes.get_errno(), "Landlock")
    return result


def allow(ruleset, path, rights):
    fd = os.open(path, os.O_PATH | os.O_CLOEXEC)
    if not os.path.isdir(path):
        rights &= 1 << 0 | 1 << 1 | 1 << 2 | 1 << 14
    call(445, ruleset, 1, struct.pack("=Qi", rights, fd), 0)
    os.close(fd)


def deny_metadata():
    """Yukarıdaki çağrılara EPERM döndüren seccomp süzgeci."""
    load, equal, above, give = 0x20, 0x15, 0x35, 0x06
    code = [(load, 4), (equal, 0xC000003E, "devam"), "red", (load, 0), (above, 0x40000000)]
    code += [(equal, number) for number in METADATA]
    code += [(equal, IOCTL, "devam"), "izin", (load, 24)] + [(equal, n) for n in SETFLAGS]
    end = len(code)                    # end: izin, end + 1: red
    out = b""
    for at, step in enumerate(code + [(give, 0x7FFF0000), (give, 0x00050001)]):
        yes = no = 0
        if isinstance(step, str):      # koşulsuz atlama
            step, target = (0x05, 0), end if step == "izin" else end + 1
            step = (0x05, target - at - 1)
        elif step[0] in (equal, above):
            yes = 1 if len(step) == 3 else end + 1 - at - 1
        out += struct.pack("=HBBI", step[0], yes, no, step[1])
    buffer = ctypes.create_string_buffer(out, len(out))
    program = struct.pack("@HP", len(out) // 8, ctypes.addressof(buffer))
    if libc.prctl(22, 2, program, 0, 0):   # PR_SET_SECCOMP, SECCOMP_MODE_FILTER
        raise OSError(ctypes.get_errno(), "seccomp")


try:
    if os.uname().machine != "x86_64":
        raise OSError("yalnız x86-64 desteklenir")
    if call(444, None, ctypes.c_size_t(0), 1) < 4:   # sürüm sorgusu
        raise OSError("Landlock ABI 4 gerekli")
    rules = struct.pack("=QQ", FILES, TCP)
    ruleset = call(444, rules, ctypes.c_size_t(len(rules)), 0)
    allow(ruleset, "/", READ)
    allow(ruleset, sys.argv[1], FILES)
    allow(ruleset, "/dev/null", FILES)
    if libc.prctl(38, 1, 0, 0, 0):   # PR_SET_NO_NEW_PRIVS
        raise OSError("no_new_privs")
    call(446, ruleset, 0)
    deny_metadata()
    os.execvp(sys.argv[2], sys.argv[2:])
except (OSError, IndexError) as error:
    print(f"sinirla: başlatılamadı: {error}", file=sys.stderr)
    sys.exit(126)
