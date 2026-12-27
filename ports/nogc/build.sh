#!/usr/bin/env bash
# nogc: a stand-in for the Boehm-Demers-Weiser collector (bdw-gc, libgc), of OSSys's own (gc.h and gc.c here, which
# say what it does; BSD-3-Clause), for Inkscape (../inkscape, which runs this) and whatever else of this component
# is written for that collector. bdwgc itself has no port to WebAssembly as OSSys runs it: it cannot see the
# machine's stack. The stand-in allocates with calloc and collects nothing, as Inkscape's own _INKSCAPE_GC=disable
# does (ADR 0152).
#
# Threads, as the programs it is linked into are. Installed under .cache/ports/nogc (not dev-threads: a gc.h there
# would be taken for the real collector's by anything that looked): lib/libgc.a, include/gc.h, lib/pkgconfig/bdw-gc.pc.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
here="$(port nogc)"
export OSSYS_CC_THREADS=1
prefix="$ports/nogc"
up_to_date nogc "$repo/.cache/sysroot-threads/.built-from" "$here/gc.c" "$here/gc.h" && [ -f "$prefix/lib/libgc.a" ] && exit 0

rm -rf "$prefix" && mkdir -p "$prefix/lib/pkgconfig" "$prefix/include"
"$CC" -pthread -O2 -Wall -Wextra -Werror -I"$here" -c "$here/gc.c" -o "$prefix/gc.o"
"$AR" rcs "$prefix/lib/libgc.a" "$prefix/gc.o"
rm "$prefix/gc.o"
install -m 644 "$here/gc.h" "$prefix/include/gc.h"
cat > "$prefix/lib/pkgconfig/bdw-gc.pc" <<EOT
prefix=$prefix
libdir=\${prefix}/lib
includedir=\${prefix}/include
Name: bdw-gc
Description: A stand-in for the Boehm-Demers-Weiser collector that collects nothing (OSSys; components/ossys-graphics/ports/nogc)
Version: 8.2.0
Libs: -L\${libdir} -lgc
Cflags: -I\${includedir}
EOT
mark_built nogc
echo "port: nogc (threads) -> $(( $(stat -c %s "$prefix/lib/libgc.a") )) bytes"
