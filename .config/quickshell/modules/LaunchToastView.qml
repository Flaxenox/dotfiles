pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."

Item {
    id: view

    property bool active: false
    property string appName: ""
    property string appIcon: ""
    property string appId: ""

    signal dismissToast()

    readonly property real textW: Math.ceil(prefixMetrics.advanceWidth + appMetrics.advanceWidth)
    readonly property real cardW: Math.min(Math.max(176, view.textW + 64), 340)
    readonly property real cardH: 46

    readonly property string resolvedIconSource: {
        const c = String(view.appIcon ?? "").trim()
        if (c.startsWith("file://") || c.startsWith("image://"))
            return c
        if (c !== "")
            return Quickshell.iconPath(c, true)
        return Quickshell.iconPath("application-x-executable", true)
    }

    TextMetrics {
        id: prefixMetrics
        font.family: "Rubik"
        font.weight: Font.Normal
        font.pixelSize: 13
        text: "Launching "
    }

    TextMetrics {
        id: appMetrics
        font.family: "Rubik"
        font.weight: Font.Medium
        font.pixelSize: 13
        text: view.appName.length > 0 ? view.appName : "App"
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: view.dismissToast()
    }

    // App icon inside subtle circular badge on left
    Rectangle {
        id: iconBadge
        width: 30
        height: 30
        radius: 15
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)

        // Subtle breathing launch ring
        Rectangle {
            anchors.centerIn: parent
            width: 30
            height: 30
            radius: 15
            color: "transparent"
            border.width: 1
            border.color: Colors.primary

            SequentialAnimation on opacity {
                running: view.active
                loops: Animation.Infinite
                NumberAnimation { from: 0.75; to: 0.15; duration: 700; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.15; to: 0.75; duration: 700; easing.type: Easing.InOutSine }
            }
        }

        IconImage {
            id: appIconImg
            anchors.centerIn: parent
            width: 18
            height: 18
            visible: view.resolvedIconSource !== "" && status === Image.Ready
            asynchronous: false
            source: view.resolvedIconSource
        }

        Text {
            anchors.centerIn: parent
            visible: !appIconImg.visible
            text: "\ueb9b"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 16
            font.variableAxes: ({ "FILL": 1, "GRAD": 0, "opsz": 20, "wght": 600 })
            color: Colors.primary
        }
    }

    Row {
        anchors.left: iconBadge.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Text {
            id: prefixText
            anchors.verticalCenter: parent.verticalCenter
            text: "Launching "
            color: Colors.textMuted
            font.family: "Rubik"
            font.weight: Font.Normal
            font.pixelSize: 13
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - prefixText.implicitWidth)
            text: view.appName.length > 0 ? view.appName : "App"
            color: Colors.text
            font.family: "Rubik"
            font.weight: Font.Medium
            font.pixelSize: 13
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }
}
