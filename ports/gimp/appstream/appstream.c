/* A stand-in for AppStream, for GIMP on OSSys (OSSys's own; GPL-3.0-or-later, as this component): appstream.h
 * beside this file says why. A metainfo file is never read, so there is never a component, and the functions that
 * would describe one have nothing to say. */
#include "appstream.h"

AsMetadata *as_metadata_new(void) { return g_object_new(G_TYPE_OBJECT, NULL); }

static gboolean refuse(GError **error) {
  g_set_error_literal(error, G_IO_ERROR, G_IO_ERROR_NOT_SUPPORTED, "An extension's description cannot be read on OSSys: this GIMP is built without AppStream");
  return FALSE;
}

gboolean as_metadata_parse_file(AsMetadata *metadata, GFile *file, AsFormatKind format, GError **error) {
  (void)metadata; (void)file; (void)format;
  return refuse(error);
}

gboolean as_metadata_parse_bytes(AsMetadata *metadata, GBytes *bytes, AsFormatKind format, GError **error) {
  (void)metadata; (void)bytes; (void)format;
  return refuse(error);
}

GPtrArray *as_metadata_get_components(AsMetadata *metadata) { (void)metadata; return NULL; }

AsComponentKind as_component_get_kind(AsComponent *component) { (void)component; return AS_COMPONENT_KIND_UNKNOWN; }
const gchar *as_component_kind_to_string(AsComponentKind kind) { return kind == AS_COMPONENT_KIND_ADDON ? "addon" : "unknown"; }
const gchar *as_component_get_id(AsComponent *component) { (void)component; return NULL; }
const gchar *as_component_get_name(AsComponent *component) { (void)component; return NULL; }
const gchar *as_component_get_summary(AsComponent *component) { (void)component; return NULL; }
const gchar *as_component_get_description(AsComponent *component) { (void)component; return NULL; }
GPtrArray *as_component_get_extends(AsComponent *component) { (void)component; return NULL; }
GPtrArray *as_component_get_releases(AsComponent *component) { (void)component; return NULL; }
GPtrArray *as_component_get_requires(AsComponent *component) { (void)component; return NULL; }
GPtrArray *as_component_get_screenshots(AsComponent *component) { (void)component; return NULL; }
GHashTable *as_component_get_custom(AsComponent *component) { (void)component; return NULL; }

AsScreenshotKind as_screenshot_get_kind(AsScreenshot *screenshot) { (void)screenshot; return AS_SCREENSHOT_KIND_UNKNOWN; }
AsImage *as_screenshot_get_image(AsScreenshot *screenshot, guint width, guint height) { (void)screenshot; (void)width; (void)height; return NULL; }
const gchar *as_screenshot_get_caption(AsScreenshot *screenshot) { (void)screenshot; return NULL; }
const gchar *as_image_get_url(AsImage *image) { (void)image; return NULL; }

const gchar *as_release_get_version(AsRelease *release) { (void)release; return NULL; }

AsRelationItemKind as_relation_get_item_kind(AsRelation *relation) { (void)relation; return AS_RELATION_ITEM_KIND_UNKNOWN; }
const gchar *as_relation_item_kind_to_string(AsRelationItemKind kind) { return kind == AS_RELATION_ITEM_KIND_ID ? "id" : "unknown"; }
const gchar *as_relation_get_value_str(AsRelation *relation) { (void)relation; return NULL; }
gboolean as_relation_version_compare(AsRelation *relation, const gchar *version, GError **error) { (void)relation; (void)version; (void)error; return TRUE; }
