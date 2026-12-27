#!/usr/bin/env python3
"""GEGL's operations compiled into the library, for OSSys (run by build.sh beside this file).

    ossys-modules.py patch <geglmodule.c> <geglmoduledb.c>
        changes the two files in place: a module is an entry of the table gegl_ossys_modules, found by its name,
        not a file opened with GModule, and the modules listed are the table's, not a directory's. (The changes
        are to GEGL's files and under its licence, LGPL-3.0-or-later.)

    ossys-modules.py plan <source> <build> <objects>
        writes <objects>/ossys-modules.c (the table) and each module's list of operations
        (<objects>/module_<name>.c, by GEGL's own tools/gen-loader.py), and prints the compile commands, one
        a line: every operation's file, with the flags GEGL's build gave the library's own files.

This file is OSSys's own, GPL-3.0-or-later as this component.
"""
import json
import os
import re
import shlex
import subprocess
import sys

# The modules: name, directory under operations/ (or beside it), whether its list of operations is generated
# (GEGL_OP_BUNDLE) or its own (transform's module.c), and the files where the directory's meson.build is not
# simply a list of them.
EXTERNAL = [
    "ppm-load.c", "ppm-save.c", "npy-save.c", "vector-fill.c", "rgbe-load.c", "rgbe-save.c", "gif-load.c", "text.c",
    "path.c", "vector-stroke.c", "npd.c", "png-load.c", "png-save.c", "jpg-load.c", "jpg-save.c", "pixbuf.c",
    "save-pixbuf.c", "lcms-from-profile.c",
]
MODULES = [
    ("common", "operations/common", True, None),
    ("common_cxx", "operations/common-cxx", True, None),
    ("common_gpl3", "operations/common-gpl3+", True, None),
    ("core", "operations/core", True, None),
    ("generated", "operations/generated", True, None),
    ("transform", "operations/transform", False, None),
    ("seamless_clone", "operations/seamless-clone", True, ["seamless-clone.c", "seamless-clone-compose.c"]),
    ("external", "operations/external", True, EXTERNAL),
]

MODULE_C = '''
/* OSSys: the operations are compiled into the library (ossys-modules.c, written by OSSys's recipe, has the table
 * of their modules), so a module is not a file opened with GModule but an entry of that table, found by the name
 * it was listed under. */
struct gegl_ossys_module
{
  const char           *name;
  const GeglModuleInfo *(*query) (GTypeModule *module);
  gboolean              (*register_module) (GTypeModule *module);
};
extern const struct gegl_ossys_module gegl_ossys_modules[];

static GModule *
gegl_ossys_module_open (const gchar *filename,
                        gint         flags)
{
  const struct gegl_ossys_module *m;

  (void) flags;
  for (m = gegl_ossys_modules; m->name; m++)
    if (! strcmp (m->name, filename))
      return (GModule *) m;
  return NULL;
}

static gboolean
gegl_ossys_module_symbol (GModule     *module,
                          const gchar *name,
                          gpointer    *symbol)
{
  const struct gegl_ossys_module *m = (const struct gegl_ossys_module *) module;

  *symbol = ! strcmp (name, "gegl_module_query") ? (gpointer) m->query : (gpointer) m->register_module;
  return TRUE;
}

#define g_module_open   gegl_ossys_module_open
#define g_module_symbol gegl_ossys_module_symbol
#define g_module_close(module) ((void) (module))
#define g_module_error() "not a module compiled into this library"
'''

DB_OLD = '''  if (g_module_supported ())
  {
    GeglModule   *module;
    gboolean load_inhibit;

    gegl_datafiles_read_directories (module_path,
                                     G_FILE_TEST_EXISTS,
                                     gegl_module_db_module_search,
                                     db);
'''
DB_NEW = '''  /* OSSys: the modules are those compiled into the library (geglmodule.c), listed once, whatever the path. */
  if (! db->modules)
  {
    GeglModule   *module;
    gboolean load_inhibit;
    const struct gegl_ossys_module { const char *name; void *query; void *register_module; } *m;
    extern const struct gegl_ossys_module gegl_ossys_modules[];

    (void) gegl_module_db_module_search;
    for (m = gegl_ossys_modules; m->name; m++)
      db->to_load = g_list_append (db->to_load, g_strdup (m->name));
'''


def patch(module_c, db_c):
    text = open(module_c).read()
    anchor = '#include "geglmodule.h"\n'
    if text.count(anchor) != 1 or "g_module_open (module->filename, 0)" not in text:
        sys.exit("port: gegl: geglmodule.c is not as expected")
    open(module_c, "w").write(text.replace(anchor, anchor + MODULE_C))
    text = open(db_c).read()
    if text.count(DB_OLD) != 1:
        sys.exit("port: gegl: geglmoduledb.c is not as expected")
    open(db_c, "w").write(text.replace(DB_OLD, DB_NEW))


def flags_of(build, source_suffix):
    """The compiler and flags meson gave a file of the library's (the first whose name ends so)."""
    for entry in json.load(open(os.path.join(build, "compile_commands.json"))):
        if entry["file"].endswith(source_suffix):
            words = shlex.split(entry["command"])
            keep, skip = [], False
            for w in words:
                if skip:
                    skip = False
                elif w in ("-o", "-MQ", "-MF"):
                    skip = True
                elif w in ("-c", "-MD") or w.endswith(source_suffix) or w.startswith("-W"):
                    pass
                elif w.startswith("-I") and not os.path.isabs(w[2:]):
                    keep.append("-I" + os.path.normpath(os.path.join(entry["directory"], w[2:])))
                else:
                    keep.append(w)
            return keep
    sys.exit("port: gegl: no compile command for " + source_suffix)


def plan(src, build, objects):
    src, build, objects = (os.path.abspath(p) for p in (src, build, objects))
    pkg = os.environ.get("pkgconfig") or os.path.join(os.environ["OSSYS_ROOT"], ".cache/ports/gtk3-pkg-config")
    libs = subprocess.run([pkg, "--cflags", "libpng16", "libjpeg", "lcms2", "pangocairo", "gdk-pixbuf-2.0", "cairo", "json-glib-1.0"],
                          check=True, capture_output=True, text=True).stdout.split()
    own = ["-I" + os.path.join(src, d) for d in
           ("operations", "operations/utils", "seamless-clone", "subprojects/poly2tri-c", "libs/rgbe", "libs", "libs/npd", "libs/ctx", "libs/ctx/libgegl_ctx", "subprojects/libnsgif")]
    own += ["-I" + os.path.join(build, d) for d in ("operations", "operations/opencl")]
    c_flags = flags_of(build, "gegl/gegl-init.c")
    # (The library itself has no C++: the operations in C++ are given the same flags, by gimp-c++.)
    cxx_flags = [os.path.join(os.path.dirname(c_flags[0]), "gimp-c++")] + [f for f in c_flags[1:] if not f.startswith("-std=")] + ["-std=gnu++17"]
    table = ["/* Written by OSSys's recipe for GEGL (components/ossys-graphics/ports/gegl): the modules of operations compiled in. */",
             "#include <stddef.h>", "struct gegl_ossys_module { const char *name; void *(*query) (void *module); int (*register_module) (void *module); };"]
    rows = []
    for name, directory, generated, files in MODULES:
        d = os.path.join(src, directory)
        if files is None:
            listed = re.findall(r"'([\w+-]+\.(?:c|cc|cpp))'", open(os.path.join(d, "meson.build")).read())
            files = [f for f in dict.fromkeys(listed) if os.path.isfile(os.path.join(d, f))]
        paths = [os.path.join(d, f) for f in files]
        missing = [p for p in paths if not os.path.isfile(p)]
        if missing or not paths:
            sys.exit("port: gegl: operations not found: " + " ".join(missing or [directory]))
        rename = ["-Dgegl_module_query=gegl_ossys_%s_query" % name, "-Dgegl_module_register=gegl_ossys_%s_register" % name]
        if generated:
            loader = os.path.join(objects, "module_%s.c" % name)
            with open(loader, "w") as out:
                subprocess.run([sys.executable, os.path.join(src, "tools/gen-loader.py")] + paths, check=True, stdout=out)
            paths.append(loader)
            rename.append("-DGEGL_OP_BUNDLE")
        for p in paths:
            flags = c_flags if p.endswith(".c") else cxx_flags
            obj = os.path.join(objects, "%s--%s.o" % (name, os.path.splitext(os.path.basename(p))[0]))
            print(shlex.join(flags + ["-w", "-I" + d] + own + libs + rename + ["-c", p, "-o", obj]))
        table.append("extern void *gegl_ossys_%s_query (void *module); extern int gegl_ossys_%s_register (void *module);" % (name, name))
        rows.append('  { "%s", gegl_ossys_%s_query, gegl_ossys_%s_register },' % (name, name, name))
    # (What several operations share, in no module.)
    utils = os.path.join(src, "operations/utils/gegl-op-utils-gio.c")
    print(shlex.join(c_flags + ["-w"] + own + libs + ["-c", utils, "-o", os.path.join(objects, "utils--gegl-op-utils-gio.o")]))
    table += ["const struct gegl_ossys_module gegl_ossys_modules[] = {"] + rows + ["  { NULL, NULL, NULL }", "};"]
    table_c = os.path.join(objects, "ossys-modules.c")
    open(table_c, "w").write("\n".join(table) + "\n")
    print(shlex.join([c_flags[0], "-pthread", "-O2", "-Wall", "-Werror", "-c", table_c, "-o", os.path.join(objects, "ossys-modules.o")]))


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "patch":
        patch(sys.argv[2], sys.argv[3])
    elif len(sys.argv) == 5 and sys.argv[1] == "plan":
        plan(*sys.argv[2:])
    else:
        sys.exit(__doc__)
