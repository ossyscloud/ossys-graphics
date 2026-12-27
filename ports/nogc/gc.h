/* gc.h: a stand-in for the Boehm-Demers-Weiser collector's header (OSSys's own; components/ossys-graphics/ports/nogc).
 *
 * bdwgc has no port to OSSys's WebAssembly (it finds roots by scanning the machine's stack and registers, which a
 * WebAssembly program cannot see). Inkscape allocates its XML nodes, their shared strings and its undo log from the
 * collector, and has a mode of its own, _INKSCAPE_GC=disable, in which the collector's allocator is malloc and
 * nothing is collected. This library gives the same behaviour to a program built against it whatever mode is asked
 * for: only the part of bdwgc's interface Inkscape names, with allocation by calloc, nothing ever collected, no
 * finalizer ever run and no disappearing link ever cleared. Memory the program hands back itself (GC_free) is freed.
 *
 * The declarations follow bdwgc 8.2's, so that code written for it compiles unchanged. */
#ifndef OSSYS_NOGC_GC_H
#define OSSYS_NOGC_GC_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define GC_VERSION_MAJOR 8
#define GC_VERSION_MINOR 2
#define GC_VERSION_MICRO 0
/* (Older spellings, which Inkscape's inkgc/gc.cpp tests.) */
#define GC_MAJOR_VERSION GC_VERSION_MAJOR
#define GC_MINOR_VERSION GC_VERSION_MINOR

typedef unsigned long GC_word;
typedef long GC_signed_word;
typedef void (*GC_finalization_proc)(void *obj, void *client_data);
typedef void (*GC_warn_proc)(char *msg, GC_word arg);

void GC_init(void);
#define GC_INIT() GC_init()

void GC_set_no_dls(int);
void GC_set_all_interior_pointers(int);
void GC_set_finalize_on_demand(int);
void GC_set_warn_proc(GC_warn_proc);

void *GC_malloc(size_t);
void *GC_malloc_atomic(size_t);
void *GC_malloc_uncollectable(size_t);
void *GC_malloc_atomic_uncollectable(size_t);
void GC_free(void *);
void *GC_base(void *);

void GC_register_finalizer_ignore_self(void *obj, GC_finalization_proc fn, void *cd, GC_finalization_proc *ofn, void **ocd);
int GC_general_register_disappearing_link(void **link, const void *obj);
int GC_unregister_disappearing_link(void **link);

size_t GC_get_heap_size(void);
size_t GC_get_free_bytes(void);
void GC_gcollect(void);
void GC_enable(void);
void GC_disable(void);

/* The debugging allocator's names: the same functions. */
#define GC_EXTRAS __FILE__, __LINE__
void *GC_debug_malloc(size_t, const char *file, int line);
void *GC_debug_malloc_atomic(size_t, const char *file, int line);
void *GC_debug_malloc_uncollectable(size_t, const char *file, int line);
void GC_debug_free(void *);
void GC_debug_register_finalizer_ignore_self(void *obj, GC_finalization_proc fn, void *cd, GC_finalization_proc *ofn, void **ocd);

#ifdef __cplusplus
}
#endif
#endif
