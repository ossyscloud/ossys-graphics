/* A stand-in for the Boehm-Demers-Weiser collector (OSSys's own; gc.h beside this file says what and why): the
 * collector's allocator on calloc, with nothing collected.
 *
 * It keeps count of what it has handed out and not been given back, which GC_get_heap_size returns (Inkscape's
 * Memory dialog shows it). With OSSYS_NOGC_REPORT set in the environment the count is written to standard error
 * as the program ends: how much a session left for a collector that is not there. */
#include "gc.h"

#include <malloc.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>

static atomic_size_t held, blocks;

static void report(void)
{
	fprintf(stderr, "nogc: %zu bytes in %zu blocks were never freed\n", (size_t)atomic_load(&held), (size_t)atomic_load(&blocks));
}

void GC_init(void)
{
	static atomic_flag once = ATOMIC_FLAG_INIT;

	if (!atomic_flag_test_and_set(&once) && getenv("OSSYS_NOGC_REPORT"))
		atexit(report);
}

void GC_set_no_dls(int v) { (void)v; }
void GC_set_all_interior_pointers(int v) { (void)v; }
void GC_set_finalize_on_demand(int v) { (void)v; }
void GC_set_warn_proc(GC_warn_proc p) { (void)p; }

/* (Zeroed, as the collector's memory is.) */
void *GC_malloc(size_t n)
{
	void *p = calloc(1, n ? n : 1);

	if (p) {
		atomic_fetch_add(&held, malloc_usable_size(p));
		atomic_fetch_add(&blocks, 1);
	}
	return p;
}

void *GC_malloc_atomic(size_t n) { return GC_malloc(n); }
void *GC_malloc_uncollectable(size_t n) { return GC_malloc(n); }
void *GC_malloc_atomic_uncollectable(size_t n) { return GC_malloc(n); }

void GC_free(void *p)
{
	if (!p)
		return;
	atomic_fetch_sub(&held, malloc_usable_size(p));
	atomic_fetch_sub(&blocks, 1);
	free(p);
}

/* No block is known by an address inside it, as in Inkscape's own mode without a collector. */
void *GC_base(void *p) { (void)p; return NULL; }

/* No finalizer is kept, since none would ever run; there was none before. */
void GC_register_finalizer_ignore_self(void *obj, GC_finalization_proc fn, void *cd, GC_finalization_proc *ofn, void **ocd)
{
	(void)obj; (void)fn; (void)cd;
	if (ofn)
		*ofn = NULL;
	if (ocd)
		*ocd = NULL;
}

int GC_general_register_disappearing_link(void **link, const void *obj) { (void)link; (void)obj; return 0; }
int GC_unregister_disappearing_link(void **link) { (void)link; return 0; }

size_t GC_get_heap_size(void) { return atomic_load(&held); }
size_t GC_get_free_bytes(void) { return 0; }
void GC_gcollect(void) {}
void GC_enable(void) {}
void GC_disable(void) {}

void *GC_debug_malloc(size_t n, const char *file, int line) { (void)file; (void)line; return GC_malloc(n); }
void *GC_debug_malloc_atomic(size_t n, const char *file, int line) { (void)file; (void)line; return GC_malloc(n); }
void *GC_debug_malloc_uncollectable(size_t n, const char *file, int line) { (void)file; (void)line; return GC_malloc(n); }
void GC_debug_free(void *p) { GC_free(p); }

void GC_debug_register_finalizer_ignore_self(void *obj, GC_finalization_proc fn, void *cd, GC_finalization_proc *ofn, void **ocd)
{
	GC_register_finalizer_ignore_self(obj, fn, cd, ofn, ocd);
}
