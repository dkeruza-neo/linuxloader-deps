# linuxloader-deps

Prebuilt static libraries for the Linux Loader tools (SquashFS Maker), so the loader's workflow never builds them.

| Archive | Built on | Compiler | Links on |
|---|---|---|---|
| `deps-linux-x64.tar.xz` | Ubuntu 22.04 | GCC 11 | Ubuntu 22.04 and any newer distro (glibc ≥ 2.35) |
| `deps-win64-mingw.tar.xz` | Ubuntu 24.04 | MinGW-w64 GCC 13, posix threads, msvcrt | MinGW GCC ≥ 13 posix on msvcrt: Ubuntu/Debian, MSYS2 MINGW64 (not llvm-mingw) |
| `deps-win64-ucrt.tar.xz` | Arch Linux | MinGW-w64 GCC (current Arch), posix threads, UCRT | Arch/CachyOS MinGW, MSYS2 UCRT64 |

Contents, all static (license notices in `licenses/`): wxWidgets 3.4.0 (`core` + `base`; Qt 6 on Linux, MSW on Windows), SDL3 3.4.18 (Linux only), libarchive 3.8.12
(zlib, bzip2, xz, lz4 and zstd only), zstd 1.6.0, xz 5.8.5, lz4 1.11.1, zlib 1.4, bzip2 1.0.8. Every source tarball is
pinned by SHA-256 in `build.sh`.

On Linux, Qt 6 is not inside: the consumer links the system's (`qt6-base-dev`, Qt ≥ 6.2).

## Building

```bash
./build.sh linux     # on Ubuntu 22.04 -> out/deps-linux-x64.tar.xz
./build.sh windows   # on Ubuntu 24.04 -> out/deps-win64-mingw.tar.xz, on Arch -> out/deps-win64-ucrt.tar.xz
```

## Releasing

Run the **Build Dependencies** workflow by hand with a new tag (e.g. `wx3.4.0-1`). It builds both archives and
publishes them with a `SHA256SUMS` file. In the loader, set `DEPS_TAG` and the three `DEPS_SHA256` values at the top of
`src/squashfs-maker/CMakeLists.txt`.
