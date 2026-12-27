# Shared by this component's recipes for GEGL and GIMP (OSSys's own; GPL-3.0-or-later). Source it after the base's
# lib.sh and components/ossys-lgpl/ports/gtk3/meson.sh: it gives a meson cross file like the GTK stack's but with
# gimp-cc and gimp-c++ (beside this file) as the compilers, so that every object is compiled for a program without
# Asyncify, and g_setup, which configures the meson project in the current directory with it.
gimp_port="$(port gimp)"
gcross="$ports/gimp-cross.ini"
sed -e "s|^c = .*|c = '$gimp_port/gimp-cc'|" -e "s|^cpp = .*|cpp = '$gimp_port/gimp-c++'|" "$cross" > "$gcross"
# g_setup <meson options...>: configure into _ossys, static, at -O2, for the prefix dev-threads. (Configure's checks
# link many small programs: without the loop pass.)
g_setup() {
  rm -rf _ossys
  OSSYS_CC_NOPOLL=1 quietly setup.log env -u CC -u AR -u RANLIB -u STRIP -u PKG_CONFIG "$meson" setup _ossys \
    --cross-file "$gcross" --prefix="$dev" --libdir=lib --buildtype=release -Doptimization=2 -Ddefault_library=static "$@"
}
# g_install: install what was built, only what is under the prefix (as m_build does).
g_install() {
  rm -rf _ossys/.stage
  quietly install.log "$meson" install -C _ossys --no-rebuild --destdir "$PWD/_ossys/.stage"
  cp -a "_ossys/.stage$dev/." "$dev/"
}
