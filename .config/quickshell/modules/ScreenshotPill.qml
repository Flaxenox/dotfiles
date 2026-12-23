pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

// Floats directly over the pill position ABOVE slurp's selection overlay while
// taking a region screenshot, so the full-screen icon beside the time remains
// clickable even though slurp captures pointer events everywhere else.
PanelWindow {
  id: shotPanel

  signal takeFull()

  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "qs-screenshot-pill"
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true }
  margins { top: -4 }
  implicitWidth: 200
  implicitHeight: 68
  color: "transparent"
  mask: Region { item: shotPillCard }

  CardShadow {
    target: shotPillCard
  }

  Rectangle {
    id: shotPillCard
    anchors.top: parent.top
    anchors.topMargin: 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: pillRow.implicitWidth + 24
    height: 40
    radius: 20
    color: "#1e2019"
    border.width: 0

    opacity: 0
    scale: 0.92
    Component.onCompleted: {
      opacity = 1
      scale = 1.0
    }
    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    Row {
      id: pillRow
      anchors.centerIn: parent
      spacing: 8

      Clock {
        anchors.verticalCenter: parent.verticalCenter
      }

      Rectangle {
        id: fullBtn
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        radius: 12
        color: fullBtnHover.hovered
          ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.24)
          : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.12)
        border.width: 0
        scale: fullBtnMouse.pressed ? 0.9 : (fullBtnHover.hovered ? 1.08 : 1.0)
        Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        HoverHandler { id: fullBtnHover }
        MouseArea {
          id: fullBtnMouse
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: shotPanel.takeFull()
        }

        Text {
          anchors.centerIn: parent
          text: "\ue30c"
          font.family: "Material Symbols Rounded"
          font.pixelSize: 15
          font.variableAxes: ({ "FILL": fullBtnHover.hovered ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
          color: Colors.primary
        }
      }
    }
  }
}
