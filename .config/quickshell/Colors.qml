pragma Singleton
import QtQuick
import QtCore
import Quickshell.Io

QtObject {
  id: root

  property bool _ready: false

  property color background: "#13140d"
  property color surface:    "#202018"
  property color surfaceAlt: "#2a2b22"
  property color text:       "#e5e3d6"
  property color textMuted:  "#c8c7b7"
  property color primary:    "#c3cd7c"
  property color onprimary:  "#2d3400"
  property color secondary:  "#c7c9a7"
  property color border:     "#47483b"

  Behavior on background { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on surface    { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on surfaceAlt { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on text       { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on textMuted  { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on primary    { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on onprimary  { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on secondary  { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }
  Behavior on border     { enabled: root._ready; ColorAnimation { duration: 500; easing.type: Easing.InOutCubic } }

  readonly property string colorsPath:
    StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "")
    + "/.cache/quickshell_colors.json"

  function applyJson(raw: string): void {
    const trimmed = (raw || "").trim()
    if (!trimmed)
      return
    try {
      const data = JSON.parse(trimmed)
      const isHex = (v) => typeof v === "string" && /^#[0-9a-fA-F]{6,8}$/.test(v)
      if (isHex(data.background)) root.background = data.background
      if (isHex(data.surface))    root.surface    = data.surface
      if (isHex(data.surfaceAlt)) root.surfaceAlt = data.surfaceAlt
      if (isHex(data.text))       root.text       = data.text
      if (isHex(data.textMuted))  root.textMuted  = data.textMuted
      if (isHex(data.primary))    root.primary    = data.primary
      if (isHex(data.onprimary))  root.onprimary  = data.onprimary
      if (isHex(data.secondary))  root.secondary  = data.secondary
      if (isHex(data.border))     root.border     = data.border
      if (!root._ready)
        Qt.callLater(() => { root._ready = true })
    } catch (e) {}
  }

  function reloadColors(): void {
    root.colorsFile.reload()
  }

  readonly property Timer retryTimer: Timer {
    interval: 80
    repeat: false
    onTriggered: root.colorsFile.reload()
  }

  readonly property FileView colorsFile: FileView {
    path: root.colorsPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyJson(text())
    onLoadFailed: {
      if (!root._ready)
        Qt.callLater(() => { root._ready = true })
    }
    onFileChanged: {
      reload()
      root.retryTimer.restart()
    }
  }
}
