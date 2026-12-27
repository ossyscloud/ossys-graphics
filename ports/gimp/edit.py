#!/usr/bin/env python3
"""The changes OSSys's recipe makes to GIMP's build files and to a few of its sources (run by build.sh beside this
file, in a fresh copy of the release):  edit.py <source directory> <a program that renders an SVG file to a PNG>

GIMP's meson build takes for granted a build machine that can run what it builds and has GObject introspection, a
Python with PyGObject, gettext's tools and a GIMP already installed. Here it is cross-built, without introspection,
and its plug-ins are linked by the recipe into one program. Each change is checked: a release whose text differs
stops the recipe. The changes are to GIMP's files and under their licence (GPL-3.0-or-later); this script is OSSys's
own, GPL-3.0-or-later as this component.
"""
import re
import sys

root = sys.argv[1]


def edit(path, changes):
    full = root + "/" + path
    text = open(full, encoding="utf-8").read()
    for old, new, *count in changes:
        n = count[0] if count else 1
        if isinstance(old, re.Pattern):
            text, made = old.subn(new, text)
        else:
            made = text.count(old)
            text = text.replace(old, new)
        if made != n and n != -1:
            sys.exit("port: gimp: %s is not as expected (%d of %d): %r" % (path, made, n, old if isinstance(old, str) else old.pattern))
    open(full, "w", encoding="utf-8").write(text)


def block(text_start, text_end):
    """A pattern for everything from one line to another, the first of each."""
    return re.compile(re.escape(text_start) + r".*?" + re.escape(text_end), re.S)


edit("meson.build", [
    # No introspection: no gobject-introspection, no g-ir-compiler, and Python only to run the build's own scripts.
    ("gi                = dependency('gobject-introspection-1.0')", "gi                = no_dep"),
    ("g_ir_compiler = find_program('g-ir-compiler')", "g_ir_compiler = find_program('g-ir-compiler', required: false)"),
    (block("python = disabler()\n", "message('Found PyGObject: @0@'.format(pygobject_found.stdout().strip()))\n"),
     "python = pythonmod.find_installation('python3')\n"),
    # Whether Pango breaks Thai lines is not asked (the check runs a program; it only warns).
    (block("if cc.run(\'\'\'\n  #include <pango/pango.h>", "  warnings += thai_warning\nendif\n"), ""),
    # GLib's TLS backend is not asked after (the check runs a program).
    (block("if meson.is_cross_build() and not meson.can_run_host_binaries()\n    # Cross-compilation without run capability", "if not glib_networking_works\n"),
     "glib_networking_works = true\nif not glib_networking_works\n"),
    # Xmu is wanted by the screenshot plug-in alone, which is not built.
    ("xmu   = x11_target ? dependency('xmu')    : no_dep", "xmu   = no_dep"),
    ("  foreach header : [ 'X11/Xmu/WinUtil.h', 'X11/extensions/shape.h', ]", "  foreach header : [ 'X11/extensions/shape.h', ]"),
    ("  foreach function : [ 'XmuClientWindow', 'XShapeGetRectangles', ]", "  foreach function : [ 'XShapeGetRectangles', ]"),
    # libbz2 is wanted by the plug-in for compressed files alone, which is not built (there is no threaded libbz2).
    ("  bz2 = dependency('bzip2')", "  bz2 = no_dep"),
    # Poppler is wanted by the PDF import plug-in alone, which is not built.
    (block("poppler = [\n", "]\n"), "poppler = no_dep\n"),
    # shared-mime-info is the running system's affair, not the build's.
    ("    shared_mime_info = dependency('shared-mime-info')", "    shared_mime_info = no_dep"),
    # No translations (the build machine has no gettext), tests or documents.
    (re.compile(r"^subdir\('(po|po-libgimp|po-plug-ins|po-python|po-script-fu|po-tags|po-tips|extensions|app-tools|desktop|app/tests|libgimp/tests|docs|devel-docs)'\)\n", re.M), "", 14),
    # No GIMP of the build machine's is run: the one picture the release's build would have it render, the splash,
    # the recipe supplies.
    (block("  native_gimp_exe = find_program([gimpconsole_exe_name, gimpmain_exe_name],", "  gimp_run_env.set('GIMP_SELF_IN_BUILD', native_gimp_exe.full_path())\n"),
     "  gimp_run_env.set('GIMP_SELF_IN_BUILD', 'false')\n"),
])

# The splash picture is rendered, in GIMP's own build, by a GIMP of the build machine's from an XCF file: there is
# none here, so there is no splash (the application starts with --no-splash).
edit("gimp-data/images/meson.build", [
    (block("splash = custom_target('gimp-splash.png',", "                       install: true)\n"), ""),
])

# The default tags and the tips are XML files that GIMP's build passes through gettext to add their translations:
# without translations they are the files as written.
for name, po in (("tags", "potags_dir"), ("tips", "potips_dir")):
    xml = {"tags": "gimp-tags-default.xml", "tips": "gimp-tips.xml"}[name]
    edit("data/%s/meson.build" % name, [
        (block("i18n.merge_file(\n", "  po_dir: %s,\n" % po), "configure_file(\n  input : '%s.in',\n  output: '%s',\n  copy: true,\n" % (xml, xml)),
    ])

# The few pictures GIMP's build renders from SVG (its logo, two icons kept in the program) are rendered by a tool it
# builds for the build machine, on the build machine's GLib and librsvg: there are neither here. The recipe builds
# the same tool (gimp-data/tools/colorsvg2png.c) for OSSys instead and runs it in OSSys, behind a script whose
# path it gives as this script's second argument.
edit("gimp-data/meson.build", [
    (block("native_glib_minver = '2.2.0'\n", ", native: true)\n\n"), ""),
])
edit("gimp-data/tools/meson.build", [
    (block("colorsvg2png = executable('colorsvg2png',", "  install: false,\n)\n"), "colorsvg2png = find_program('%s')\n" % sys.argv[2]),
])

# ---- GIMP's C sources.

# A function declared as returning nothing where it is called and as returning a value where it is defined: on other
# machines that passes; a WebAssembly program with the two is not valid.
edit("app/gimp-log.h", [
    ("#define fnord(kosmoso)   void gimp_##kosmoso##bl_dialog(void);", "#define fnord(kosmoso)   gboolean gimp_##kosmoso##bl_dialog(void);"),
])

# The same of the image map plug-in's three parsers, each of which declares its scanner's restart as returning int
# (flex defines it as returning nothing): the call would stop the plug-in.
for kind in ("cern", "csim", "ncsa"):
    edit("plug-ins/imagemap/imap_%s.y" % kind, [
        ("extern int %s_restart(FILE *%s_in);" % (kind, kind), "extern void %s_restart(FILE *%s_in);" % (kind, kind)),
    ])

# What GIMP knows of its plug-ins (their procedures, menu entries, file types) it learns by starting each one and
# asking, and keeps in the user's pluginrc. Starting ninety programs takes a first start some tens of seconds here,
# so the application carries the answers (lib/gimp/3.0/pluginrc, which the recipe makes by running GIMP once, in
# OSSys on Node): read where the user has no pluginrc of their own. An entry is believed only while its plug-in's
# time of change is the one recorded; the application's files have the times of the image they are in, so an entry
# of the application's list is believed as it is, and takes the time its plug-in has.
edit("app/plug-in/gimppluginmanager-restore.c", [
    ("static GFile * gimp_plug_in_manager_get_pluginrc      (GimpPlugInManager    *manager);",
     "static gboolean ossys_system_pluginrc = FALSE;\n\n"
     "static GFile * gimp_plug_in_manager_get_pluginrc      (GimpPlugInManager    *manager);"),
    ("  rc_defs = plug_in_rc_parse (manager->gimp, pluginrc, &error);\n",
     "  rc_defs = plug_in_rc_parse (manager->gimp, pluginrc, &error);\n\n"
     "  if (! rc_defs && error && error->code == GIMP_CONFIG_ERROR_OPEN_ENOENT)\n"
     "    {\n"
     "      GFile *system_rc = gimp_installation_directory_file (\"lib\", \"gimp\", GIMP_PLUGIN_VERSION, \"pluginrc\", NULL);\n\n"
     "      g_clear_error (&error);\n"
     "      rc_defs = plug_in_rc_parse (manager->gimp, system_rc, &error);\n"
     "      ossys_system_pluginrc = rc_defs != NULL;\n"
     "      g_object_unref (system_rc);\n"
     "    }\n"),
    ("      g_slist_free (rc_defs);\n    }\n  else if (error)",
     "      g_slist_free (rc_defs);\n      ossys_system_pluginrc = FALSE;\n    }\n  else if (error)"),
    ("              (plug_in_def->mtime == ondisk_plug_in_def->mtime))\n            {\n",
     "              (plug_in_def->mtime == ondisk_plug_in_def->mtime || ossys_system_pluginrc))\n            {\n"
     "              if (ossys_system_pluginrc)\n"
     "                gimp_plug_in_def_set_mtime (plug_in_def, ondisk_plug_in_def->mtime);\n"),
])

# GIMP asks every plug-in again when the language is not the one it last ran in, and so at a first start, when it
# has no last language: a plug-in's menu entries are in the language it was asked in. The application's list was
# made in the only language this build has, so a first start has nothing to ask; a change of language still asks.
edit("app/app.c", [
    ("  gimp->query_all = (prev_language == NULL ||\n                     g_strcmp0 (prev_language, current_language) != 0);",
     "  gimp->query_all = (prev_language != NULL &&\n                     g_strcmp0 (prev_language, current_language) != 0);"),
])
