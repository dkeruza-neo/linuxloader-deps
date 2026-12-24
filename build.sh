#!/usr/bin/env bash
# Builds the static libraries into out/<platform>/ and packs them in two archives:
#   out/deps-<platform>.tar.xz  libarchive and codecs (+ SDL3 on Linux), what SquashFS Maker links
#   out/wx-<platform>.tar.xz    wxWidgets only, unpacked over deps-<platform> (it links that zlib)
#   ./build.sh linux     on Ubuntu 22.04 (glibc 2.35 baseline): build-essential cmake ninja-build qt6-base-dev libqt6opengl6-dev libgl-dev
#                        plus SDL3's: pkg-config libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxi-dev libxss-dev libxfixes-dev libxtst-dev
#                        libxkbcommon-dev libwayland-dev wayland-protocols libdecor-0-dev libdbus-1-dev libegl-dev
#   ./build.sh windows   on Ubuntu 24.04 (GCC 13, msvcrt, as the loader): cmake ninja-build mingw-w64
#                        or on Arch (UCRT): cmake ninja mingw-w64-gcc; the archive is named after the C runtime
set -euo pipefail
cd "$(dirname "$0")"

case "${1:-}" in
    linux)
        PLATFORM=linux-x64
        CMAKE_ARGS=()
        CC_BIN=gcc AR_BIN=ar RANLIB_BIN=ranlib BZ2_CFLAGS="-O2 -fPIC"
        ;;
    windows)
        # Ubuntu's posix-threads GCC is named -posix, Arch's is the plain name
        CC_BIN=$(command -v x86_64-w64-mingw32-gcc-posix || command -v x86_64-w64-mingw32-gcc)
        # Ubuntu's MinGW targets msvcrt, Arch's UCRT; the two C runtimes do not mix, so each has its own archive
        if printf '#include <stdio.h>\n#ifdef _UCRT\nUCRT\n#endif\n' | "$CC_BIN" -E -P - | grep -q UCRT; then
            PLATFORM=win64-ucrt
        else
            PLATFORM=win64-mingw
        fi
        CMAKE_ARGS=(-DCMAKE_TOOLCHAIN_FILE="$PWD/mingw64.cmake")
        AR_BIN=x86_64-w64-mingw32-ar RANLIB_BIN=x86_64-w64-mingw32-ranlib BZ2_CFLAGS="-O2"
        ;;
    *) echo "usage: $0 linux|windows" >&2; exit 1 ;;
esac

SRC="$PWD/src"
BUILD="$PWD/build/$PLATFORM"
PREFIX="$PWD/out/$PLATFORM"
export DEPS_PREFIX="$PREFIX"  # mingw64.cmake searches only here and in the MinGW sysroot
rm -rf "$BUILD" "$PREFIX"
mkdir -p "$SRC" "$BUILD" "$PREFIX"

# name | url | sha256 of the release tarball
SOURCES=(
    "zlib-1.4|https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz|02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584"
    "bzip2-1.0.8|https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz|ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269"
    "xz-5.8.5|https://github.com/tukaani-project/xz/releases/download/v5.8.5/xz-5.8.5.tar.xz|753b33d20371fc0765e202763ef7771000b255fcb0b73951cf8c2baa86be47d2"
    "lz4-1.11.1|https://github.com/lz4/lz4/releases/download/v1.11.1/lz4-1.11.1.tar.gz|683fed08a844ad012196381e40badf80c0bbe4962959761416d41c9e67d77ec7"
    "zstd-1.6.0|https://github.com/facebook/zstd/releases/download/v1.6.0/zstd-1.6.0.tar.gz|2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8"
    "libarchive-3.8.12|https://github.com/libarchive/libarchive/releases/download/v3.8.12/libarchive-3.8.12.tar.xz|eee4c0cd98fd69ca77fa1d8aaca8fc5ecbb93551f3f577ab4fa81cee86faa950"
    "wxWidgets-3.4.0|https://github.com/wxWidgets/wxWidgets/releases/download/v3.4.0/wxWidgets-3.4.0.tar.bz2|e23668b201f7be4379db70006e307414657a1739300c3720f5915947533031f9"
    "SDL3-3.4.18|https://github.com/libsdl-org/SDL/releases/download/release-3.4.18/SDL3-3.4.18.tar.gz|9c75cf16330322c217dedd2e0609f1124f1b54b8633e763467b4684d0f4334a3"
)
for entry in "${SOURCES[@]}"; do
    IFS='|' read -r name url sha <<< "$entry"
    file="$SRC/${url##*/}"
    [ -s "$file" ] || curl -fL --retry 3 -o "$file" "$url"
    echo "$sha  $file" | sha256sum -c --quiet -
    [ -d "$SRC/$name" ] || tar -xf "$file" -C "$SRC"
done

cmake_lib() {  # <source dir> <cmake args...>
    local dir="$1"; shift
    cmake -S "$SRC/$dir" -B "$BUILD/$dir" -G Ninja "${CMAKE_ARGS[@]}" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_PREFIX_PATH="$PREFIX" \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_SHARED_LIBS=OFF "$@"
    cmake --build "$BUILD/$dir"
    cmake --install "$BUILD/$dir"
}

cmake_lib zlib-1.4 -DZLIB_BUILD_SHARED=OFF -DZLIB_BUILD_STATIC=ON -DZLIB_BUILD_TESTING=OFF
# zlib 1.4 names its MinGW static library libzs.a, which FindZLIB does not know: libarchive and wx would go without
[ -f "$PREFIX/lib/libzs.a" ] && cp "$PREFIX/lib/libzs.a" "$PREFIX/lib/libz.a"

# bzip2 1.0.8 has no CMake build
cp -r "$SRC/bzip2-1.0.8" "$BUILD/bzip2"
make -C "$BUILD/bzip2" -j"$(nproc)" CC="$CC_BIN" AR="$AR_BIN" RANLIB="$RANLIB_BIN" CFLAGS="$BZ2_CFLAGS -D_FILE_OFFSET_BITS=64" libbz2.a
mkdir -p "$PREFIX/lib" "$PREFIX/include"
cp "$BUILD/bzip2/libbz2.a" "$PREFIX/lib/"
cp "$BUILD/bzip2/bzlib.h" "$PREFIX/include/"

cmake_lib xz-5.8.5 -DBUILD_TESTING=OFF -DXZ_NLS=OFF -DXZ_DOC=OFF -DXZ_TOOL_XZ=OFF -DXZ_TOOL_XZDEC=OFF \
    -DXZ_TOOL_LZMADEC=OFF -DXZ_TOOL_LZMAINFO=OFF -DXZ_TOOL_SCRIPTS=OFF
cmake_lib lz4-1.11.1/build/cmake -DBUILD_STATIC_LIBS=ON -DLZ4_BUILD_CLI=OFF -DLZ4_BUILD_LEGACY_LZ4C=OFF
cmake_lib zstd-1.6.0 -DZSTD_BUILD_STATIC=ON -DZSTD_BUILD_SHARED=OFF -DZSTD_BUILD_PROGRAMS=OFF -DZSTD_BUILD_TESTS=OFF

# Only the codecs above; no crypto, XML, ACL, iconv or regex (bsdtar's -s only), so nothing else from the build machine leaks in
cmake_lib libarchive-3.8.12 -DENABLE_TEST=OFF -DENABLE_TAR=OFF -DENABLE_CPIO=OFF -DENABLE_CAT=OFF -DENABLE_UNZIP=OFF \
    -DENABLE_ZLIB=ON -DENABLE_BZip2=ON -DENABLE_LZMA=ON -DENABLE_LZ4=ON -DENABLE_ZSTD=ON -DENABLE_LZO=OFF \
    -DENABLE_OPENSSL=OFF -DENABLE_MBEDTLS=OFF -DENABLE_NETTLE=OFF -DENABLE_LIBB2=OFF -DENABLE_MD=OFF \
    -DENABLE_LIBXML2=OFF -DENABLE_EXPAT=OFF -DENABLE_BSDXML=OFF -DENABLE_WIN32_XMLLITE=OFF \
    -DPOSIX_REGEX_LIB=NONE -DENABLE_PCREPOSIX=OFF -DENABLE_PCRE2POSIX=OFF -DENABLE_LIBGCC=OFF \
    -DENABLE_ACL=OFF -DENABLE_XATTR=OFF -DENABLE_ICONV=OFF -DENABLE_WERROR=OFF

# SDL3 for the ImGui SquashFS Maker on Linux (Windows links the loader's libs/win64). X11, Wayland and D-Bus
# (file dialogs) are loaded at run time: their headers are needed here, nothing of theirs is linked
if [ "$PLATFORM" = linux-x64 ]; then
    cmake_lib SDL3-3.4.18 -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF
fi

# core + base only; png/regex/expat/nanosvg are wx's own copies, zlib is ours (one zlib in the final link)
cmake_lib wxWidgets-3.4.0 -DwxBUILD_SHARED=OFF -DwxBUILD_SAMPLES=OFF -DwxBUILD_TESTS=OFF -DwxBUILD_DEMOS=OFF \
    -DwxBUILD_TOOLKIT="$([ "$PLATFORM" = linux-x64 ] && echo qt || echo msw)" \
    -DwxUSE_ZLIB=sys -DwxUSE_LIBPNG=builtin -DwxUSE_REGEX=builtin -DwxUSE_EXPAT=builtin \
    -DwxUSE_LIBJPEG=OFF -DwxUSE_LIBTIFF=OFF -DwxUSE_LIBWEBP=OFF -DwxUSE_LIBLZMA=OFF -DwxUSE_LIBMSPACK=OFF \
    -DwxUSE_LIBSDL=OFF -DwxUSE_LIBNOTIFY=OFF -DwxUSE_SECRETSTORE=OFF -DwxUSE_LIBGNOMEVFS=OFF \
    -DwxUSE_MEDIACTRL=OFF -DwxUSE_GSTREAMER=OFF -DwxUSE_SOUND=OFF -DwxUSE_OPENGL=OFF -DwxUSE_WEBVIEW=OFF \
    -DwxUSE_WEBREQUEST=OFF -DwxUSE_WEBREQUEST_CURL=OFF -DwxUSE_DETECT_SM=OFF -DwxUSE_SPELLCHECK=OFF \
    -DwxUSE_AUI=OFF -DwxUSE_HTML=OFF -DwxUSE_WXHTML_HELP=OFF -DwxUSE_RICHTEXT=OFF -DwxUSE_STC=OFF \
    -DwxUSE_XRC=OFF -DwxUSE_PROPGRID=OFF -DwxUSE_RIBBON=OFF -DwxUSE_XML=OFF

rm -rf "$PREFIX/bin" "$PREFIX/share/doc" "$PREFIX/share/man" "$PREFIX/share/locale" "$PREFIX/lib/pkgconfig"
# Binary redistribution must carry each library's copyright notice
mkdir -p "$PREFIX/licenses"
cp "$SRC/zlib-1.4/LICENSE" "$PREFIX/licenses/zlib.txt"
cp "$SRC/bzip2-1.0.8/LICENSE" "$PREFIX/licenses/bzip2.txt"
cat "$SRC/xz-5.8.5/COPYING" "$SRC/xz-5.8.5/COPYING.0BSD" > "$PREFIX/licenses/xz.txt"
cp "$SRC/lz4-1.11.1/lib/LICENSE" "$PREFIX/licenses/lz4.txt"
cp "$SRC/zstd-1.6.0/LICENSE" "$PREFIX/licenses/zstd.txt"
cp "$SRC/libarchive-3.8.12/COPYING" "$PREFIX/licenses/libarchive.txt"
cp "$SRC/wxWidgets-3.4.0/docs/licence.txt" "$PREFIX/licenses/wxWidgets.txt"
[ "$PLATFORM" = linux-x64 ] && cp "$SRC/SDL3-3.4.18/LICENSE.txt" "$PREFIX/licenses/SDL3.txt"
# CMake exports record absolute paths: our own prefix (wx -> zlib) becomes the file's relocatable
# _IMPORT_PREFIX, and the build machine's system libraries (Qt, X11, libc) plain names for any distro's linker
{ grep -rlE "$PREFIX|/usr/lib/x86_64-linux-gnu/lib[^/\";]+\.so" "$PREFIX/lib/cmake" || true; } | while read -r f; do
    sed -i -E -e "s#$PREFIX#\${_IMPORT_PREFIX}#g" \
        -e 's#/usr/lib/x86_64-linux-gnu/lib([A-Za-z0-9_.+-]+)\.so#\1#g' "$f"
done

# wxWidgets' own install manifest splits it from the rest; files removed above are skipped
WX_FILES="$BUILD/wx-files.txt"
{ cat "$BUILD/wxWidgets-3.4.0/install_manifest.txt"; echo; echo "$PREFIX/licenses/wxWidgets.txt"; } \
    | while read -r f; do [ -n "$f" ] && [ -e "$f" ] && echo "$PLATFORM/${f#"$PREFIX"/}"; done > "$WX_FILES"
{ cat "$WX_FILES"; printf '%s\n' "$PLATFORM/include/wx-3.4" "$PLATFORM/lib/wx" "$PLATFORM/lib/cmake/wxWidgets-3.4"; } > "$BUILD/wx-exclude.txt"
tar -C out -cJf "out/deps-$PLATFORM.tar.xz" --exclude-from="$BUILD/wx-exclude.txt" "$PLATFORM"
tar -C out -cJf "out/wx-$PLATFORM.tar.xz" -T "$WX_FILES"
(cd out && sha256sum "deps-$PLATFORM.tar.xz" "wx-$PLATFORM.tar.xz")
