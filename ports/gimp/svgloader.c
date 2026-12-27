/* librsvg's gdk-pixbuf loader, as GIMP on OSSys has it (OSSys's own; GPL-3.0-or-later, as this component).
 *
 * GIMP's icons are SVG files, which GTK draws through gdk-pixbuf's loader for SVG: librsvg's, a module gdk-pixbuf
 * opens by the path its loaders.cache names. A static program opens no module, so librsvg and its loader are linked
 * in, lib/gdk-pixbuf/loaders.cache of the application names lib/gdk-pixbuf/libpixbufloader-svg.so (an empty file,
 * for GModule to find), and the program's dlopen (components/ossys-gtk-apps/ports/geany/staticdl.c) serves that
 * name from its table, which the recipe writes from the objects compiled in: the two entry points every loader
 * has, under the names the table is made from. components/ossys-lgpl's librsvg has them as rsvg_pixbuf_fill_*. */
extern void rsvg_pixbuf_fill_vtable(void *module);
extern void rsvg_pixbuf_fill_info(void *info);

void ossys_libpixbufloader_svg_fill_vtable(void *module) { rsvg_pixbuf_fill_vtable(module); }
void ossys_libpixbufloader_svg_fill_info(void *info) { rsvg_pixbuf_fill_info(info); }
