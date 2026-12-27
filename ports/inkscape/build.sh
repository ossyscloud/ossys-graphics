#!/usr/bin/env bash
# Inkscape 1.4.4, the vector drawing program (SVG), as the application /apps/Graphics/!Inkscape: the program and its
# data are staged under .cache/ports/out/apps/Graphics/!Inkscape, which `pnpm image` packs beside
# components/ossys-graphics/apps/Graphics/!Inkscape (its !Boot, !Run and !Info); and /usr/bin/inkscape, a script
# that runs the same program for the command line (`inkscape --export-type=png -o out.png drawing.svg`).
#
# Inkscape is GPL-2.0-or-later in the main; as built here, linked with GSL (GPL-3.0-or-later), the program is
# GPL-3.0-or-later as a whole. A separate program built from its own sources and shipped with its licence and a
# note of the source (doc/, with this recipe, its files and the changes as a patch); nothing of it is linked into or
# copied into OSSys's code. In short:
#
#   - a cross build by Inkscape's own CMake and the build machine's ninja, as a Linux program for a wasm32 CPU, with
#     a toolchain file written here; the compilers are ink-cc and ink-c++ (beside this file, which say what they do):
#     threads, C++ exceptions and setjmp as WebAssembly's exceptions, no Asyncify, --fpcast-emu at the link, as every
#     GTK program here;
#   - one static program on components/ossys-lgpl's GTK 3 stack through its C++ bindings (gtkmm 3 and what is under
#     it: that component's recipe `gtkmm`), with gspell and GtkSourceView 4, libxml2, libxslt and Boost's headers
#     (components/ossys-gtk-apps' recipes `libxslt` and `boost`), double-conversion and Little CMS 2 (the base's),
#     GSL and Potrace (this component's), and Inkscape's own bundled lib2geom, libcroco, adaptagrams, libuemf,
#     libdepixelize and autotrace;
#   - no collector: the Boehm collector Inkscape allocates its XML tree from has no port here, so it is linked with
#     this component's stand-in (../nogc), which allocates and never collects, as Inkscape's own _INKSCAPE_GC=disable
#     does (ADR 0152; !Run and /usr/bin/inkscape set that too);
#   - left out, each for a library that is not ported or a tool the build machine would need: PDF import (poppler),
#     CorelDRAW, Visio and WordPerfect import (libcdr, libvisio, libwpg), ImageMagick, readline (the --shell's line
#     editing), JPEG's own reading of a picture's resolution, OpenMP (the filters render on one thread), translations
#     (WITH_NLS: English only), the man pages, Inkview, the tutorials and example drawings, and the extensions: the
#     165 Python scripts of share/extensions are a separate source (not in this release's install) that need Python's
#     lxml, which OSSys has not, so the Extensions menu holds only the effects built into the program.
#
# ossys.patch (the changes to Inkscape's sources, GPL-2.0-or-later as they are) is applied to the release.
#
# The build is long for a recipe (about 1,000 C++ files: 5 to 8 minutes at INK_JOBS=8, the default) and the tree is
# 1.5 GB, kept in .cache/ports/inkscape-build between runs (a run rebuilds only what changed). It runs only when
# asked, OSSYS_INKSCAPE=1 (`OSSYS_INKSCAPE=1 pnpm ports inkscape`), or when it has been built before.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
here="$(port inkscape)"
app="/apps/Graphics/!Inkscape"
stage="$out$app"

version=1.4.4
sha=bbce5753a1e08b871a5cf16c665eb060700aaab9a6a379dc63f4c4d9b3b8856e
url="https://media.inkscape.org/dl/resources/file/inkscape-$version.tar.xz"
inputs=("$here/ossys.patch" "$here/ink-cc" "$here/gfirst.c" "$here/loaders.c" "$here/loaders.cache" "$here/inkscape" "$(port gnuplot)/nofork.c" "$(port common)/logto.c" "$(port geany)/staticdl.c")
# (Whether it was asked for is looked at before anything it stands on is built: an ordinary `pnpm ports` builds none of it.)
if [ "${OSSYS_INKSCAPE:-}" != 1 ] && [ ! -f "$ports/.inkscape.built" ]; then
  echo "port: inkscape: left out (a long build: OSSYS_INKSCAPE=1 builds it)"
  exit 0
fi

# What it is linked with, each by its own recipe: the C++ bindings of the GTK stack, the two libraries of the base's,
# this component's, ossys-gtk-apps' libxslt and Boost headers, and the flavours of the libraries that call setjmp for
# programs without Asyncify.
for r in gtkmm gspell gtksourceview cairo-sjlj gdk-pixbuf-sjlj libxslt boost double-conversion lcms2 gsl potrace nogc; do "$(port "$r")/build.sh"; done
nogc="$ports/nogc"
m_up_to_date inkscape gtk3 glib gtkmm gspell gtksourceview cairo-sjlj gdk-pixbuf-sjlj sjlj-libs libxslt boost double-conversion lcms2 gsl potrace nogc \
  "${inputs[@]}" "$gtk3/link.sh" && [ -x "$stage/bin/inkscape" ] && [ -x "$out/usr/bin/inkscape" ] && exit 0
command -v cmake >/dev/null && command -v ninja >/dev/null || { echo "port: inkscape: needs cmake and ninja (scripts/setup-dev.sh installs them)" >&2; exit 1; }

work="$ports/inkscape-build"
src="$work/inkscape-$version"
build="$work/build"
mkdir -p "$work"
tarball="$(fetch_file "$url" "$sha")" || exit 1
# A fresh tree when the release or the patch has changed; otherwise the one kept, so ninja rebuilds only what changed.
stamp="$(sha256sum < "$here/ossys.patch" | cut -d' ' -f1) $sha"
if [ "$(cat "$src/.ossys-patched" 2>/dev/null)" != "$stamp" ]; then
  rm -rf "$src" "$build" && mkdir -p "$src"
  tar -xf "$tarball" -C "$src" --strip-components=1
  patch -d "$src" -p1 --no-backup-if-mismatch -s < "$here/ossys.patch"
  echo "$stamp" > "$src/.ossys-patched"
fi

# The objects every link takes (ink-cc names them): a fork that fails, as a program without Asyncify must have;
# OSSys's log redirection (OSSYS_LOG_TO, so that !Run can be of the plain form); and gfirst.o (gfirst.c says why).
"$CC" -pthread -O2 -Wall -Werror -c "$(port gnuplot)/nofork.c" -o "$work/nofork.o"
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$work/logto.o"
"$CC" -pthread -O2 -Wall -Werror $("$pkgconfig" --cflags gobject-2.0) -c "$here/gfirst.c" -o "$work/gfirst.o"
# pkg-config: the GTK stack's .pc files and the stand-in collector's (bdw-gc.pc), never the build machine's.
cat > "$work/pkg-config" <<EOT
#!/bin/sh
# Written by components/ossys-graphics/ports/inkscape/build.sh.
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
PKG_CONFIG_LIBDIR='$nogc/lib/pkgconfig:$dev/lib/pkgconfig:$dev/share/pkgconfig:$pcdir' exec /usr/bin/pkg-config --static "\$@"
EOT
chmod +x "$work/pkg-config"
# Boost.Asio (the canvas's thread pool) reads <linux/version.h> to choose epoll and eventfd, which OSSys's C library
# has not got: it is given one, and told to use neither.
mkdir -p "$work/compat/linux"
printf '#define LINUX_VERSION_CODE 0x60000\n#define KERNEL_VERSION(a, b, c) (((a) << 16) + ((b) << 8) + (c))\n' > "$work/compat/linux/version.h"
cat > "$work/ossys.cmake" <<EOT
# Written by components/ossys-graphics/ports/inkscape/build.sh: OSSys as CMake's target.
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR wasm32)
set(CMAKE_C_COMPILER "$here/ink-cc")
set(CMAKE_CXX_COMPILER "$here/ink-c++")
set(CMAKE_AR "$AR")
set(CMAKE_RANLIB "$RANLIB")
set(CMAKE_FIND_ROOT_PATH "$dev;$nogc")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOT
# (Every C++ file is given the standard headers that other standard headers bring in with libstdc++ but not with
# libc++. The install prefix is only where an unmoved Inkscape would look: it finds share/ from where its program is.
# libpng is the flavour whose errors are WebAssembly exceptions. One link at a time.)
prelude="-include new -include cstdlib -include cstring -include cmath -include iterator -include exception -include algorithm -include functional -include memory -include numeric -include optional -include limits -include vector"
options=(
  -DCMAKE_TOOLCHAIN_FILE="$work/ossys.cmake" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON -DCMAKE_INSTALL_PREFIX="$app"
  -DPKG_CONFIG_EXECUTABLE="$work/pkg-config" -DGLIB_MARSHAL_EXECUTABLE="$native/bin/glib-genmarshal"
  -DCMAKE_C_FLAGS="-w" -DCMAKE_CXX_FLAGS="-w $prelude -isystem $work/compat -DBOOST_ASIO_DISABLE_EPOLL -DBOOST_ASIO_DISABLE_EVENTFD"
  -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG"
  -DCMAKE_EXE_LINKER_FLAGS="-L$dev/lib${OSSYS_CC_DEBUG:+ }${OSSYS_CC_DEBUG:--Wl,--strip-all}" -DCMAKE_JOB_POOLS="link=1" -DCMAKE_JOB_POOL_LINK=link
  -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF -DWITH_INTERNAL_2GEOM=ON -DWITH_NLS=OFF -DWITH_OPENMP=OFF
  -DWITH_GNU_READLINE=OFF -DENABLE_POPPLER=OFF -DENABLE_POPPLER_CAIRO=OFF -DWITH_IMAGE_MAGICK=OFF -DWITH_GRAPHICS_MAGICK=OFF
  -DWITH_LIBCDR=OFF -DWITH_LIBVISIO=OFF -DWITH_LIBWPG=OFF -DWITH_GSPELL=ON -DWITH_GSOURCEVIEW=ON -DWITH_JEMALLOC=OFF
  -DWITH_X11=ON -DWITH_MANPAGE_COMPRESSION=OFF -DCMAKE_DISABLE_FIND_PACKAGE_JPEG=ON
  -DPNG_LIBRARY="$ports/dev-threads-sjlj/lib/libpng16.a" -DPNG_PNG_INCLUDE_DIR="$dev/include"
  -DPOTRACE_LIBRARIES="$dev/lib/libpotrace.a" -DPOTRACE_INCLUDE_DIRS="$dev/include"
)
# (configure is run again when the options change.)
printf '%s\n' "${options[@]}" > "$work/options.now"
if ! cmp -s "$work/options.now" "$work/options.configured" || [ ! -f "$build/build.ninja" ]; then
  OSSYS_CC_NOPOLL=1 quietly "$work/configure.log" cmake -S "$src" -B "$build" -G Ninja "${options[@]}"
  mv "$work/options.now" "$work/options.configured"
fi

# librsvg 2.40.21 (the last written in C; LGPL-2.0-or-later) and its gdk-pixbuf loader, for Inkscape's icons, which
# are SVG files (loaders.c says how the loader is found). It is compiled here, not by a recipe of its own, because
# its CSS parser is libcroco, and the one in this program is Inkscape's fork, whose structures differ from the last
# GNOME release's: librsvg is compiled against that fork's headers, and linked with the copy Inkscape builds. Its
# sources (Makefile.am's list) are compiled directly, with a config.h of four lines; one change, for libxml2 2.15
# (the type of a structured error handler's argument).
rsvg_version=2.40.21
rsvg="$(fetch "https://download.gnome.org/sources/librsvg/2.40/librsvg-$rsvg_version.tar.xz" f7628905f1cada84e87e2b14883ed57d8094dca3281d5bcb24ece4279e9a92ba)"
rb="$work/rsvg"
rm -rf "$rb" && mkdir -p "$rb/include" "$rb/obj"
ln -s "$src/src/3rdparty/libcroco/src" "$rb/include/libcroco"
printf '#define VERSION "%s"\n#define HAVE_PANGOFT2 1\n#define HAVE_STRTOK_R 1\n#define HAVE_LC_MESSAGES 1\n' "$rsvg_version" > "$rb/config.h"
sed -i 's/^rsvg_xml_noerror (void \*data, xmlErrorPtr error)/rsvg_xml_noerror (void *data, const xmlError *error)/' "$rsvg/rsvg-css.c"
grep -q '^rsvg_xml_noerror (void \*data, const xmlError \*error)' "$rsvg/rsvg-css.c" || { echo "port: inkscape: librsvg's rsvg-css.c is not as expected" >&2; exit 1; }
rsvg_cflags="$("$pkgconfig" --cflags gdk-pixbuf-2.0 pangocairo pangoft2 libxml-2.0 gio-2.0)"
for f in librsvg-features rsvg-css rsvg-defs rsvg-image rsvg-io rsvg-paint-server rsvg-path rsvg-base-file-util rsvg-filter rsvg-marker \
  rsvg-mask rsvg-shapes rsvg-structure rsvg-styles rsvg-text rsvg-cond rsvg-base librsvg-enum-types rsvg-cairo-draw rsvg-cairo-render \
  rsvg-cairo-clip rsvg rsvg-gobject rsvg-file-util rsvg-size-callback rsvg-xml gdk-pixbuf-loader/io-svg; do
  # shellcheck disable=SC2086
  (cd "$rsvg" && "$here/ink-cc" -O2 -w -DHAVE_CONFIG_H -DRSVG_COMPILATION '-DG_LOG_DOMAIN="librsvg"' -DGDK_PIXBUF_ENABLE_BACKEND '-DSRCDIR=""' \
    -include libxml/parser.h -include libxml/parserInternals.h -include libxml/xmlIO.h \
    -I"$build/src/3rdparty/libcroco/src" -I"$rb" -I"$rb/include" -I. $rsvg_cflags -c "$f.c" -o "$rb/obj/$(basename "$f").o")
done
"$AR" rcs "$rb/librsvg.a" "$rb"/obj/*.o
"$CC" -pthread -O2 -Wall -Werror -c "$here/loaders.c" -o "$rb/loaders.o"
"$CC" -pthread -O2 -Wall -Werror -c "$(port geany)/staticdl.c" -o "$rb/staticdl.o"

t0=$(date +%s)
# (The program alone: not Inkview. It is always linked again: the objects ink-cc adds were made again above.)
rm -f "$build/bin/inkscape"
quietly "$work/build.log" nice ninja -C "$build" -j "${INK_JOBS:-8}" inkscape
echo "port: inkscape built in $(( $(date +%s) - t0 )) s"

# ---- The application's files: bin/inkscape and share/ (what Inkscape's own install puts in share, by its install
# script for that directory alone, less what is left out).
rm -rf "$stage" "$work/stage" && mkdir -p "$stage/bin" "$stage/doc/libraries" "$stage/doc/ossys"
install -m 755 "$build/bin/inkscape" "$stage/bin/inkscape"
DESTDIR="$work/stage" quietly "$work/install.log" cmake -DCMAKE_INSTALL_COMPONENT=inkscape -P "$build/share/cmake_install.cmake"
cp -a "$work/stage$app/share" "$stage/share"
# (Left out: the tutorials and example drawings, 9.5 MB; the desktop entry, AppStream data and shell completion.)
rm -rf "$stage/share/inkscape/tutorials" "$stage/share/inkscape/examples" "$stage/share/metainfo" \
  "$stage/share/bash-completion" "$stage/share/applications"
[ -f "$stage/share/inkscape/ui/units.xml" ] || { echo "port: inkscape: share/inkscape was not installed" >&2; exit 1; }
# gdk-pixbuf's list of loaders, and the empty file that stands for the one compiled in (loaders.c).
mkdir -p "$stage/lib/gdk-pixbuf"
install -m 644 "$here/loaders.cache" "$stage/lib/gdk-pixbuf/loaders.cache"
: > "$stage/lib/gdk-pixbuf/libpixbufloader-svg.so"
mkdir -p "$out/usr/bin"
install -m 755 "$here/inkscape" "$out/usr/bin/inkscape"

# The licences: Inkscape's, and those of the libraries linked into the program, one file each.
install -m 644 "$src/COPYING" "$stage/doc/COPYING"
cp -a "$src/LICENSES" "$stage/doc/LICENSES"
linked=""
# lib <source directory> <licence> <licence file>...
lib() {
  local d="$1" licence="$2" f; shift 2
  for f in "$@"; do install -m 644 "$ports/$d/$f" "$stage/doc/libraries/$d.$(basename "$f")"; done
  linked+="  ${d%-*} ${d##*-} ($licence)"$'\n'
}
lib "libsigc++-2.12.1" "GNU LGPL 2.1 or later" COPYING
lib glibmm-2.66.9 "GNU LGPL 2.1 or later" COPYING
lib cairomm-1.14.6 "GNU LGPL 2 or later" COPYING
lib pangomm-2.46.5 "GNU LGPL 2.1 or later" COPYING
lib atkmm-2.28.5 "GNU LGPL 2.1 or later" COPYING
lib gtkmm-3.24.11 "GNU LGPL 2.1 or later" COPYING
lib gsl-2.9 "GNU GPL 3 or later" COPYING
lib potrace-1.16 "GNU GPL 2 or later" COPYING
lib lcms2-2.20 "MIT" LICENSE
lib double-conversion-3.4.0 "BSD-3-Clause" LICENSE
lib librsvg-2.40.21 "GNU LGPL 2 or later" COPYING.LIB
lib gspell-1.14.0 "GNU LGPL 2.1 or later" LICENSES/LGPL-2.1-or-later.txt
lib enchant-2.8.2 "GNU LGPL 2.1 or later" COPYING.LIB
lib hunspell-1.7.2 "MPL 1.1 OR GNU GPL 2 or later OR GNU LGPL 2.1 or later" COPYING COPYING.LESSER COPYING.MPL
lib gtksourceview-4.8.4 "GNU LGPL 2.1 or later" COPYING
lib gtk-3.24.52 "GNU LGPL 2 or later" COPYING
lib glib-2.88.4 "GNU LGPL 2.1 or later" COPYING
lib pango-1.56.4 "GNU LGPL 2 or later" COPYING
lib cairo-1.18.4 "GNU LGPL 2.1 OR MPL 1.1" COPYING COPYING-LGPL-2.1 COPYING-MPL-1.1
lib atk-2.38.0 "GNU LGPL 2 or later" COPYING
lib gdk-pixbuf-2.42.12 "GNU LGPL 2 or later" COPYING
lib harfbuzz-15.2.0 "the Old MIT licence" COPYING
lib fribidi-1.0.16 "GNU LGPL 2.1 or later" COPYING
lib fontconfig-2.16.0 "MIT-style" COPYING
lib pcre2-10.47 "BSD-3-Clause" LICENCE.md
lib libepoxy-1.5.10 "MIT" COPYING
lib freetype-2.15.0 "the FreeType licence OR GNU GPL 2 or later, used here under the GPL" docs/FTL.TXT
lib libpng-1.6.59 "the libpng licence" LICENSE
lib zlib-1.4 "Zlib" LICENSE
lib libxml2-2.15.4 "MIT" Copyright
lib libxslt-1.1.45 "MIT" Copyright
lib pixman-0.46.4 "MIT" COPYING
for x in libX11-1.8.14 libxcb-1.17.0 libXau-1.0.12 libXext-1.3.7 libXrender-0.9.13 libXfixes-6.0.2 libXi-1.8.4 libXrandr-1.5.5 libXcursor-1.2.3; do
  lib "$x" "MIT/X11" COPYING
done
# (Boost's headers: the Boost Software Licence asks nothing of a program that ships only compiled code of it; kept all the same.)
tar -xOf "$ports/boost-1.92.0-b2-nodocs.tar.xz" boost-1.92.0/LICENSE_1_0.txt > "$stage/doc/libraries/boost-1.92.0.LICENSE_1_0.txt"
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
# This recipe and its files, and the recipes of the libraries OSSys wrote or changed something for.
install -m 644 -t "$stage/doc/ossys" "$here/build.sh" "$here/ossys.patch" "$here/ink-cc" "$here/gfirst.c" "$here/loaders.c" \
  "$here/loaders.cache" "$here/inkscape" "$(port gnuplot)/nofork.c" "$(port common)/logto.c" "$(port geany)/staticdl.c"
mkdir -p "$stage/doc/ossys/nogc" "$stage/doc/ossys/gtkmm"
install -m 644 -t "$stage/doc/ossys/nogc" "$(port nogc)"/{build.sh,gc.c,gc.h}
install -m 644 -t "$stage/doc/ossys/gtkmm" "$(port gtkmm)"/{build.sh,no-defs-tool.py}
for r in sigcxx glibmm cairomm pangomm atkmm gsl potrace lcms2 double-conversion; do install -m 644 "$(port "$r")/build.sh" "$stage/doc/ossys/$r.build.sh"; done
cat > "$stage/doc/SOURCE" <<EOT
Inkscape $version, as built for OSSys: the program $app/bin/inkscape and, in $app/share, the
data Inkscape's own install puts there, less its tutorials and example drawings; and /usr/bin/inkscape, a script of
OSSys's own that runs the program for the command line.

Inkscape is free software under the GNU General Public License, version 2 or (at your option) any later version,
with parts under the other licences LICENSES holds (COPYING says which). This program is linked with the GNU
Scientific Library, which is under version 3 or later, so as a whole it is distributed under the GNU General
Public License, version 3 or later (LICENSES/GPL-3.0-or-later.txt). OSSys's changes to Inkscape are under
Inkscape's own licence. You may have its complete source:

  The release:      $url
                    SHA-256 $sha
  OSSys's changes:  ossys/ossys.patch (patch -p1 in the release's directory applies it), applied by
                    ossys/build.sh (OSSys's components/ossys-graphics/ports/inkscape/build.sh, copied here), which
                    gives the configuration and says what is left out. The patch: std::filesystem in place of
                    Boost.Filesystem, and Boost's headers found without its libraries; three places where an
                    iterator of the C++ library was taken for a pointer; and what is written with the changes
                    themselves.
  Files of OSSys's own compiled into the program: ossys/gfirst.c (GPL-3.0-or-later: GObject's constructor first),
                    ossys/loaders.c and ossys/staticdl.c (GPL-3.0-or-later and GPL-2.0-or-later: the dlopen
                    that finds librsvg's gdk-pixbuf loader, compiled in), ossys/nofork.c (LGPL-2.1-or-later: a
                    fork that fails), ossys/logto.c (BSD-3-Clause: the log redirection), and ossys/nogc
                    (BSD-3-Clause: gc.c and gc.h, a stand-in for the Boehm collector, which has no port to
                    OSSys: it allocates and never collects).
  librsvg $rsvg_version:  https://download.gnome.org/sources/librsvg/2.40/librsvg-$rsvg_version.tar.xz
                    SHA-256 f7628905f1cada84e87e2b14883ed57d8094dca3281d5bcb24ece4279e9a92ba
                    with one line changed by ossys/build.sh (rsvg-css.c: the type libxml2 2.15 gives a structured
                    error handler's argument), compiled against Inkscape's own libcroco.

Compiled for WebAssembly by OSSys's ossys-cc and ossys-c++ (clang and wasm-ld of wasi-sdk, with threads and
WebAssembly's exceptions, through ossys/ink-cc), then Binaryen passes over the linked program: adapters for calls
through function pointers of the wrong type, as for every GTK program, and a check for signals in its loops. It is
statically linked with, each built by its recipe in OSSys (those of OSSys's own making or changing are in ossys/;
the GTK stack's are components/ossys-lgpl's ports), their licences in libraries/:
$linked  Boost 1.92.0, headers only (BSL-1.0);
  lib2geom, libcroco, adaptagrams (libavoid, libcola, libvpsc), libuemf, libdepixelize and autotrace, as Inkscape's
    release carries them (src/3rdparty; their licences among LICENSES);
  libc++ and libc++abi of LLVM $(sed -n 's/^version=//p' "$(port libcxx)/build.sh") (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
mark_built inkscape
echo "port: inkscape $version -> $stage: program $(( $(stat -c %s "$stage/bin/inkscape") / 1024 )) KiB, share $(du -sk "$stage/share" | cut -f1) KiB in $(find "$stage/share" -type f | wc -l) files"
