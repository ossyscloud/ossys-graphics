/* gegl-blur <in.png> <out.png> [std-dev]: one GEGL graph run with no display (OSSys's own; GPL-3.0-or-later, as
 * this component): load a PNG, blur it (gegl:gaussian-blur), save it as a PNG, and say how long the graph took.
 * The recipe's proof that GEGL and babl work as built (their operations and conversions compiled in), and the
 * program the component's test runs. */
#include <gegl.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
  if (argc < 3) {
    fprintf(stderr, "usage: gegl-blur <in.png> <out.png> [std-dev]\n");
    return 2;
  }
  double dev = argc > 3 ? atof(argv[3]) : 4.0;
  gegl_init(&argc, &argv);
  guint n_ops = 0;
  g_free(gegl_list_operations(&n_ops));
  GeglNode *graph = gegl_node_new();
  GeglNode *load = gegl_node_new_child(graph, "operation", "gegl:png-load", "path", argv[1], NULL);
  GeglNode *blur = gegl_node_new_child(graph, "operation", "gegl:gaussian-blur", "std-dev-x", dev, "std-dev-y", dev, NULL);
  GeglNode *save = gegl_node_new_child(graph, "operation", "gegl:png-save", "path", argv[2], "bitdepth", 8, NULL);
  gegl_node_link_many(load, blur, save, NULL);
  GeglRectangle box = gegl_node_get_bounding_box(load);
  gint64 t0 = g_get_monotonic_time();
  gegl_node_process(save);
  gint64 t1 = g_get_monotonic_time();
  double megapixels = box.width * (double)box.height / 1e6;
  gint threads = 0;
  g_object_get(gegl_config(), "threads", &threads, NULL);
  printf("operations %u\nsize %dx%d\nseconds %.3f\nseconds-per-megapixel %.3f\nthreads %d\n", n_ops, box.width, box.height,
         (t1 - t0) / 1e6, megapixels > 0 ? (t1 - t0) / 1e6 / megapixels : 0.0, threads);
  g_object_unref(graph);
  gegl_exit();
  return 0;
}
