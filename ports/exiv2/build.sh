#!/usr/bin/env bash
# Exiv2 0.28.7, the library that reads and writes the metadata of pictures (Exif, IPTC, XMP), as a static library
# for gexiv2, through which GIMP keeps a picture's metadata. Unpatched. Licence: GPL-2.0-or-later (COPYING).
# .cache/ports/dev-threads; nothing in the image but its licence (GIMP's doc/).
#
# A cross build by its own CMake, with gimp-cc and gimp-c++ (this component's ports/gimp: threads, C++ exceptions
# as WebAssembly's). With XMP (its own copy of Adobe's XMP toolkit, over Expat: the base's recipe `expat`), PNG
# (zlib) and the ISO base media formats; without its command, samples and tests, translations, video, the
# reading of pictures over a network (curl), Brotli and inih (its configuration file of lens names).
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
gimp_port="$(port gimp)"
"$(port expat)/build.sh"
up_to_date exiv2 "$repo/.cache/sysroot-threads/.built-from" "$ports/.expat.built" "$gimp_port/gimp-cc" && [ -f "$dev/lib/libexiv2.a" ] && exit 0
command -v cmake >/dev/null && command -v ninja >/dev/null || { echo "port: exiv2: needs cmake and ninja (scripts/setup-dev.sh installs them)" >&2; exit 1; }

version=0.28.7
file="$(fetch_file "https://github.com/Exiv2/exiv2/archive/refs/tags/v$version.tar.gz" 5e292b02614dbc0cee40fe1116db2f42f63ef6b2ba430c77b614e17b8d61a638)" || exit 1
src="$ports/exiv2-$version"
rm -rf "$src" && mkdir -p "$src"
tar -xf "$file" -C "$src" --strip-components=1
cd "$src"
cat > ossys.cmake <<EOT
# Written by components/ossys-graphics/ports/exiv2/build.sh: OSSys as CMake's target.
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR wasm32)
set(CMAKE_C_COMPILER "$gimp_port/gimp-cc")
set(CMAKE_CXX_COMPILER "$gimp_port/gimp-c++")
set(CMAKE_AR "$AR")
set(CMAKE_RANLIB "$RANLIB")
set(CMAKE_FIND_ROOT_PATH "$dev")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOT
# (Every C++ file is given the standard headers that other standard headers bring in with libstdc++ but not with
# libc++.)
OSSYS_CC_NOPOLL=1 quietly configure.log cmake -S . -B _ossys -G Ninja -DCMAKE_TOOLCHAIN_FILE="$PWD/ossys.cmake" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="-w" -DCMAKE_CXX_FLAGS="-w -include ctime -include cstdlib -include cstring -include cmath" -DCMAKE_INSTALL_PREFIX="$dev" -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF \
  -DEXIV2_ENABLE_XMP=ON -DEXIV2_ENABLE_PNG=ON -DEXIV2_ENABLE_BMFF=ON -DEXIV2_ENABLE_NLS=OFF -DEXIV2_ENABLE_WEBREADY=OFF -DEXIV2_ENABLE_CURL=OFF \
  -DEXIV2_ENABLE_BROTLI=OFF -DEXIV2_ENABLE_INIH=OFF -DEXIV2_ENABLE_VIDEO=OFF -DEXIV2_BUILD_SAMPLES=OFF -DEXIV2_BUILD_EXIV2_COMMAND=OFF \
  -DEXIV2_BUILD_UNIT_TESTS=OFF -DBUILD_WITH_STACK_PROTECTOR=OFF
quietly build.log nice ninja -C _ossys -j "${EXIV2_JOBS:-8}"
quietly install.log cmake --install _ossys
[ -f "$dev/lib/libexiv2.a" ] && [ -f "$dev/lib/pkgconfig/exiv2.pc" ] || { echo "port: exiv2: was not installed" >&2; exit 1; }
mark_built exiv2
echo "port: exiv2 $version (threads) -> $(( $(stat -c %s "$dev/lib/libexiv2.a") / 1024 )) KiB"
