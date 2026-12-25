pragma ComponentBehavior: Bound
import QtQuick
import "../.."

Rectangle {
    id: stc
    property string icon: "\ue8b8"
    property string label: ""
    property string desc: ""
    property real value: 0
    property real minVal: 0
    property real maxVal: 100
    property real stepSize: 1
    property bool isFloat: false
    property string suffix: ""
    signal updated(real newVal)

    width: parent ? parent.width : 0
    height: 58
    radius: 14
    color: Colors.surfaceAlt
    border.width: 1
    border.color: Colors.border

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: ctrlRow.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        IconBadge {
            anchors.verticalCenter: parent.verticalCenter
            icon: stc.icon
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            width: parent.width - 44

            Text {
                width: parent.width
                elide: Text.ElideRight
                text: stc.label
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 13
                color: Colors.text
            }

            Text {
                visible: stc.desc.length > 0
                width: parent.width
                elide: Text.ElideRight
                text: stc.desc
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
                opacity: 0.78
            }
        }
    }

    Row {
        id: ctrlRow
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Rectangle {
            width: 30
            height: 30
            radius: 10
            color: mHover.hovered ? Colors.border : Colors.background
            border.width: 1
            border.color: Colors.border
            HoverHandler { id: mHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const nv = Math.max(stc.minVal, stc.value - stc.stepSize)
                    stc.updated(stc.isFloat ? Number(nv.toFixed(2)) : Math.round(nv))
                }
            }
            Text {
                anchors.centerIn: parent
                text: "−"
                font.pixelSize: 16
                font.bold: true
                color: Colors.text
            }
        }

        Text {
            width: 58
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            text: (stc.isFloat ? stc.value.toFixed(2) : String(Math.round(stc.value))) + stc.suffix
            font.family: "Rubik"
            font.weight: Font.Bold
            font.pixelSize: 13
            color: Colors.primary
        }

        Rectangle {
            width: 30
            height: 30
            radius: 10
            color: pHover.hovered ? Colors.border : Colors.background
            border.width: 1
            border.color: Colors.border
            HoverHandler { id: pHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const nv = Math.min(stc.maxVal, stc.value + stc.stepSize)
                    stc.updated(stc.isFloat ? Number(nv.toFixed(2)) : Math.round(nv))
                }
            }
            Text {
                anchors.centerIn: parent
                text: "+"
                font.pixelSize: 16
                font.bold: true
                color: Colors.text
            }
        }
    }
}
