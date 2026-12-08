"""Exercise crc32 and both newline converters through multicall dispatch and installed links."""
import os
import random
import resource
import signal
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path


binary, links = sys.argv[1:]


def check(args, data, expected, status=0):
    proc = subprocess.run(args, input=data, capture_output=True, timeout=10)
    assert proc.returncode == status, (args, proc.returncode, proc.stderr)
    assert proc.stdout == expected, (args, len(data), len(proc.stdout), len(expected))
    if status:
        assert proc.stderr, args


def limit_output():
    signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
    resource.setrlimit(resource.RLIMIT_FSIZE, (128, 128))


def main():
    crc = [binary, "crc32"]
    unix = os.path.join(links, "dos2unix")
    dos = os.path.join(links, "unix2dos")
    check([os.path.join(links, "crc32")], b"123456789", b"cbf43926\n")
    rng = random.Random(41)
    samples = [b"", b"\r", b"\r\r\n\n\r\x00\xff", bytes(range(256)), b"\n" * 131073]
    for size in (65534, 65535, 65536, 65537, 131071):
        samples.extend((b"a" * size + b"\r\n\r", rng.randbytes(size)))
    for data in samples:
        check(crc, data, f"{zlib.crc32(data):08x}\n".encode())
        check([unix], data, data.replace(b"\r\n", b"\n"))
        # Preserve an existing CRLF and add CR before each remaining LF.
        expected = bytearray()
        for i, ch in enumerate(data):
            if ch == 10 and (i == 0 or data[i-1] != 13):
                expected.append(13)
            expected.append(ch)
        check([dos], data, expected)
    check([binary, "dos2unix", "-d", "-"], b"x\ny\r\n", b"x\r\ny\r\n")
    check([binary, "unix2dos", "-u"], b"x\r\ny\r", b"x\ny\r")
    check([unix, "-du"], b"", b"", 1)
    check([dos, "-x"], b"", b"", 1)
    with tempfile.TemporaryDirectory() as tmp:
        old = os.getcwd()
        os.chdir(tmp)
        try:
            Path("alpha").write_bytes(b"123456789")
            Path("-beta").touch()
            check(crc + ["alpha"], b"", b"cbf43926 alpha\n")
            check(crc + ["--", "missing", "alpha", "-beta", "-", "-"], b"123456789",
                  b"cbf43926 alpha\n00000000 -beta\ncbf43926 -\n00000000 -\n", 1)
            check(crc + ["."], b"", b"", 1)
            Path("alpha").write_bytes(b"one\r\ntwo\r")
            Path("-beta").write_bytes(b"three\r\n\x00")
            Path("link").symlink_to("alpha")
            os.chmod("alpha", 0o640)
            before = os.stat("alpha")
            check([unix, "--", "missing", "link", "-beta", "-"], b"\r\n", b"\n", 1)
            assert Path("link").is_symlink()
            assert Path("alpha").read_bytes() == b"one\ntwo\r"
            assert Path("-beta").read_bytes() == b"three\n\x00"
            after = os.stat("alpha")
            assert (before.st_mode, before.st_uid, before.st_gid) == (after.st_mode, after.st_uid, after.st_gid)
            check([dos, "link"], b"", b"")
            assert Path("alpha").read_bytes() == b"one\r\ntwo\r"
            os.mkfifo("fifo")
            check([unix, ".", "fifo"], b"", b"", 1)
            original = b"data\n" * 200
            Path("alpha").write_bytes(original)
            failed = subprocess.run([dos, "alpha"], capture_output=True, preexec_fn=limit_output)
            assert failed.returncode == 1 and failed.stderr and Path("alpha").read_bytes() == original
            assert sorted(os.listdir()) == ["-beta", "alpha", "fifo", "link"]
        finally:
            os.chdir(old)
    with open("/dev/full", "wb") as full:
        for cmd in (crc, [unix], [dos]):
            failed = subprocess.run(cmd, input=b"data\n", stdout=full, stderr=subprocess.PIPE)
            assert failed.returncode == 1 and failed.stderr, cmd
    print("crc32, dos2unix and unix2dos stream and file cases passed")


if __name__ == "__main__":
    main()
