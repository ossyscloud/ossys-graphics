/* A stand-in for AppStream, for GIMP on OSSys (OSSys's own; GPL-3.0-or-later, as this component).
 *
 * GIMP reads an extension's description (its metainfo file) with the AppStream library, and its build will not
 * do without one. AppStream has no port here (it stands on libxmlb, libyaml, curl and systemd's ways), and nothing
 * but extensions needs it: this gives GIMP the few types and functions it names, with a reader that reads nothing,
 * so an extension is refused with a plain message ("cannot be read on OSSys") and GIMP is otherwise whole. The
 * names are AppStream's (of its 0.16 interface), so that GIMP's source is not changed. */
#ifndef OSSYS_APPSTREAM_H
#define OSSYS_APPSTREAM_H

#include <gio/gio.h>

G_BEGIN_DECLS

#define AS_MAJOR_VERSION 0
#define AS_MINOR_VERSION 16
#define AS_MICRO_VERSION 1
#define AS_CHECK_VERSION(major, minor, micro) \
  (AS_MAJOR_VERSION > (major) || (AS_MAJOR_VERSION == (major) && (AS_MINOR_VERSION > (minor) || (AS_MINOR_VERSION == (minor) && AS_MICRO_VERSION >= (micro)))))

typedef GObject AsMetadata;
typedef GObject AsComponent;
typedef GObject AsScreenshot;
typedef GObject AsImage;
typedef GObject AsRelease;
typedef GObject AsRelation;

typedef enum { AS_FORMAT_KIND_UNKNOWN, AS_FORMAT_KIND_XML, AS_FORMAT_KIND_YAML } AsFormatKind;
typedef enum { AS_COMPONENT_KIND_UNKNOWN, AS_COMPONENT_KIND_GENERIC, AS_COMPONENT_KIND_DESKTOP_APP, AS_COMPONENT_KIND_ADDON = 4 } AsComponentKind;
typedef enum { AS_SCREENSHOT_KIND_UNKNOWN, AS_SCREENSHOT_KIND_DEFAULT, AS_SCREENSHOT_KIND_EXTRA } AsScreenshotKind;
typedef enum { AS_RELATION_ITEM_KIND_UNKNOWN, AS_RELATION_ITEM_KIND_ID } AsRelationItemKind;

AsMetadata        *as_metadata_new                 (void);
gboolean           as_metadata_parse_file          (AsMetadata *metadata, GFile *file, AsFormatKind format, GError **error);
gboolean           as_metadata_parse_bytes         (AsMetadata *metadata, GBytes *bytes, AsFormatKind format, GError **error);
GPtrArray         *as_metadata_get_components      (AsMetadata *metadata);

AsComponentKind    as_component_get_kind           (AsComponent *component);
const gchar       *as_component_kind_to_string     (AsComponentKind kind);
const gchar       *as_component_get_id             (AsComponent *component);
const gchar       *as_component_get_name           (AsComponent *component);
const gchar       *as_component_get_summary        (AsComponent *component);
const gchar       *as_component_get_description    (AsComponent *component);
GPtrArray         *as_component_get_extends        (AsComponent *component);
GPtrArray         *as_component_get_releases       (AsComponent *component);
GPtrArray         *as_component_get_requires       (AsComponent *component);
GPtrArray         *as_component_get_screenshots    (AsComponent *component);
GHashTable        *as_component_get_custom         (AsComponent *component);

AsScreenshotKind   as_screenshot_get_kind          (AsScreenshot *screenshot);
AsImage           *as_screenshot_get_image         (AsScreenshot *screenshot, guint width, guint height);
const gchar       *as_screenshot_get_caption       (AsScreenshot *screenshot);
const gchar       *as_image_get_url                (AsImage *image);

const gchar       *as_release_get_version          (AsRelease *release);

AsRelationItemKind as_relation_get_item_kind       (AsRelation *relation);
const gchar       *as_relation_item_kind_to_string (AsRelationItemKind kind);
const gchar       *as_relation_get_value_str       (AsRelation *relation);
gboolean           as_relation_version_compare     (AsRelation *relation, const gchar *version, GError **error);

G_END_DECLS

#endif
