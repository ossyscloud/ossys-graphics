# ossys-graphics

The graphics applications under the GPL, version 3: a component of OSSys. It
holds Inkscape, the vector drawing program (SVG), as the application
`Graphics/!Inkscape` and the command `inkscape`, with the libraries only it
needs so far (GSL, potrace) and a stand-in for the Boehm collector.

Licence: GPL-3.0-or-later. NOTICE says which files are under which licence;
OSSys's own files here (the recipes, the scripts, the applications and the
tests) are under GPL-3.0-or-later, as the component is.

Optional: an image built without it simply has none of its applications. It
builds on the base, on ossys-lgpl (the GTK stack, gtkmm and the libraries
beside it) and on ossys-gtk-apps (whose recipes for Boost and libxslt it runs).

## How it is built

`pnpm ports`, in the base, runs the recipes `component.json` lists under
`ports`, in that order, after the base's own and those of the components this
one needs; a recipe not listed is run by another that needs it (`gsl`,
`potrace` and `nogc` by `inkscape`). Each recipe sources the base's
`toolchains/ports/lib.sh` (through `OSSYS_ROOT`) and names another recipe, of
this component or any other, as `port <name>`, found along `OSSYS_PORTS_PATH`.
What a recipe installs goes into the base's cache (`.cache/ports`), as for the
base's own.

Inkscape is large (about 500 files of C++, some eight minutes on eight
processors), so its recipe builds it only when asked, `OSSYS_INKSCAPE=1` in the
environment or the base's `.env`, or once it has been built; without it the
recipe does nothing, and the image has no `!Inkscape` (`apps-need` in
`component.json` names, for each application, the file of the build's output
without which the image leaves it out).

The applications (`apps`, under `apps/` here, each at its place under /apps)
are packed into the image by the base's `pnpm image`, with what the recipes
stage for them.

## What Inkscape is here

Inkscape 1.4.4, one static program of about 32 MiB, with its own `share`
directory (icons, the interface's descriptions, palettes, templates, symbols,
markers, filters) beside it in the application, fetched as the program reads
it. In a window on the desktop it is an X program (GTK 3 under Xossys); with an
option that needs no window (`--export-type`, `--query-all`, `--actions` and
the rest) the command `inkscape` runs it without a display.

- No garbage collector: the Boehm collector has no port to OSSys, so Inkscape
  runs as it does with `_INKSCAPE_GC=disable`, and `ports/nogc` gives it the
  collector's entry points over the C library's allocator. What Inkscape would
  have left to the collector is freed only when the program ends.
- No extensions: they are Python programs that need lxml, which OSSys does not
  have, so they are not installed and the Extensions menu holds only the
  effects built into the program.
- Not built in: importing PDF (poppler), CorelDRAW, Visio and WordPerfect
  drawings, JPEG and other bitmaps but PNG, ImageMagick's bitmap effects,
  OpenMP, translations, the tutorials and examples, the icon themes other
  than the default.
- librsvg 2.40.21 is compiled into the program (its recipe builds it against
  the libcroco Inkscape carries), as gdk-pixbuf's loader for SVG: Inkscape's
  icons are SVG files, and OSSys's GTK stack has no such loader of its own.
- Two of Inkscape's defaults are changed: its window opens at three quarters
  of the desktop, not maximised, and its rendering cache is 64 MiB, not 512.
- A tablet's pressure does not reach X programs on OSSys, so the calligraphy
  and pencil tools draw as with a mouse. The clipboard shared with the desktop
  is text: objects copied in Inkscape paste in that Inkscape and do not reach
  the desktop's clipboard, text copied elsewhere pastes into a text object,
  and a picture copied elsewhere does not paste into it. A file
  dragged from the Filer does not drop on its window: use File ▸ Open or
  Import, or the Filer's "Open with Inkscape".

## Tests

Its own tests are in `tests/`: Vitest files (`*.test.ts`, the whole stack in
Node) and Playwright specs (`*.spec.ts`, the desktop in a browser). They import
the base's helpers only from `@ossys/test-kit` (the base's packages/test-kit),
so they are run from a base checkout, against the image as built there:

    pnpm components check ossys-graphics            # its Vitest files, and its specs in Chromium
    pnpm components check ossys-graphics --record   # the same; once they pass, `tested-with` in component.json

The base's `pnpm check` runs them when this component's files have changed,
and `pnpm check:full` always, in both browsers. The base's own tests do not
assume this component, and these are skipped where Inkscape has not been
built. `component.json`'s `tests` lists them all.

Here: `tests/export.test.ts` (a drawing exported to PNG and PDF with no
display, its objects' boxes queried, an action's edit), `tests/inkscape.spec.ts`
(the application started by the Filer on a drawing, the drawing shown, an
object deleted, the drawing saved; the welcome window).

## Corresponding source

What an OSSys image carries from this component is built from three things, which
together are its complete corresponding source, with the scripts that control its
compilation and installation:

- each program's upstream release, which its recipe (`ports/<name>/build.sh`) names by
  URL and SHA-256 and refuses in any other form (the application's `doc/SOURCE` repeats
  both, for Inkscape and for every library linked into it);
- this repository at the commit the base's `components.json` pins: the recipes, the
  patches, the files compiled with the programs, and the edits the recipes make in place;
- the base repository at the commit the image was built from: its `toolchains/` (`lib.sh`,
  `ossys-cc`, the C library's port, the scripts that pin the compilers) and the files of
  its own that recipes compile in, with the components this one needs at their commits.

Whoever distributes binaries built from this component (an image, or a site that serves
one: a browser fetching the image's files receives copies of them) must give those who
receive them that source, under the same licence. The way that suits every licence here
is to offer it from the same place as the binaries: copies of this repository and of the
base at their commits, and a copy of each release the recipes name, since those addresses
are third parties' and may change. For programs under version 3 of the GPL sent over a
network, that equivalent access from the same place (or from another server the
distributor makes sure stays available) is what the licence asks (GPL-3.0 section 6(d)).

## Where it lives

Its repository is named in the base's `components.json`, which pins the commit
the base is built with. In a checkout of the base it sits at
`components/ossys-graphics`, or `pnpm components fetch` puts it in
`.cache/components/ossys-graphics`.
