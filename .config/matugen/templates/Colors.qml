pragma Singleton
import QtQuick

QtObject {
  readonly property color background: "{{colors.background.default.hex}}"
  readonly property color surface:    "{{colors.surface_container.default.hex}}"
  readonly property color surfaceAlt: "{{colors.surface_container_high.default.hex}}"
  readonly property color text:       "{{colors.on_surface.default.hex}}"
  readonly property color textMuted:  "{{colors.on_surface_variant.default.hex}}"
  readonly property color primary:    "{{colors.primary.default.hex}}"
  readonly property color onprimary:  "{{colors.on_primary.default.hex}}"
  readonly property color secondary:  "{{colors.secondary.default.hex}}"
  readonly property color border:     "{{colors.outline_variant.default.hex}}"
}
