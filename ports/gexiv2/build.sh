#!/usr/bin/env bash
# gexiv2 0.14.6, Exiv2 behind GObject's types, as a static library for GIMP, whose metadata type is built on it.
# Unpatched. Licence: GPL-2.0-or-later (COPYING). .cache/ports/dev-threads; nothing in the image but its licence
# (GIMP's doc/). By its own meson build with gimp-cc and gimp-c++ (this component's ports/gimp), over this
# component's Exiv2; no introspection, Vala or Python bindings, tools, tests or documents.
source "${OSSYS_ROOT:?the base checkout: pnpm ports sets it}/toolchains/ports/lib.sh"
source "$(port gtk3)/meson.sh"
source "$(port gimp)/meson.sh"
"$(port exiv2)/build.sh"
m_up_to_date gexiv2 glib exiv2 "$gimp_port/gimp-cc" "$gimp_port/meson.sh" && [ -f "$dev/lib/libgexiv2.a" ] && exit 0

version=0.14.6
src="$(fetch "https://download.gnome.org/sources/gexiv2/0.14/gexiv2-$version.tar.xz" 606c28aaae7b1f3ef5c8eabe5e7dffd7c5a1c866d25b7671fb847fe287a72b8b)"
cd "$src"
g_setup -Dwrap_mode=nofallback -Dintrospection=false -Dvapi=false -Dpython3=false -Dtools=false -Dtests=false -Dgtk_doc=false
quietly build.log nice "$meson" compile -C _ossys -j 4
g_install
mark_built gexiv2
echo "port: gexiv2 $version (threads) -> $(( $(stat -c %s "$dev/lib/libgexiv2.a") / 1024 )) KiB"
