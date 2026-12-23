pragma ComponentBehavior: Bound
import QtQuick
import "../.."

Rectangle {
    id: root
    property string icon: "\ue8b8"
    property bool activeTone: true
    property int badgeSize: 32

    width: badgeSize
    height: badgeSize
    radius: 10
    color: activeTone
        ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
        : Colors.background
    border.width: activeTone ? 1 : 0
    border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.28)

    Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: "Material Symbols Rounded"
        font.pixelSize: 17
        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
        color: root.activeTone ? Colors.primary : Colors.textMuted
    }
}
