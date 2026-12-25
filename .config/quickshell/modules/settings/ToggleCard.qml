pragma ComponentBehavior: Bound
import QtQuick
import "../.."

Rectangle {
    id: tc
    property string icon: "\ue8b8"
    property string label: ""
    property string desc: ""
    property bool checked: false
    signal toggled()

    width: parent ? parent.width : 0
    height: 58
    radius: 14
    color: Colors.surfaceAlt
    border.width: 1
    border.color: tc.checked
        ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.5)
        : (tcHover.hovered ? Colors.secondary : Colors.border)
    Behavior on border.color { ColorAnimation { duration: 120 } }

    HoverHandler { id: tcHover }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tc.toggled()
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: swWrap.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        IconBadge {
            anchors.verticalCenter: parent.verticalCenter
            icon: tc.icon
            activeTone: tc.checked
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            width: parent.width - 44

            Text {
                width: parent.width
                elide: Text.ElideRight
                text: tc.label
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 13
                color: Colors.text
            }

            Text {
                visible: tc.desc.length > 0
                width: parent.width
                elide: Text.ElideRight
                text: tc.desc
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
                opacity: 0.78
            }
        }
    }

    Item {
        id: swWrap
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 44
        height: 24

        PillSwitch {
            checked: tc.checked
        }
    }
}
