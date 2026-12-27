/* The first object of Inkscape's link on OSSys (OSSys's own; GPL-3.0-or-later, as this component).
 *
 * GObject sets its type system up in a constructor (gobject_init, in gtype.c), which in a shared libgobject runs
 * when the library is loaded, before anything of the program. Here GLib is a static library, and the linker runs
 * constructors in the order the objects came into the link: Inkscape's own, whose static objects register types,
 * came before gtype.o, and the program stopped at its first ("g_type_register_static: assertion failed:
 * (static_quark_type_flags)"). This object names a function of gtype.c, and ink-cc puts it, then libgobject and
 * libglib, at the head of the link, so gtype.o is the first object with a constructor. (gobject_init sets GLib up
 * itself.) */
#include <glib-object.h>

GType (*const ossys_gobject_first)(void) = g_type_fundamental_next;
