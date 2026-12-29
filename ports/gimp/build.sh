#!/usr/bin/env bash
# GIMP 3.2.8, the GNU Image Manipulation Program, as the application /apps/Graphics/!GIMP: the program, its
# plug-ins and its data are staged under .cache/ports/out/apps/Graphics/!GIMP, which `pnpm image` packs beside
# components/ossys-graphics/apps/Graphics/!GIMP (its !Boot, !Run and !Info).
#
# GIMP is GPL-3.0-or-later (COPYING; its libraries, libgimp and the rest, LGPL-3.0-or-later). A separate program
# built from its own sources and shipped with its licence and a note of the source (doc/, with this recipe and its
# files); nothing of it is linked into or copied into OSSys's code. In short:
#
#   - a cross build by GIMP's own meson and the build machine's ninja, with gimp-cc and gimp-c++ (beside this file,
#     which say what they do): threads, setjmp and C++ exceptions as WebAssembly's exceptions, no Asyncify,
#     --fpcast-emu at the link with 25 parameters (GIMP has functions of 25);
#   - one static program, bin/gimp-3.2, on components/ossys-lgpl's GTK 3 stack, with babl, JSON-GLib and librsvg
#     (that component's), GEGL, Exiv2 and gexiv2 (this one's), and Little CMS, libmypaint, json-c, LibTIFF, libwebp,
#     libjpeg, libarchive and Expat (the base's), each by its own recipe;
#   - edit.py (beside this file) changes GIMP's build files and a few lines of its sources, each change checked
#     and explained there: no introspection (so no Script-Fu, Python or other scripted plug-ins: they are bindings
#     made from introspection data, which a cross build cannot make), no translations (the build machine has no
#     gettext), no native GIMP run during the build (so no splash picture: it is rendered from an XCF file by GIMP
#     itself), tiles to plug-ins over the pipe (-Dshmem-type=none: OSSys has no shared memory between programs of
#     the kind GIMP uses);
#   - AppStream, which GIMP reads its extensions' descriptions with, has no port: appstream/ beside this file is
#     a stand-in that reads nothing, so extensions cannot be installed;
#   - GIMP's modules (three colour selectors and five display filters) are compiled in, behind the static dlopen
#     the tree's other GTK programs use (components/ossys-gtk-apps/ports/geany/staticdl.c), with librsvg's
#     gdk-pixbuf loader, which draws GIMP's icons (they are SVG files);
#   - the few pictures the build renders from SVG are rendered by GIMP's own tool for that, built for OSSys and
#     run in OSSys on Node (svg2png.ts beside this file).
#
# The build keeps its tree in .cache/ports/gimp-build between runs (a run rebuilds only what changed). It runs only
# when asked, OSSYS_GIMP=1 (`OSSYS_GIMP=1 pnpm ports gimp`), or when it has been built before.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
source "$(port gimp)/meson.sh"
here="$gimp_port"
app="/apps/Graphics/!GIMP"
stage="$out$app"

version=3.2.8
sha=16a2696cadc9e03a2ef97ccb895e062f654cb2b8211fb57074db85f26646c847
url="https://download.gimp.org/gimp/v3.2/gimp-$version.tar.xz"
geany="$(port geany)"
inputs=("$here/edit.py" "$here/stage.py" "$here/apart.py" "$here/plugins.py" "$here/pluginrc.ts" "$here/svg2png.ts" "$here/gimp-cc" "$here/meson.sh" "$here/loaders.cache" "$here/svgloader.c"
  "$here/appstream/appstream.c" "$here/appstream/appstream.h" "$here/gimprc" "$(port gnuplot)/nofork.c" "$(port common)/logto.c" "$geany/staticdl.c" "$geany/plugins.ts")
# (Whether it was asked for is looked at before anything it stands on is built: an ordinary `pnpm ports` builds none of it.)
if [ "${OSSYS_GIMP:-}" != 1 ] && [ ! -f "$ports/.gimp.built" ]; then
  echo "port: gimp: left out (a long build: OSSYS_GIMP=1 builds it)"
  exit 0
fi

needs="gegl gexiv2 librsvg libtiff libwebp libmypaint mypaint-brushes libarchive-threads cairo-sjlj gdk-pixbuf-sjlj"
for r in $needs; do "$(port "$r")/build.sh"; done
# shellcheck disable=SC2086
m_up_to_date gimp gtk3 glib babl json-glib exiv2 lcms2 json-c libjpeg-threads sjlj-libs $needs "${inputs[@]}" && same_linked gimp && [ -x "$stage/bin/gimp-3.2" ] && exit 0
command -v ninja >/dev/null || { echo "port: gimp: needs ninja (scripts/setup-dev.sh installs it)" >&2; exit 1; }

work="$ports/gimp-build"
src="$work/gimp-$version"
build="$src/_ossys"
mkdir -p "$work/link" "$work/linked" "$work/pc" "$work/appstream"
tarball="$(fetch_file "$url" "$sha")" || exit 1
# A fresh tree when the release or the changes to it have changed; otherwise the one kept, so ninja rebuilds only
# what changed.
stamp="$(cat "$here/edit.py" | sha256sum | cut -d' ' -f1) $sha"
if [ "$(cat "$src/.ossys-edited" 2>/dev/null)" != "$stamp" ]; then
  rm -rf "$src" && mkdir -p "$src"
  tar -xf "$tarball" -C "$src" --strip-components=1
  python3 "$here/edit.py" "$src" "$work/colorsvg2png"
  echo "$stamp" > "$src/.ossys-edited"
fi

# ---- What every link takes first (gimp-cc reads GIMP_LINK_FIRST): a fork that fails, as a program without
# Asyncify must have; OSSys's log redirection (OSSYS_LOG_TO, so that !Run can be of the plain form); the dlopen
# that serves what is compiled in. The table that dlopen serves from is added once the modules are compiled.
"$CC" -pthread -O2 -Wall -Werror -c "$(port gnuplot)/nofork.c" -o "$work/link/nofork.o"
"$CC" -pthread -O2 -Wall -Werror -c "$(port common)/logto.c" -o "$work/link/logto.o"
"$CC" -pthread -O2 -Wall -Werror -c "$geany/staticdl.c" -o "$work/link/staticdl.o"
first="$work/link/nofork.o $work/link/logto.o"

# ---- The stand-in for AppStream, and pkg-config: the GTK stack's .pc files, the stand-in's, and one for
# mypaint-brushes that names where the application has the brushes (the path is compiled into GIMP).
install -m 644 -t "$work/appstream" "$here/appstream/appstream.h" "$here/appstream/appstream.c"
# shellcheck disable=SC2046
"$here/gimp-cc" -O2 -Wall -Werror $("$pkgconfig" --cflags gio-2.0) -c "$work/appstream/appstream.c" -o "$work/appstream/appstream.o"
rm -f "$work/appstream/libappstream.a"
"$AR" rcs "$work/appstream/libappstream.a" "$work/appstream/appstream.o"
cat > "$work/pc/appstream.pc" <<EOT
prefix=$work/appstream
Name: appstream
Description: a stand-in for AppStream (OSSys; components/ossys-graphics/ports/gimp/appstream)
Version: 0.16.1
Requires: gio-2.0
Libs: -L\${prefix} -lappstream
Cflags: -I\${prefix}
EOT
sed -e "s|^prefix=.*|prefix=$app|" "$dev/share/pkgconfig/mypaint-brushes-2.0.pc" > "$work/pc/mypaint-brushes-2.0.pc"
cat > "$work/pkg-config" <<EOT
#!/bin/sh
# Written by components/ossys-graphics/ports/gimp/build.sh.
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
PKG_CONFIG_LIBDIR='$work/pc:$dev/lib/pkgconfig:$dev/share/pkgconfig:$pcdir' exec /usr/bin/pkg-config --static "\$@"
EOT
chmod +x "$work/pkg-config"
sed -e "s|^pkg-config = .*|pkg-config = '$work/pkg-config'\ngdbus-codegen = '$native/bin/gdbus-codegen'|" "$gcross" > "$work/cross.ini"

# ---- GIMP's tool that renders an SVG file to a PNG, built for OSSys, behind the script edit.py names in GIMP's
# build (svg2png.ts runs it).
# shellcheck disable=SC2046
GIMP_LINK_FIRST="$first" "$here/gimp-cc" -O2 -w $("$pkgconfig" --cflags librsvg-2.0) "$src/gimp-data/tools/colorsvg2png.c" \
  -o "$work/colorsvg2png.wasm" -Wl,--strip-all $("$pkgconfig" --libs librsvg-2.0)
printf '#!/bin/sh\n# Written by components/ossys-graphics/ports/gimp/build.sh.\nexec node "%s/svg2png.ts" "%s/colorsvg2png.wasm" "$@"\n' "$here" "$work" > "$work/colorsvg2png"
chmod +x "$work/colorsvg2png"

# ---- Configure (again when the options change).
options=(
  --cross-file "$work/cross.ini" --prefix="$app" --libdir=lib --buildtype=release -Doptimization=2 -Ddefault_library=static -Dwrap_mode=nofallback
  -Dshmem-type=none -Dcheck-update=no -Denable-console-bin=false -Dheadless-tests=disabled -Dgi-docgen=disabled -Dlibunwind=false
  -Dlibbacktrace=false -Dvala=disabled -Djavascript=disabled -Dopenmp=disabled -Dalsa=disabled -Dgudev=disabled -Dlinux-input=disabled
  -Dwebp=enabled -Dprint=false -Dvector-icons=true -Dc_args=-w -Dcpp_args=-w
)
printf '%s\n' "${options[@]}" > "$work/options.now"
if ! cmp -s "$work/options.now" "$work/options.configured" || [ ! -f "$build/build.ninja" ]; then
  rm -rf "$build"
  (cd "$src" && OSSYS_CC_NOPOLL=1 quietly "$work/configure.log" env -u CC -u AR -u RANLIB -u STRIP -u PKG_CONFIG "$meson" setup _ossys "${options[@]}")
  mv "$work/options.now" "$work/options.configured"
fi
export GIMP_FUNC_PARAMS=25
# (What each link takes from which library: note_linked, below.)
export OSSYS_CC_LINKED="$work/linked"
jobs="${GIMP_JOBS:-8}"
t0=$(date +%s)

# ---- GIMP's libraries (and with them the headers the build generates), then its modules, each compiled apart
# (apart.py) for the table staticdl.c serves; librsvg's loader is in the table too, under the name gdk-pixbuf opens
# it by (svgloader.c).
quietly "$work/build-libs.log" nice ninja -C "$build" -j "$jobs" libgimp/libgimp-3.0.a libgimp/libgimpui-3.0.a libgimpwidgets/libgimpwidgets-3.0.a \
  libgimpmodule/libgimpmodule-3.0.a libgimpthumb/libgimpthumb-3.0.a
modules="color-selector-cmyk color-selector-water color-selector-wheel:gimpcolorwheel display-filter-clip-warning display-filter-color-blind
  display-filter-aces-rrt display-filter-gamma display-filter-high-contrast"
rm -rf "$work/apart" && mkdir -p "$work/apart"
table=()
for m in $modules; do
  name="${m%%:*}" files="modules/${m%%:*}.c"
  [ "$m" = "$name" ] || files+=" modules/${m#*:}.c"
  # shellcheck disable=SC2086
  objects="$(GEANY_PORT="$geany" python3 "$here/apart.py" "$build" "$work/apart" "lib$name" $files)"
  table+=("lib$name:${objects// /,}")
done
"$here/gimp-cc" -O2 -Wall -Werror -c "$here/svgloader.c" -o "$work/apart/svgloader.o"
node "$geany/plugins.ts" table "$work/link/plugin-table.c" "${table[@]}" "libpixbufloader-svg:$work/apart/svgloader.o"
"$here/gimp-cc" -O2 -c "$work/link/plugin-table.c" -o "$work/link/plugin-table.o"
module_objects="$(find "$work/apart" -name '*.o' | sort | tr '\n' ' ')"

# ---- The program, and the files of data the build makes.
"$meson" introspect "$build" --installed > "$work/installed.json"
# (Of the build's files to stage, those ninja makes: the others were written when the build was configured.)
mapfile -t data_targets < <(python3 "$here/stage.py" targets "$work/installed.json" "$build" | sort | comm -12 - <(ninja -C "$build" -t targets all | grep -v '^ninja:' | sed 's/: .*//' | sort))
rm -f "$build/app/gimp-3.2"
# (The pictures GIMP compiles into itself as resources, the tools' pointers and its own icons among them, are objects
# that register themselves from a constructor and that nothing names: out of an archive the linker takes none of
# them, and GIMP then has no pointer for any tool ("Failed to create cursor image ... The resource ... does not
# exist"). They are given to the link as objects (libgimpwidgets holds the cursors a second time: not those), and
# the plug-ins' program is given libgimpwidgets's own, its icons and the colour picker's pointer.)
data="meson-generated_.._.._.._gimp-data" widgets="$build/libgimpwidgets/libgimpwidgets-3.0.a.p/meson-generated_.._.._gimp-data"
resources="$build/app/core/libappcore.a.p/${data}_cursors_gimp-tool-cursors.c.o $build/app/core/libappcore.a.p/${data}_cursors_gimp-color-picker-cursors.c.o
  $build/app/core/libappcore.a.p/${data}_icons_Default_gimp-core-pixbufs.c.o ${widgets}_icons_Default_gimp-icon-pixbufs.c.o"
# (libappcore's objects are made by the link's own ninja run: its library first, so that they are there to name.)
quietly "$work/build-core.log" nice ninja -C "$build" -j "$jobs" app/core/libappcore.a
link_first="$first $work/link/staticdl.o $work/link/plugin-table.o $module_objects $dev/lib/librsvg-2.a"
# shellcheck disable=SC2086
GIMP_LINK_FIRST="$link_first $(echo $resources)" \
  quietly "$work/build.log" nice ninja -C "$build" -j "$jobs" app/gimp-3.2 "${data_targets[@]}"

# ---- The plug-ins, as one program (plugins.py says why and which): what their sources need generated, each
# compiled apart, their main (which chooses one by the name the program is started by), and the link.
"$meson" introspect "$build" --targets > "$work/targets.json"
python3 "$here/plugins.py" list "$work/targets.json" "$src" > "$work/plugins.list"
mapfile -t generated < <(ninja -C "$build" -t targets all | sed -n -E 's/^(plug-ins\/[^:]*\.[ch]): .*/\1/p')
quietly "$work/build-generated.log" nice ninja -C "$build" -j "$jobs" "${generated[@]}"
rm -rf "$work/plug" && mkdir -p "$work/plug"
GEANY_PORT="$geany" xargs -P "$jobs" -d '\n' -I{} sh -c "python3 '$here/apart.py' '$build' '$work/plug' {} > /dev/null" < "$work/plugins.list" \
  || { echo "port: gimp: a plug-in did not compile" >&2; exit 1; }
mapfile -t plugin_names < <(cut -d' ' -f1 "$work/plugins.list")
python3 "$here/plugins.py" main "$work/plug/main.c" "${plugin_names[@]}"
"$here/gimp-cc" -O2 -Wall -Werror -c "$work/plug/main.c" -o "$work/plug/main.o"
mapfile -t plugin_objects < <(find "$work/plug" -mindepth 2 -name '*.o' | sort)
libgimps=()
for l in libgimp/libgimpui libgimp/libgimp libgimpwidgets/libgimpwidgets libgimpconfig/libgimpconfig libgimpcolor/libgimpcolor libgimpmath/libgimpmath \
  libgimpbase/libgimpbase libgimpmodule/libgimpmodule libgimpthumb/libgimpthumb; do libgimps+=("$build/$l-3.0.a"); done
# shellcheck disable=SC2046
GIMP_LINK_FIRST="$link_first ${widgets}_icons_Default_gimp-icon-pixbufs.c.o ${widgets}_cursors_gimp-color-picker-cursors.c.o" quietly "$work/link-plug-ins.log" "$here/gimp-c++" -O2 -o "$work/plug/gimp-plug-ins" "$work/plug/main.o" "${plugin_objects[@]}" "${libgimps[@]}" \
  $("$work/pkg-config" --libs gtk+-3.0 gegl-0.4 gexiv2 libtiff-4 libwebp libwebpmux libwebpdemux libjpeg libpng16 lcms2 librsvg-2.0 xcursor gio-unix-2.0 gmodule-2.0)
if grep -q 'function signature mismatch' "$work/link-plug-ins.log"; then
  grep -A2 'function signature mismatch' "$work/link-plug-ins.log" >&2
  echo "port: gimp: a plug-in calls a function by a type it does not have (the call would stop it): see edit.py" >&2; exit 1
fi
echo "port: gimp built in $(( $(date +%s) - t0 )) s"

# ---- The application's files.
# (The system's gimprc is GIMP's own, every setting a comment, then OSSys's settings: gimprc beside this file.)
rm -rf "$stage" && mkdir -p "$stage/bin" "$stage/doc/libraries" "$stage/doc/ossys" "$stage/lib/gimp/3.0/modules" "$stage/lib/gimp/3.0/plug-ins" "$stage/lib/gdk-pixbuf"
# (As linked: ossys-cc has already left out the names, unless OSSYS_CC_DEBUG keeps them.)
install -m 755 "$build/app/gimp-3.2" "$stage/bin/gimp-3.2"
python3 "$here/stage.py" copy "$work/installed.json" "$build" "$app" "$stage"
[ -f "$stage/share/gimp/3.0/menus/image-menu.ui" ] && [ -f "$stage/etc/gimp/3.0/gimprc" ] || { echo "port: gimp: its data was not staged" >&2; exit 1; }
# (An empty file for each module compiled in, for GIMP to find in its modules directory and GModule to open; and
# the same for librsvg's loader, with gdk-pixbuf's list of loaders, which names it.)
for m in $modules; do : > "$stage/lib/gimp/3.0/modules/lib${m%%:*}.so"; done
install -m 644 "$here/loaders.cache" "$stage/lib/gdk-pixbuf/loaders.cache"
: > "$stage/lib/gdk-pixbuf/libpixbufloader-svg.so"
# The plug-ins: their program, a link to it at each one's place, and what they offer (pluginrc.ts).
install -m 755 "$work/plug/gimp-plug-ins" "$stage/bin/gimp-plug-ins"
for p in "${plugin_names[@]}"; do
  mkdir -p "$stage/lib/gimp/3.0/plug-ins/$p"
  ln -s ../../../../../bin/gimp-plug-ins "$stage/lib/gimp/3.0/plug-ins/$p/$p"
done
cat "$here/gimprc" >> "$stage/etc/gimp/3.0/gimprc"
node "$here/pluginrc.ts" "$stage" "$stage/lib/gimp/3.0/pluginrc"
# MyPaint's brushes, where the program was told they are.
mkdir -p "$stage/share/mypaint-data/2.0"
cp -a "$dev/share/mypaint-data/2.0/brushes" "$stage/share/mypaint-data/2.0/brushes"

# ---- The licences and the note of the source.
install -m 644 "$src/COPYING" "$stage/doc/COPYING"
install -m 644 "$src/LICENSE" "$stage/doc/LICENSE" 2>/dev/null || true
install -m 644 "$src/gimp-data/LICENSE" "$stage/doc/gimp-data.LICENSE"
linked=""
# lib <source directory> <licence> <licence file>...
lib() {
  local d="$1" licence="$2" f; shift 2
  for f in "$@"; do install -m 644 "$ports/$d/$f" "$stage/doc/libraries/$d.$(basename "$f")"; done
  linked+="  ${label:-${d%-*} ${d##*-}} ($licence)"$'\n'
}
lib babl-0.1.128 "GNU LGPL 3 or later" COPYING
lib gegl-0.4.72 "GNU LGPL 3 or later; its operations of common-gpl3+ GNU GPL 3 or later" COPYING COPYING.LESSER
lib json-glib-1.10.8 "GNU LGPL 2.1 or later" LICENSES/LGPL-2.1-or-later.txt
lib exiv2-0.28.7 "GNU GPL 2 or later" COPYING
lib gexiv2-0.14.6 "GNU GPL 2 or later" COPYING
lib librsvg-2.40.21 "GNU LGPL 2 or later" COPYING.LIB
lib libcroco-0.6.13 "GNU LGPL 2.1" COPYING.LIB
lib lcms2-2.20 "MIT" LICENSE
lib libmypaint-1.6.1 "ISC" COPYING
lib json-c-0.18 "MIT" COPYING
lib mypaint-brushes-2.0.2 "CC0 1.0" COPYING
lib tiff-4.7.1 "the libtiff licence" LICENSE.md
lib libwebp-1.6.0 "BSD-3-Clause" COPYING PATENTS
label="libjpeg 10" lib libjpeg-threads "the IJG licence" README
label="libarchive 3.8.11" lib libarchive-threads "BSD-2-Clause" COPYING
lib expat-2.7.3 "MIT" COPYING
label="liblzma of XZ Utils 5.8.4" lib xz-5.8.4 "0BSD" COPYING.0BSD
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
lib pixman-0.46.4 "MIT" COPYING
for x in libX11-1.8.14 libxcb-1.17.0 libXau-1.0.12 libXext-1.3.7 libXrender-0.9.13 libXfixes-6.0.2 libXi-1.8.4 libXrandr-1.5.5 libXcursor-1.2.3; do
  lib "$x" "MIT/X11" COPYING
done
musl="$(cut -d' ' -f1 "$repo/.cache/sysroot-threads/.built-from")"
tar -xzOf "$repo/.cache/toolchains/musl-$musl.tar.gz" "musl-$musl/COPYRIGHT" > "$stage/doc/libraries/musl.COPYRIGHT"
# This recipe and its files, and the recipes of the libraries OSSys wrote or changed something for.
install -m 644 -t "$stage/doc/ossys" "$here/build.sh" "$here/edit.py" "$here/stage.py" "$here/apart.py" "$here/plugins.py" "$here/pluginrc.ts" "$here/svg2png.ts" "$here/gimp-cc" "$here/meson.sh" \
  "$here/loaders.cache" "$here/svgloader.c" "$here/gimprc" "$(port gnuplot)/nofork.c" "$(port common)/logto.c" "$geany/staticdl.c" "$geany/plugins.ts"
mkdir -p "$stage/doc/ossys/appstream" "$stage/doc/ossys/gegl"
install -m 644 -t "$stage/doc/ossys/appstream" "$here/appstream/appstream.h" "$here/appstream/appstream.c"
install -m 644 -t "$stage/doc/ossys/gegl" "$(port gegl)"/{build.sh,ossys-modules.py,gegl-blur.c}
for r in babl json-glib librsvg exiv2 gexiv2 lcms2 libtiff libwebp libjpeg-threads libmypaint json-c mypaint-brushes libarchive-threads expat; do
  install -m 644 "$(port "$r")/build.sh" "$stage/doc/ossys/$r.build.sh"
done
cat > "$stage/doc/SOURCE" <<EOT
GIMP $version, as built for OSSys: the program $app/bin/gimp-3.2; ${#plugin_names[@]} of its plug-ins as one program,
$app/bin/gimp-plug-ins, to which each plug-in's place under lib/gimp/3.0/plug-ins is a
link (ossys/plugins.py says how, and which are left out); and in $app/etc and $app/share the
configuration and data GIMP's own install puts there, less what ossys/stage.py lists.

GIMP is free software under the GNU General Public License, version 3 or (at your option) any later version
(COPYING); its data is under the licences gimp-data.LICENSE names. OSSys's changes to GIMP are under GIMP's own
licence. You may have its complete source:

  The release:      $url
                    SHA-256 $sha
  OSSys's changes:  made by ossys/edit.py (python3 edit.py <the release's directory> <a program that renders an SVG
                    file to a PNG>), which says what each is for, and applied by ossys/build.sh (OSSys's
                    components/ossys-graphics/ports/gimp/build.sh, copied here), which gives the configuration and
                    says what is left out.
  Files of OSSys's own compiled into the program: ossys/appstream (GPL-3.0-or-later: a stand-in for AppStream, which
                    reads nothing), ossys/svgloader.c and ossys/staticdl.c (GPL-3.0-or-later and GPL-2.0-or-later:
                    the dlopen that finds GIMP's modules and librsvg's gdk-pixbuf loader, compiled in),
                    ossys/nofork.c (LGPL-2.1-or-later: a fork that fails), ossys/logto.c (BSD-3-Clause: the log
                    redirection).

Compiled for WebAssembly by OSSys's ossys-cc and ossys-c++ (clang and wasm-ld of wasi-sdk, with threads and
WebAssembly's exceptions, through ossys/gimp-cc), then Binaryen passes over the linked program: adapters for calls
through function pointers of the wrong type, as for every GTK program, and a check for signals in its loops. It is
statically linked with, each built by its recipe in OSSys (those of OSSys's own making or changing are in ossys/;
the GTK stack's are components/ossys-lgpl's ports), their licences in libraries/:
$linked  libc++ and libc++abi of LLVM $(sed -n 's/^version=//p' "$(port libcxx)/build.sh") (Apache-2.0 WITH LLVM-exception);
  musl $musl, the C library, with OSSys's port to wasm32, threaded (MIT: libraries/musl.COPYRIGHT);
  compiler-rt's builtins, from LLVM (Apache-2.0 WITH LLVM-exception).
EOT
note_linked gimp "$work" "$work/linked/gimp-3.2.extracted" "$work/linked/gimp-plug-ins.extracted"
mark_built gimp
echo "port: gimp $version -> $stage: ${#plugin_names[@]} plug-ins in one program of $(( $(stat -c %s "$stage/bin/gimp-plug-ins") / 1024 )) KiB; program $(( $(stat -c %s "$stage/bin/gimp-3.2") / 1024 )) KiB, data $(du -sk "$stage/share" "$stage/etc" | awk '{ n += $1 } END { print n }') KiB in $(find "$stage/share" "$stage/etc" -type f | wc -l) files"
