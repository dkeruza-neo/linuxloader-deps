# linuxloader-deps

Prebuilt static libraries for the Linux Loader tools (SquashFS Maker), so the loader's workflow never builds them.

Each platform has two archives with the same top folder (`linux-x64/`, `win64-mingw/`, `win64-ucrt/`):

- `deps-<platform>.tar.xz`: libarchive 3.8.12 (zlib, bzip2, xz, lz4 and zstd only), zstd 1.6.0, xz 5.8.5, lz4 1.11.1,
  zlib 1.4, bzip2 1.0.8, and on Linux SDL3 3.4.18. This is what SquashFS Maker pulls.
- `wx-<platform>.tar.xz`: wxWidgets 3.4.0 only (`core` + `base`; Qt 6 on Linux, MSW on Windows). It links the zlib
  from `deps-`, so unpack it over the `deps-` archive of the same platform.

| Platform | Built on | Compiler | Links on |
|---|---|---|---|
| `linux-x64` | Ubuntu 22.04 | GCC 11 | Ubuntu 22.04 and any newer distro (glibc ≥ 2.35) |
| `win64-mingw` | Ubuntu 24.04 | MinGW-w64 GCC 13, posix threads, msvcrt | MinGW GCC ≥ 13 posix on msvcrt: Ubuntu/Debian, MSYS2 MINGW64 (not llvm-mingw) |
| `win64-ucrt` | Arch Linux | MinGW-w64 GCC (current Arch), posix threads, UCRT | Arch/CachyOS MinGW, MSYS2 UCRT64 |

All static, license notices in `licenses/`; every source tarball is pinned by SHA-256 in `build.sh`. On Linux, Qt 6
is not inside `wx-linux-x64`: its consumer links the system's (`qt6-base-dev`, Qt ≥ 6.2).

## Building

```bash
./build.sh linux     # on Ubuntu 22.04 -> out/{deps,wx}-linux-x64.tar.xz
./build.sh windows   # on Ubuntu 24.04 -> out/{deps,wx}-win64-mingw.tar.xz, on Arch -> out/{deps,wx}-win64-ucrt.tar.xz
```

## Releasing

Run the **Build Dependencies** workflow by hand with a new tag (e.g. `wx3.4.0-1`). It builds all six archives and
publishes them with a `SHA256SUMS` file. In the loader, set `DEPS_TAG` and the three `DEPS_SHA256` values at the top of
`src/squashfs-maker/CMakeLists.txt`.
