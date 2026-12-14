# Multicall performance on Linux x86-64

On December 14, 2026, the Nebox shell completed a 2,000-iteration counter in 2.344 ms on one i7-9700K core. Dash took 3.239 ms and GNU Bash took 7.388 ms. All eleven shells printed the same result. The separate 19-workload comparison covers GNU utilities, Nebox, BusyBox, Toybox and RustBox. [Shell samples](https://nelua.tech/shootouts/#nsh-counter) · [Utility workloads and samples](https://nelua.tech/nebox/#multicall)

Run the five-way comparison on Linux with all four toolbox executables available. Choose an available CPU and install GNU coreutils, grep, sed, findutils, gzip and Bash.

```sh
python3 tools/compare_multicall.py --nebox ./build/nebox --busybox /path/to/busybox \
  --toybox /path/to/toybox --rustbox /path/to/rustbox --gnu --cpu 0 --rounds 20 > results.json
```

## December 7

Nebox added `crc32`, `dos2unix` and `unix2dos`. In the December 7, 2026 run, all three matched the reference output and ran faster than the BusyBox and Toybox versions. RustBox did not provide these commands. That build covered 155 of the 524 names in the combined BusyBox and Toybox catalogs. The December 14 build adds `mountpoint` and covers 156. [Applet coverage](APPLET-COVERAGE.md)

On 131,072 log records, choosing the third field with `cut` went from 31.71 ms to 7.88 ms. Replacing the literal `node-` with `host-` using `sed` went from 155.43 ms to 23.98 ms. The benchmark ran the preceding Nebox build alongside the new one. [Tested source](https://github.com/Spaceghost/nebox/commit/82a5f423307dc4d3c47e9accc18e7ef2fdea2874) · [Previous source](https://github.com/Spaceghost/nebox/commit/cb5d7f513f26f048689328e707acba200a047dc8)

## Applets in the tested binaries

| Binary | Executable names listed | Names also listed by Nebox |
|---|---:|---:|
| Nebox | 145 | 145 |
| BusyBox | 408 | 129 |
| Toybox | 244 | 119 |
| RustBox | 80 | 49 |

These counts use each binary's applet listing. The upstream catalog also includes optional applets and shell builtins. [Full catalog](APPLET-COVERAGE.md)

## Median elapsed time in milliseconds

Smaller values are faster. Each column uses the same input and output destination. An unavailable applet is excluded from head-to-head counts.

| Workload | Nebox | Previous Nebox | BusyBox | Toybox | RustBox |
|---|---:|---:|---:|---:|---:|
| `true` | 0.21 | 0.21 | 0.32 | 0.45 | 0.24 |
| `cat` | 13.27 | 13.31 | 13.18 | 21.35 | 13.48 |
| `wc -l` | 5.78 | 5.85 | 22.97 | 28.63 | 8.32 |
| `wc` | 11.19 | 21.35 | 22.64 | 28.28 | 25.12 |
| `grep -F` | 1.84 | 1.77 | 38.18 | 21.64 | 17.07 |
| `grep -F -c` | 1.79 | 1.77 | 38.87 | 19.75 | 15.60 |
| `sed substitution` | 23.98 | 155.43 | 81.27 | 126.74 | 181.64 |
| `cut field` | 7.88 | 31.71 | 52.27 | 25.13 | 137.32 |
| `sort` | 64.37 | 66.15 | 116.32 | 189.88 | 195.64 |
| `tr` | 7.45 | 7.45 | 16.44 | 8.94 | 530.10 |
| `tail -n 20` | 0.32 | 0.28 | 3.63 | 0.54 | 21.88 |
| `find` | 1.30 | 1.23 | 1.96 | 2.63 | 3.14 |
| `gzip encode` | 97.24 | 112.31 | 235.73 | 157.39 | 199.23 |
| `gzip decode` | 36.02 | 36.84 | 47.91 | 22.37 | 38.09 |
| `shell loop` | 9.41 | 9.17 | 3.12 | 22.71 | 26.96 |
| `shell pipeline` | 4.23 | 4.50 | 41.07 | 33.45 | 25.87 |
| `crc32` | 33.45 | Unavailable | 99.73 | 87.45 | Unavailable |
| `dos2unix` | 10.34 | Unavailable | 37.46 | 21.80 | Unavailable |
| `unix2dos` | 10.65 | Unavailable | 37.09 | 21.15 | Unavailable |

Nebox had the lower median on 17 of 19 workloads against BusyBox, 18 of 19 against Toybox, and all 16 shared workloads against RustBox. BusyBox completed the shell loop in 3.12 ms to Nebox's 9.41 ms. It also edged ahead on the 32 MiB `cat` copy by 0.09 ms, with overlapping interquartile ranges.

Toybox with zlib decoded gzip in 22.37 ms to Nebox's 36.02 ms. A separate 20-round check of upstream-default Toybox's built-in `gunzip` measured 63.98 ms to Nebox's 35.45 ms. On the encode workload Nebox produced 1,393,066 bytes, BusyBox 1,378,464, Toybox 1,376,934 and RustBox 1,372,843. All four decoded to identical input bytes.

## Conditions

- All binaries were static Linux x86-64 builds. Nebox used its standalone Nelua and Zig release configuration. BusyBox used 1.38.0 defconfig with static linking. Toybox used 0.8.15 defconfig with `GZIP`, `TR`, `SH` and `TOYBOX_LIBZ` enabled so all 19 workloads could run. Both C projects used GCC 14.2. RustBox used its default Cargo release configuration on musl. [BusyBox release](https://busybox.net/downloads/busybox-1.38.0.tar.bz2) · [Toybox source](https://github.com/landley/toybox/tree/a57b091d05ec366dcd4dd737784c03761cb6a4b1) · [RustBox source](https://github.com/evaitl/rustbox/tree/96246479e9756ef7dbe0a00557c6f9e731ca2582)
- The runner pinned each binary to one core of an Intel Core i7-9700K, used the C locale, warmed each workload twice, and rotated binary order for 20 measured rounds. The project conformance suite ran on separate cores of the same machine. Each shell could find only its own applet links.
- The text fixture is 7,865,672 bytes. The binary copy and CRC fixture is 32 MiB. The runner validates exit status and output against GNU tools or Python before timing. It compares decompressed contents for gzip, sorts paths for `find`, and ignores column padding for `wc`. Timed output goes to a Linux memory-backed file and its length is checked after each sample. The startup row averages 64 fresh processes per sample. [Repeat the comparison](../tools/compare_multicall.py)
