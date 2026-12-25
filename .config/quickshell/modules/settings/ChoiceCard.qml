pragma ComponentBehavior: Bound
import QtQuick
import "../.."

Rectangle {
    id: chc
    property string icon: "\ue8b8"
    property string label: ""
    property string desc: ""
    property var options: []
    property var selectedValue: ""
    signal picked(var val)

    width: parent ? parent.width : 0
    implicitHeight: Math.max(60, chcCol.implicitHeight + 22)
    height: implicitHeight
    radius: 14
    color: Colors.surfaceAlt
    border.width: 1
    border.color: Colors.border

    Column {
        id: chcCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        Row {
            spacing: 12

            IconBadge {
                anchors.verticalCenter: parent.verticalCenter
                icon: chc.icon
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    text: chc.label
                    font.family: "Rubik"
                    font.weight: Font.Medium
                    font.pixelSize: 13
                    color: Colors.text
                }
                Text {
                    visible: chc.desc.length > 0
                    text: chc.desc
                    font.family: "Rubik"
                    font.pixelSize: 11
                    color: Colors.textMuted
                    opacity: 0.78
                }
            }
        }

        Flow {
            width: chcCol.width
            spacing: 6

            Repeater {
                model: chc.options
                delegate: Rectangle {
                    id: optChip
                    required property var modelData
                    readonly property bool isSel: String(chc.selectedValue) === String(optChip.modelData.value)
                    height: 30
                    width: optLbl.implicitWidth + 24
                    radius: 9
                    color: isSel
                        ? Colors.primary
                        : (optHover.hovered ? Colors.border : Colors.background)
                    border.width: 1
                    border.color: isSel ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 110 } }

                    HoverHandler { id: optHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: chc.picked(optChip.modelData.value)
                    }

                    Text {
                        id: optLbl
                        anchors.centerIn: parent
                        text: String(optChip.modelData.label)
                        font.family: "Rubik"
                        font.weight: optChip.isSel ? Font.Bold : Font.Medium
                        font.pixelSize: 12
                        color: optChip.isSel ? Colors.onprimary : Colors.text
                    }
                }
            }
        }
    }
}
