#!/usr/bin/env bash
# GEGL 0.4.72, the image processing library GIMP is built on (graphs of operations over tiled buffers), as a static
# library with its operations compiled in. Licence: LGPL-3.0-or-later for the library, GPL-3.0-or-later for the
# operations of operations/common-gpl3+, which are compiled in here: so the library as built is under the GPL,
# version 3 or later, and its recipe is in this component. .cache/ports/dev-threads; nothing in the image (the
# programs built on it are GIMP's, by this component's recipe `gimp`).
#
#   - GEGL's own meson build makes the library and the small ones beside it (npd, ctx, rgbe, the seamless-clone
#     library, and the two it carries as subprojects, libnsgif and poly2tri-c); its operations, which it can only
#     make as shared modules, are left out of that build and compiled here, module by module, each module's two
#     entry points renamed apart (gegl_ossys_<module>_query and _register), into the same archive;
#   - geglmodule.c and geglmoduledb.c are changed in place (ossys-modules.py, beside this file) to take the modules
#     from a table this recipe writes (ossys-modules.c) where they would have searched GEGL_PATH's directories and
#     opened each file: LGPL-3.0-or-later as GEGL;
#   - compiled by gimp-cc (this component's ports/gimp), so setjmp in the PNG operations is WebAssembly's exceptions;
#   - the operations: all of common, common-cxx, common-gpl3+, core, generated, transform and seamless-clone, and of
#     the external ones those whose libraries OSSys has: PNG, JPEG, GIF, PPM, RGBE and NumPy files, text, paths
#     (cairo, Pango), gdk-pixbuf, ICC profiles (Little CMS), n-point deformation. Not built: TIFF, WebP, OpenEXR,
#     RAW, JPEG 2000, SVG and PDF loading (GIMP reads files by its own plug-ins), video (libav, V4L), SDL, Lua, MRG,
#     UMFPACK, lensfun, libspiro, maxflow, the workshop operations, OpenMP, OpenCL at run time (its kernels are
#     compiled in as text, and never run: there is no OpenCL library to open), introspection, the gegl command,
#     the translations, documentation and tests.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
source "$(port gimp)/meson.sh"
here="$(port gegl)"
for r in babl json-glib lcms2 libjpeg-threads cairo-sjlj gdk-pixbuf-sjlj; do "$(port "$r")/build.sh"; done
m_up_to_date gegl glib babl json-glib lcms2 libjpeg-threads cairo pango gdk-pixbuf sjlj-libs "$here/ossys-modules.py" "$gimp_port/gimp-cc" "$gimp_port/meson.sh" \
  && [ -f "$dev/lib/libgegl-0.4.a" ] && exit 0

version=0.4.72
src="$(fetch "https://download.gimp.org/pub/gegl/0.4/gegl-$version.tar.xz" ccbb8cdd1db56ecd4ece5dbabae0118ab2c46b5b3439c94f3cec467798ce956d)"
cd "$src"
# meson.build: the operations' directory and those of the programs, tests and documents are not entered, and
# the library's symbols are not checked against the list for Windows.
sed -i -e "/^subdir('bin')$/d" -e "/^subdir('tools')$/d" -e "/^subdir('operations')$/d" -e "/^subdir('examples')$/d" -e "/^subdir('tests')$/d" \
  -e "/^subdir('perf')$/d" -e "/^subdir('po')$/d" -e "/^subdir('docs')$/d" -e "s/^if host_machine.system() != 'emscripten'$/if false/" meson.build
grep -q '^if false$' meson.build && ! grep -q "^subdir('operations')" meson.build || { echo "port: gegl: meson.build is not as expected" >&2; exit 1; }
# (transform's module.c declares its operations' registering functions as returning a type; they return nothing,
# which a WebAssembly link does not let pass.)
sed -i -e 's/^GType gegl_op_\([a-z_]*\)_register_type /void  gegl_op_\1_register_type /' -e 's/^  dummy = gegl_op_/  gegl_op_/' operations/transform/module.c
! grep -q '^GType gegl_op_' operations/transform/module.c || { echo "port: gegl: transform/module.c is not as expected" >&2; exit 1; }
# (The JSON operations' loader marks its module as never to be unloaded, through GModule: it is no GModule here.)
grep -q '^  g_module_make_resident (GEGL_MODULE (module)->module);$' operations/core/json.c || { echo "port: gegl: core/json.c is not as expected" >&2; exit 1; }
sed -i '/^  g_module_make_resident (GEGL_MODULE (module)->module);$/d' operations/core/json.c
python3 "$here/ossys-modules.py" patch gegl/module/geglmodule.c gegl/module/geglmoduledb.c
g_setup -Dwrap_mode=nodownload -Dintrospection=false -Ddocs=false -Dgtk-doc=false -Dgi-docgen=disabled -Dworkshop=false -Dvapigen=disabled \
  -Dgdk-pixbuf=enabled -Dcairo=enabled -Dpango=enabled -Dpangocairo=enabled -Dlcms=enabled \
  -Dgexiv2=disabled -Dgraphviz=disabled -Djasper=disabled -Dlensfun=disabled -Dlibav=disabled -Dlibraw=disabled -Dlibrsvg=disabled \
  -Dlibspiro=disabled -Dlibtiff=disabled -Dlibv4l=disabled -Dlibv4l2=disabled -Dlua=disabled -Dmrg=disabled -Dmaxflow=disabled \
  -Dopenexr=disabled -Dopenmp=disabled -Dpoppler=disabled -Dpygobject=disabled -Dsdl1=disabled -Dsdl2=disabled -Dsdl3=disabled \
  -Dumfpack=disabled -Dwebp=disabled
quietly build.log nice "$meson" compile -C _ossys -j "${GEGL_JOBS:-8}"
g_install

# ---- The operations. The flags are those meson gave the library's own files (read from its compile commands), with
# the directories the operations' own meson files add.
mkdir -p _ops
python3 "$here/ossys-modules.py" plan "$src" _ossys _ops > _ops/plan.sh
# (plan.sh: one line a file, "<compiler> <flags> -c <source> -o <object>", and ossys-modules.c written beside it.)
t0=$(date +%s)
xargs -P "${GEGL_JOBS:-8}" -d '\n' -n 1 bash -c < _ops/plan.sh > _ops/build.log 2>&1 || { grep -B2 -A12 'error' _ops/build.log | head -60 >&2; echo "port: gegl: an operation did not compile; full log in $src/_ops/build.log" >&2; exit 1; }
echo "port: gegl: $(wc -l < _ops/plan.sh) files of operations compiled in $(( $(date +%s) - t0 )) s"
# (No two modules may define the same global.)
dup="$("$WASI_SDK_PATH/bin/llvm-nm" --defined-only --extern-only _ops/*.o | awk 'NF == 3 && $2 != "W" && $2 != "V" { print $3 }' | sort | uniq -d)"
[ -z "$dup" ] || { echo "port: gegl: operations define the same symbols: $dup" >&2; exit 1; }
# One archive: the library, the operations, and the small libraries the build made beside it and does not install.
rm -f _ops/libgegl-0.4.a
{
  echo "create _ops/libgegl-0.4.a"
  echo "addlib $dev/lib/libgegl-0.4.a"
  for a in $(find _ossys -name '*.a' ! -name 'libgegl-0.4.a' ! -name 'libgegl-npd-0.4.a' ! -name 'libgegl-sc-0.4.a' ! -path '*/.stage/*'); do echo "addlib $a"; done
  for o in _ops/*.o; do echo "addmod $o"; done
  echo save; echo end
} | "$AR" -M
install -m 644 _ops/libgegl-0.4.a "$dev/lib/libgegl-0.4.a"
# (What the operations are linked with, for those who link the library: .pc's private libraries.)
grep -q '^Requires.private' "$dev/lib/pkgconfig/gegl-0.4.pc" && { echo "port: gegl: gegl-0.4.pc is not as expected" >&2; exit 1; }
sed -i 's/^Libs: \(.*\)$/Requires.private: libpng16, libjpeg, lcms2, pangocairo, gdk-pixbuf-2.0, cairo\nLibs: \1 -lgegl-sc-0.4/' "$dev/lib/pkgconfig/gegl-0.4.pc"
# gegl-blur (beside this file): a graph run with no display, which this component's tests time. Not in the image.
mkdir -p "$ports/gegl-tools"
"$CC" -pthread -O2 -Wall -Werror -c "$(port gnuplot)/nofork.c" -o _ops/nofork.o
# shellcheck disable=SC2046
GIMP_LINK_FIRST="$PWD/_ops/nofork.o" "$gimp_port/gimp-c++" -O2 -Wall $("$pkgconfig" --cflags gegl-0.4) -x c "$here/gegl-blur.c" -x none \
  -o "$ports/gegl-tools/gegl-blur" $("$pkgconfig" --libs gegl-0.4)
mark_built gegl
echo "port: gegl $version (threads, $(grep -c '^  { "' _ops/ossys-modules.c) modules of operations compiled in) -> $(( $(stat -c %s "$dev/lib/libgegl-0.4.a") / 1024 )) KiB"
