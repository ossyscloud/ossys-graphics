#!/usr/bin/env python3
"""GIMP's plug-ins as one program on OSSys (run by build.sh beside this file; OSSys's own, GPL-3.0-or-later as this
component).

    plugins.py list <targets.json> <source directory>
        prints a line for each plug-in to build, "<name> <source>..." (sources as apart.py takes them), from meson's
        own description of the build (`meson introspect --targets`): every program it would install among the
        plug-ins, less those left out below

    plugins.py main <out.c> <name>...
        writes the program's main: it runs the plug-in whose name it was started by

Each of GIMP's plug-ins is a program of its own, linked with GTK, GEGL and libgimp: 20 MB each here, where a
program is linked statically, and about a hundred of them. They are one program instead, bin/gimp-plug-ins; each
plug-in's place under lib/gimp/3.0/plug-ins holds a link to it, which is what GIMP finds, asks and starts, and the
name it starts it by chooses the plug-in. Each is compiled apart (apart.py), its main renamed with its other
globals.
"""
import json
import re
import sys

LEFT_OUT = {
    "mail": "sends a picture by sendmail, which there is none of",
    "web-browser": "opens a web page in the desktop's browser through xdg-open or GIO's handlers, which are not here",
    "help": "finds a page of GIMP's manual, which is not installed and could not be shown",
    "screenshot": "takes the X root window, which the desktop's X service, rootless, does not have",
    "file-pdf-load": "needs poppler",
    "file-darktable": "starts darktable to read a camera's raw file",
    "file-rawtherapee": "starts RawTherapee",
    "file-another-rawtherapee": "starts ART",
    "file-raw-placeholder": "says that no raw loader is installed, for each raw format: left out with the loaders",
    "file-compressor": "needs bzip2's library, which has no recipe for programs with threads (so no .xcf.gz, .xcf.bz2, .xcf.xz)",
    "file-desktop-link": "follows a .desktop file's link, which OSSys has none of",
}


def ident(name):
    return re.sub(r"[^A-Za-z0-9_]", "_", name)


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "list":
        top = sys.argv[3].rstrip("/") + "/"
        n = 0
        for t in json.load(open(sys.argv[2])):
            if t["type"] != "executable" or not any("/plug-ins/" in f for f in t.get("install_filename", [])) or t["name"] in LEFT_OUT:
                continue
            sources = [s[len(top):] if s.startswith(top) else s for g in t["target_sources"]
                       for s in g.get("sources", []) + g.get("generated_sources", []) if s.endswith(".c")]
            print(t["name"], *sources)
            n += 1
        if n < 80:
            sys.exit("port: gimp: only %d plug-ins in meson's description: it is not as expected" % n)
    elif len(sys.argv) >= 4 and sys.argv[1] == "main":
        names = sorted(sys.argv[3:])
        with open(sys.argv[2], "w") as f:
            f.write("/* Written by OSSys's recipe for GIMP (plugins.py, which says why): GIMP's plug-ins as one program. */\n")
            f.write("#include <stdio.h>\n#include <string.h>\n\n")
            for n in names:
                f.write("int ossys_%s_main(int argc, char **argv);\n" % ident(n))
            f.write("\nstatic const struct { const char *name; int (*main)(int, char **); } plugins[] = {\n")
            for n in names:
                f.write('  { "%s", ossys_%s_main },\n' % (n, ident(n)))
            f.write("""};

int main(int argc, char **argv) {
  const char *name = argc > 0 && argv[0] ? argv[0] : "";
  const char *slash = strrchr(name, '/');
  if (slash) name = slash + 1;
  for (unsigned i = 0; i < sizeof plugins / sizeof *plugins; i++)
    if (strcmp(name, plugins[i].name) == 0) return plugins[i].main(argc, argv);
  fprintf(stderr, "gimp-plug-ins: GIMP's plug-ins, each run by GIMP under its own name (lib/gimp/3.0/plug-ins); '%s' is none of them\\n", name);
  return 2;
}
""")
    else:
        sys.exit(__doc__)
