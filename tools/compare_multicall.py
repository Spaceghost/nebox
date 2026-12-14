#!/usr/bin/env python3
"""Benchmark multicall binaries on Linux. Run with --help for paths and options."""
import argparse
import gzip
import hashlib
import json
import os
import platform
import random
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
import zlib
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Case:
    name: str
    argv: tuple
    stdin: str = os.devnull
    compare: str = "bytes"
    batch: int = 1
    needs: tuple = ()


CASES = [
    Case("true", ("true",), batch=64),
    Case("cat", ("cat", "blob")),
    Case("wc -l", ("wc", "-l", "records"), compare="fields"),
    Case("wc", ("wc", "records"), compare="fields"),
    Case("grep -F", ("grep", "-F", "ALERT", "records")),
    Case("grep -F -c", ("grep", "-F", "-c", "ALERT", "records")),
    Case("sed substitution", ("sed", "s/node-/host-/", "records")),
    Case("cut field", ("cut", "-d", "|", "-f", "3", "records")),
    Case("sort", ("sort", "records")),
    Case("tr", ("tr", "a-z", "A-Z"), "records"),
    Case("tail -n 20", ("tail", "-n", "20", "records")),
    Case("find", ("find", "tree", "-type", "f", "-name", "*.txt"), compare="paths"),
    Case("gzip encode", ("gzip", "-c", "records"), compare="gunzip"),
    Case("gzip decode", ("gzip", "-dc", "records.gz")),
    Case("shell loop", ("sh", "-c", 'i=0; while [ "$i" -lt 2000 ]; do i=$((i+1)); done; echo "$i"')),
    Case("shell pipeline", ("sh", "-c", "grep -F ALERT records | cut -d '|' -f 3 | sort -u"),
         needs=("grep", "cut", "sort")),
    Case("crc32", ("crc32",), "blob"),
    Case("dos2unix", ("dos2unix",), "records.crlf"),
    Case("unix2dos", ("unix2dos",), "records"),
]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def fixtures():
    with open("records", "wb") as dest:
        for i in range(131072):
            k = (i * 49999 + 11) % 131072
            level = "ALERT" if k % 97 == 0 else "INFO"
            dest.write(f"{k:06}|{level}|node-{k % 251:03}|service {k % 37:02} completed request id {k:06}\n".encode())
    records = Path("records").read_bytes()
    Path("records.crlf").write_bytes(records.replace(b"\n", b"\r\n"))
    Path("records.gz").write_bytes(gzip.compress(records, compresslevel=6, mtime=0))
    block = random.Random(436).randbytes(1 << 20)
    with open("blob", "wb") as dest:
        for _ in range(32):
            dest.write(block)
    for i in range(32):
        folder = Path("tree", f"group{i:02}")
        folder.mkdir(parents=True)
        for j in range(32):
            (folder / f"item{j:02}.{'bin' if j % 2 else 'txt'}").touch()
    return {f: {"bytes": Path(f).stat().st_size, "sha256": digest(Path(f).read_bytes())}
            for f in ("records", "records.crlf", "records.gz", "blob")}


def canonical(output, mode):
    if mode == "gunzip":
        output = gzip.decompress(output)
    elif mode == "fields":
        output = b" ".join(output.split())
    elif mode == "paths":
        output = b"\n".join(sorted(output.splitlines()))
    return digest(output)


def reference(case, env):
    if case.name == "crc32":
        return digest(f"{zlib.crc32(Path('blob').read_bytes()):08x}\n".encode())
    if case.name in ("dos2unix", "unix2dos"):
        return digest(Path("records" if case.name == "dos2unix" else "records.crlf").read_bytes())
    with open(case.stdin, "rb") as source:
        data = subprocess.check_output(case.argv, stdin=source, env=env, timeout=60)
    return canonical(data, case.compare)


def prepare_gnu(env):
    families = {app: "GNU coreutils" for app in ("true", "cat", "wc", "cut", "sort", "tr", "tail")}
    families.update(grep="GNU grep", sed="GNU sed", find="GNU findutils", sh="GNU bash", gzip="gzip ")
    links = Path("links", "gnu").resolve()
    links.mkdir(parents=True)
    tools = {}
    for app, family in families.items():
        path = shutil.which("bash" if app == "sh" else app, path=env["PATH"])
        if not path:
            continue
        version = subprocess.run([path, "--version"], capture_output=True, text=True, env=env, timeout=5)
        lines = version.stdout.splitlines()
        if version.returncode or not lines or family not in lines[0]:
            continue
        if app == "gzip" and "Free Software Foundation" not in version.stdout:
            continue
        (links / app).symlink_to(path)
        tools[app] = dict(program=Path(path).name, version=lines[0], sha256=digest(Path(path).read_bytes()))
    return dict(tools=tools, applets=sorted(tools)), dict(env, PATH=str(links))


def command(binary, argv, env):
    if binary is not None:
        return [binary, *argv]
    program = os.path.join(env["PATH"], argv[0])
    options = ["--posix"] if argv[0] == "sh" else []
    return [program, *options, *argv[1:]]


def prepare(name, binary, env):
    if name == "gnu":
        return prepare_gnu(env)
    listing = "--long" if name == "toybox" else "--list"
    output = subprocess.check_output([binary, listing], env=env, text=True)
    names = sorted({Path(x).name for x in output.split()})
    links = Path("links", name).resolve()
    links.mkdir(parents=True)
    for applet in names:
        (links / applet).symlink_to(binary)
    return dict(path=binary, bytes=os.stat(binary).st_size, sha256=digest(Path(binary).read_bytes()),
                applets=names), dict(env, PATH=str(links))


def validate(binary, case, env, names, expected):
    argv = case.argv
    if case.name == "gzip decode" and "gzip" not in names and "gunzip" in names:
        argv = ("gunzip", "-c", "records.gz")
    missing = [app for app in (argv[0], *case.needs) if app not in names]
    if missing:
        return {"state": "unavailable", "missing": missing}
    with open(case.stdin, "rb") as source:
        try:
            proc = subprocess.run(command(binary, argv, env), stdin=source, capture_output=True, env=env, timeout=60)
        except subprocess.TimeoutExpired:
            return {"state": "timeout", "argv": argv}
    result = {"status": proc.returncode, "output_bytes": len(proc.stdout), "argv": argv}
    try:
        result["signature"] = canonical(proc.stdout, case.compare)
    except (OSError, EOFError, zlib.error):
        result["signature"] = None
    result["state"] = "matched" if proc.returncode == 0 and result["signature"] == expected else "mismatch"
    if proc.stderr:
        result["stderr"] = proc.stderr[:400].decode(errors="replace")
    return result


def sample(binary, case, env, out, err, outcome):
    args = command(binary, outcome["argv"], env)
    out.seek(0)
    out.truncate()
    actions = [(os.POSIX_SPAWN_OPEN, 0, case.stdin, os.O_RDONLY, 0),
               (os.POSIX_SPAWN_DUP2, out.fileno(), 1), (os.POSIX_SPAWN_DUP2, err.fileno(), 2)]
    start = time.perf_counter_ns()
    for _ in range(case.batch):
        pid = os.posix_spawn(args[0], args, env, file_actions=actions)
        if os.waitpid(pid, 0)[1]:
            raise RuntimeError(f"{args[0]} failed during {case.name}")
    elapsed = (time.perf_counter_ns() - start) / 1e6 / case.batch
    if os.fstat(out.fileno()).st_size != outcome["output_bytes"] * case.batch:
        raise RuntimeError(f"{args[0]} changed output length during {case.name}")
    return elapsed


def run(binaries, cases, rounds, cpu):
    os.sched_setaffinity(0, {cpu})
    env = {"LC_ALL": "C", "TZ": "UTC", "PATH": os.defpath}
    result = dict(cpu=cpu, kernel=platform.release(), rounds=rounds, warmups=2,
                  units="wall-clock milliseconds per process", fixtures=fixtures(), binaries={}, cases={})
    envs, orders = {}, {}
    rng = random.Random(2791)
    for name, binary in binaries.items():
        result["binaries"][name], envs[name] = prepare(name, binary, env)
    for case in cases:
        expected = reference(case, env)
        outcomes = {name: validate(path, case, envs[name], result["binaries"][name]["applets"], expected)
                    for name, path in binaries.items()}
        order = [name for name, entry in outcomes.items() if entry["state"] == "matched"]
        rng.shuffle(order)
        orders[case.name] = order
        result["cases"][case.name] = dict(argv=case.argv, stdin=case.stdin, batch=case.batch,
                                          reference_sha256=expected, outcomes=outcomes,
                                          samples_ms={name: [] for name in order})
    with os.fdopen(os.memfd_create("multicall-stdout"), "wb") as out, open(os.devnull, "wb") as err:
        for i in range(-2, rounds):
            rng.shuffle(cases)
            for case in cases:
                entry = result["cases"][case.name]
                order = orders[case.name]
                if not order:
                    continue
                offset = i % len(order)
                for name in order[offset:] + order[:offset]:
                    ms = sample(binaries[name], case, envs[name], out, err, entry["outcomes"][name])
                    if i >= 0:
                        entry["samples_ms"][name].append(ms)
            print(f"Finished {'warmup' if i < 0 else 'round'} {i+3 if i < 0 else i+1}", file=sys.stderr, flush=True)
    for entry in result["cases"].values():
        entry["median_ms"] = {name: statistics.median(times) for name, times in entry["samples_ms"].items()}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("nebox", "busybox", "toybox", "rustbox", "baseline"):
        parser.add_argument("--" + name, type=Path, required=name == "nebox",
                            help="path to binary" if name != "baseline" else "path to an older nebox binary")
    parser.add_argument("--gnu", action="store_true", help="also time the system GNU utilities and GNU Bash in POSIX mode")
    parser.add_argument("--rounds", type=int, default=20)
    parser.add_argument("--cpu", type=int, default=min(os.sched_getaffinity(0)))
    parser.add_argument("--only", action="append", choices=[case.name for case in CASES])
    args = parser.parse_args()
    if args.rounds < 1:
        parser.error("--rounds must be positive")
    binaries = {name: str(path.resolve()) for name in ("nebox", "busybox", "toybox", "rustbox", "baseline")
                if (path := getattr(args, name))}
    if args.gnu:
        binaries["gnu"] = None
    cases = [c for c in CASES if not args.only or c.name in args.only]
    initial = os.getcwd()
    with tempfile.TemporaryDirectory(prefix="multicall-bench-") as tmp:
        os.chdir(tmp)
        try:
            results = run(binaries, cases, args.rounds, args.cpu)
        finally:
            os.chdir(initial)
    print(json.dumps(results, indent=2))
    return int(any(e["outcomes"]["nebox"]["state"] != "matched" for e in results["cases"].values()))


if __name__ == "__main__":
    sys.exit(main())
