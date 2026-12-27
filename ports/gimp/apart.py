#!/usr/bin/env python3
"""Compiles one of GIMP's modules or plug-ins for linking into a program with others (run by build.sh beside this
file; OSSys's own, GPL-3.0-or-later as this component).

    apart.py <build> <out> <name> <source>...

Each of GIMP's modules is a shared library and each plug-in a program, and their globals have the same names from
one to the next (every plug-in has a main, most a run and a query). To be linked into one program each is compiled
twice, as the tree's other programs with plugins compiled in are (components/ossys-gtk-apps/ports/geany): once as
it is, to learn the globals its objects define (plugins.ts of that recipe reads them), and again with a header
that renames each to ossys_<name>_<global>. The commands are meson's own for each file (the build directory's
compile_commands.json: <source> is a path under GIMP's source directory), the output moved. The objects are left
in <out>/<name>/, with the header; their paths are printed.
"""
import json
import os
import re
import shlex
import subprocess
import sys


def main():
    build, out, name, *sources = sys.argv[1:]
    build = os.path.abspath(build)
    ident = re.sub(r"[^A-Za-z0-9_]", "_", name)
    to = os.path.join(os.path.abspath(out), name)
    os.makedirs(to, exist_ok=True)
    commands = {}
    for entry in json.load(open(os.path.join(build, "compile_commands.json"))):
        commands[os.path.normpath(os.path.join(entry["directory"], entry["file"]))] = entry
    top = os.path.dirname(build)
    rename = os.path.join(to, "rename.h")
    open(rename, "w").close()
    names_tool = [os.environ.get("NODE", "node"), os.path.join(os.environ["GEANY_PORT"], "plugins.ts"), "names"]
    objects = []
    for attempt in ("learn", "rename"):
        objects = []
        for source in sources:
            path = os.path.normpath(os.path.join(top, source))
            # (A file meson generates, such as a plug-in's resources, is under the build directory.)
            entry = commands.get(path) or commands.get(os.path.normpath(os.path.join(build, source)))
            if not entry:
                sys.exit("port: gimp: meson has no compile command for %s" % source)
            words, keep, skip = shlex.split(entry["command"]), [], False
            for w in words:
                if skip:
                    skip = False
                elif w in ("-o", "-MQ", "-MF"):
                    skip = True
                elif w != "-MD":
                    keep.append(w)
            obj = os.path.join(to, re.sub(r"[^A-Za-z0-9_.-]", "_", source)[:-2].rstrip(".") + ".o")
            run = subprocess.run(keep + ["-w", "-include", rename, "-o", obj], cwd=entry["directory"], capture_output=True, text=True)
            if run.returncode:
                sys.exit("port: gimp: %s did not compile:\n%s" % (source, run.stderr[-3000:]))
            objects.append(obj)
        if attempt == "learn":
            names = subprocess.run(names_tool + objects, check=True, capture_output=True, text=True).stdout.split()
            with open(rename, "w") as h:
                h.write("/* Written by OSSys's recipe for GIMP (apart.py): the globals of %s, renamed apart. */\n" % name)
                for n in names:
                    # (A program's main is in its object under the name clang gives one with arguments.)
                    n = "main" if n == "__main_argc_argv" else n
                    h.write("#define %s ossys_%s_%s\n" % (n, ident, n))
    print(" ".join(objects))


if __name__ == "__main__":
    main()
