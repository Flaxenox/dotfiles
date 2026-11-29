pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."

Item {
    id: view

    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property string appIcon: "multimedia-player"
    property string actionGlyph: ""
    property var player: null

    signal dismissToast()

    readonly property real textW: Math.max(titleMetrics.advanceWidth, artistMetrics.advanceWidth)
    readonly property real cardW: Math.min(Math.max(196, Math.ceil(textW) + (actionGlyph !== "" ? 86 : 64)), 340)
    readonly property real cardH: 46

    TextMetrics {
        id: titleMetrics
        font.family: "Rubik"
        font.weight: Font.Medium
        font.pixelSize: 13
        text: view.title
    }

    TextMetrics {
        id: artistMetrics
        font.family: "Rubik"
        font.weight: Font.Normal
        font.pixelSize: 11
        text: view.artist
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton && view.player && (view.player.canTogglePlaying ?? false))
                view.player.togglePlaying()
            else
                view.dismissToast()
        }
    }

    // Small rounded thumbnail / app icon on left
    Rectangle {
        id: artWrap
        width: 30
        height: 30
        radius: 15
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
        clip: true

        Image {
            id: artImg
            anchors.fill: parent
            visible: view.artUrl !== "" && status === Image.Ready
            source: view.artUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 64
            sourceSize.height: 64
        }

        IconImage {
            anchors.centerIn: parent
            width: 18
            height: 18
            visible: !artImg.visible && view.appIcon !== ""
            asynchronous: true
            source: Quickshell.iconPath(view.appIcon, "multimedia-player")
        }

        Text {
            anchors.centerIn: parent
            visible: !artImg.visible && view.appIcon === ""
            text: "\ue405"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 17
            font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
            color: Colors.primary
        }
    }

    Column {
        anchors.left: artWrap.right
        anchors.leftMargin: 10
        anchors.right: actionBadge.visible ? actionBadge.left : parent.right
        anchors.rightMargin: actionBadge.visible ? 8 : 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Text {
            width: parent.width
            text: view.title.length > 0 ? view.title : "Playing"
            color: Colors.text
            font.family: "Rubik"
            font.weight: Font.Medium
            font.pixelSize: 13
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Text {
            width: parent.width
            visible: view.artist.length > 0
            text: view.artist
            color: Colors.textMuted
            font.family: "Rubik"
            font.weight: Font.Normal
            font.pixelSize: 11
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    Text {
        id: actionBadge
        visible: view.actionGlyph !== ""
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: view.actionGlyph
        font.family: "Material Symbols Rounded"
        font.pixelSize: 18
        font.variableAxes: ({ "FILL": 1, "GRAD": 0, "opsz": 20, "wght": 600 })
        color: Colors.primary
    }
}
