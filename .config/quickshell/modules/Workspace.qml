import QtQuick
import ".."
import Quickshell.Hyprland
Row {
    spacing: 8
    Repeater {
        model: 5
        Rectangle {
            required property int index
            property int wsId: index + 1
            property bool active: Hyprland.focusedWorkspace?.id == wsId
            width: active ? 24 : 10; height: 10; radius: 5
            color: active ? Colors.primary : Colors.surfaceAlt
            Behavior on width { NumberAnimation {duration: 120} }
            MouseArea {
                anchors.fill: parent 
                onClicked: Hyprland.dispatch("workspace " + wsId)
            }
        }
    }
}