pragma ComponentBehavior: Bound
import QtQuick
import "../.."

Rectangle {
    id: root
    property bool checked: false

    width: 44
    height: 24
    radius: 12
    color: checked ? Colors.primary : Colors.background
    border.width: 1
    border.color: checked ? Colors.primary : Colors.border
    Behavior on color { ColorAnimation { duration: 150 } }

    Rectangle {
        width: 18
        height: 18
        radius: 9
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? 23 : 3
        color: root.checked ? Colors.onprimary : Colors.textMuted
        Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
}
