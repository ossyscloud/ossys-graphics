#!/usr/bin/env python3
"""What of GIMP's own install goes into the application on OSSys (run by build.sh beside this file; OSSys's own,
GPL-3.0-or-later as this component).

    stage.py targets <installed.json> <build>
        prints the files of the build directory that are to be staged and are made by the build (ninja's targets)

    stage.py copy <installed.json> <build> <prefix> <stage>
        copies every file to be staged from where GIMP's build has it (meson's own list of what it would install,
        `meson introspect --installed`) to its place under <stage>

GIMP's `meson install` is not run: it would first build every plug-in as a program of its own, where the recipe
makes one program of them (plugins.py). Staged are its configuration (etc/gimp/3.0) and its data (share/gimp/3.0), less what is left out
below.
"""
import json
import os
import shutil
import sys

# Left out, by the path under the prefix:
LEFT_OUT = (
    "share/gimp/3.0/scripts/",          # Script-Fu's scripts: there is no Script-Fu
    "share/gimp/3.0/icons/Legacy/",     # the icon theme of GIMP 2.8, 470 files: the Default theme is the one kept
    "share/gimp/3.0/brushes/Fun/",      # two novelty brushes, Wilber and the GEGL goat, 9 MB between them
    "share/gimp/3.0/file-raw/",         # the placeholders of the raw-photograph loaders (darktable, RawTherapee): not built
)
KEPT = ("etc/gimp/3.0/", "share/gimp/3.0/")


def staged(installed, build, prefix):
    build = os.path.abspath(build) + "/"
    for src, dst in sorted(json.load(open(installed)).items()):
        if not dst.startswith(prefix + "/"):
            continue
        rel = dst[len(prefix) + 1:]
        if not rel.startswith(KEPT) or rel.startswith(LEFT_OUT):
            continue
        yield src, rel, (src[len(build):] if src.startswith(build) else None)


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "targets":
        prefix = json.load(open(os.path.join(sys.argv[3], "meson-info/intro-buildoptions.json")))
        prefix = next(o["value"] for o in prefix if o["name"] == "prefix")
        for _, _, target in staged(sys.argv[2], sys.argv[3], prefix):
            if target:
                print(target)
    elif len(sys.argv) == 6 and sys.argv[1] == "copy":
        n = 0
        for src, rel, _ in staged(sys.argv[2], sys.argv[3], sys.argv[4]):
            if os.path.isdir(src):
                continue
            to = os.path.join(sys.argv[5], rel)
            os.makedirs(os.path.dirname(to), exist_ok=True)
            shutil.copyfile(src, to)
            n += 1
        if n < 500:
            sys.exit("port: gimp: only %d files of data to stage: the build's list is not as expected" % n)
    else:
        sys.exit(__doc__)
