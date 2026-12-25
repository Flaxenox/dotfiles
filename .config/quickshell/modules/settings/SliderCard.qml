pragma ComponentBehavior: Bound
import QtQuick
import "../.."

Rectangle {
    id: slc
    property string icon: "\ue8b8"
    property string label: ""
    property string desc: ""
    property real value: 0
    property real minVal: 0
    property real maxVal: 100
    property real stepSize: 1
    property bool isFloat: false
    property string suffix: ""
    signal moved(real newVal)
    signal committed(real newVal)

    readonly property real frac: maxVal > minVal
        ? Math.max(0, Math.min(1, (value - minVal) / (maxVal - minVal)))
        : 0

    width: parent ? parent.width : 0
    height: 68
    radius: 14
    color: Colors.surfaceAlt
    border.width: 1
    border.color: slMouse.pressed ? Colors.primary : Colors.border
    Behavior on border.color { ColorAnimation { duration: 120 } }

    Row {
        anchors.top: parent.top
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: valLbl.left
        anchors.rightMargin: 10
        spacing: 12

        IconBadge {
            badgeSize: 28
            anchors.verticalCenter: parent.verticalCenter
            icon: slc.icon
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Text {
                text: slc.label
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 13
                color: Colors.text
            }
            Text {
                visible: slc.desc.length > 0
                text: slc.desc
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
                opacity: 0.78
            }
        }
    }

    Text {
        id: valLbl
        anchors.top: parent.top
        anchors.topMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: 16
        text: (slc.isFloat ? slc.value.toFixed(2) : String(Math.round(slc.value))) + slc.suffix
        font.family: "Rubik"
        font.weight: Font.Bold
        font.pixelSize: 13
        color: Colors.primary
    }

    Item {
        id: trackWrap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottomMargin: 8
        height: 20

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            height: 6
            radius: 3
            color: Colors.background

            Rectangle {
                width: Math.max(6, parent.width * slc.frac)
                height: parent.height
                radius: 3
                color: Colors.primary
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(trackWrap.width - width, trackWrap.width * slc.frac - width / 2))
            width: slMouse.pressed ? 18 : 14
            height: width
            radius: width / 2
            color: Colors.primary
            border.width: 2
            border.color: Colors.background
            Behavior on width { NumberAnimation { duration: 90 } }
        }

        MouseArea {
            id: slMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function computeVal(mx: real): real {
                const f = Math.max(0, Math.min(1, mx / Math.max(1, width)))
                const raw = slc.minVal + f * (slc.maxVal - slc.minVal)
                const snapped = Math.round(raw / slc.stepSize) * slc.stepSize
                const clamped = Math.max(slc.minVal, Math.min(slc.maxVal, snapped))
                return slc.isFloat ? Number(clamped.toFixed(2)) : Math.round(clamped)
            }
            onPressed: (mouse) => slc.moved(computeVal(mouse.x))
            onPositionChanged: (mouse) => {
                if (pressed)
                    slc.moved(computeVal(mouse.x))
            }
            onReleased: (mouse) => slc.committed(computeVal(mouse.x))
        }
    }
}
