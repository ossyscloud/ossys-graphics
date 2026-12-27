/* The gdk-pixbuf loader compiled into Inkscape on OSSys (OSSys's own; GPL-3.0-or-later, as this component): the
 * table that OSSys's staticdl.c (components/ossys-gtk-apps/ports/geany), this program's dlopen and dlsym, serves it
 * from.
 *
 * Inkscape's icons are SVG files, which GTK draws through gdk-pixbuf's loader for SVG: librsvg's, a module
 * gdk-pixbuf opens by the path its loaders.cache names. A static program opens no module, so librsvg and its loader
 * are linked in (build.sh: components/ossys-lgpl's library), lib/gdk-pixbuf/loaders.cache of the application names
 * lib/gdk-pixbuf/libpixbufloader-svg.so (an empty file, for GModule to find), and the dlopen of that name gives
 * the entry below, with the two entry points every loader has. */
struct ossys_plugin_symbol { const char *name; void *address; };
struct ossys_plugin { const char *name; const struct ossys_plugin_symbol *symbols; };

/* (Declared as io-svg.c defines them, but for the types of their arguments, which are gdk-pixbuf's own, and under
 * the names components/ossys-lgpl's librsvg gives them.) */
extern void rsvg_pixbuf_fill_vtable(void *module);
extern void rsvg_pixbuf_fill_info(void *info);

static const struct ossys_plugin_symbol svg[] = {
  { "fill_vtable", (void *)&rsvg_pixbuf_fill_vtable },
  { "fill_info", (void *)&rsvg_pixbuf_fill_info },
  { 0, 0 },
};

const struct ossys_plugin ossys_plugins[] = {
  { "libpixbufloader-svg", svg },
  { 0, 0 },
};
