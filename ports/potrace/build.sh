#!/usr/bin/env bash
# Potrace 1.16, Peter Selinger's tracer of bitmaps into smooth outlines, as a static library (libpotrace) for
# Inkscape's Trace Bitmap (../inkscape, which runs this). Unpatched. Licence: GPL-2.0-or-later (COPYING).
#
# Threads, as the program it is linked into is. The library's four sources are compiled directly (the release's
# configure is for its command-line programs, which are not built) with a config.h of four lines; installed under
# .cache/ports/dev-threads: libpotrace.a and potracelib.h. Nothing of it goes in the image by itself.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
export OSSYS_CC_THREADS=1
dev="$ports/dev-threads" version=1.16
up_to_date potrace "$repo/.cache/sysroot-threads/.built-from" && [ -f "$dev/lib/libpotrace.a" ] && exit 0

src="$(fetch "https://potrace.sourceforge.net/download/$version/potrace-$version.tar.gz" be8248a17dedd6ccbaab2fcc45835bb0502d062e40fbded3bc56028ce5eb7acc)"
cd "$src"
mkdir -p obj
printf '#define VERSION "%s"\n#define POTRACE "potrace"\n#define HAVE_INTTYPES_H 1\n#define HAVE_STDINT_H 1\n' "$version" > obj/config.h
# (What src/Makefile.am lists as libpotrace's sources.)
for f in curve trace decompose potracelib; do
  "$CC" -pthread -O2 -DHAVE_CONFIG_H -Iobj -Isrc -c "src/$f.c" -o "obj/$f.o"
done
rm -f "$dev/lib/libpotrace.a"
"$AR" rcs "$dev/lib/libpotrace.a" obj/*.o
install -m 644 src/potracelib.h "$dev/include/potracelib.h"
mark_built potrace
echo "port: potrace $version (threads) -> $(( $(stat -c %s "$dev/lib/libpotrace.a") / 1024 )) KiB"
