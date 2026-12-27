#!/usr/bin/env bash
# The GNU Scientific Library 2.9 (GSL), as static libraries (libgsl, libgslcblas) for Inkscape (../inkscape, which
# runs this): its path effects and lib2geom solve and fit with it. Unpatched. Licence: GPL-3.0-or-later (COPYING),
# which is why it is this component's and Inkscape as built here is GPL-3.0-or-later as a whole.
#
# Threads, as the program it is linked into is. Its own configure, static only; installed under
# .cache/ports/dev-threads (the libraries, include/gsl and gsl.pc). Nothing of it goes in the image by itself: it is
# part of Inkscape's program, which ships its licence.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
export OSSYS_CC_THREADS=1
dev="$ports/dev-threads"
up_to_date gsl "$repo/.cache/sysroot-threads/.built-from" && [ -f "$dev/lib/libgsl.a" ] && exit 0

src="$(fetch https://ftp.gnu.org/gnu/gsl/gsl-2.9.tar.gz 9af74cd9f2dde82f36eb9bab12b6c56e408f2f635f56e0b117cb29ba6dd1b31e)"
cd "$src"
OSSYS_CC_NOPOLL=1 quietly configure.log ./configure "${host_args[@]}" --prefix="$dev" --enable-static --disable-shared \
  CC="$CC -pthread" CFLAGS="-O2"
# (Its two small programs are linked too and left where they are; its tests are not built.)
quietly build.log make -j8
install -m 644 .libs/libgsl.a cblas/.libs/libgslcblas.a "$dev/lib/"
mkdir -p "$dev/include/gsl" "$dev/lib/pkgconfig"
install -m 644 gsl/*.h "$dev/include/gsl/"
cat > "$dev/lib/pkgconfig/gsl.pc" <<EOT
prefix=$dev
libdir=\${prefix}/lib
includedir=\${prefix}/include
Name: GSL
Description: GNU Scientific Library (OSSys, threads; components/ossys-graphics/ports/gsl)
Version: 2.9
Libs: -L\${libdir} -lgsl -lgslcblas -lm
Cflags: -I\${includedir}
EOT
mark_built gsl
echo "port: gsl 2.9 (threads) -> $(du -ck "$dev"/lib/libgsl.a "$dev"/lib/libgslcblas.a | tail -1 | cut -f1) KiB"
