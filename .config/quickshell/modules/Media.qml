pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets
import ".."

Item {
    id: root

    implicitWidth: 224
    implicitHeight: 58

    property var appIconMap: ({})

    readonly property MprisPlayer activePlayer: {
        const list = Mpris.players.values ?? []
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (p && p.isPlaying)
                return p
        }
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (p && (p.trackTitle || p.identity))
                return p
        }
        return null
    }

    readonly property bool hasMedia: root.activePlayer !== null
    readonly property string artUrl: root.activePlayer?.trackArtUrl ?? ""
    readonly property string appIconSource: {
        const p = root.activePlayer
        const map = root.appIconMap || ({})
        const fallback = map["multimedia-player"] || Quickshell.iconPath("multimedia-player", true)
        if (!p)
            return fallback

        const candidates = [p.desktopEntry, p.identity]
        const entry = p.desktopEntry ? DesktopEntries.byId(p.desktopEntry) : null
        if (entry && entry.icon)
            candidates.unshift(entry.icon)

        for (let i = 0; i < candidates.length; i++) {
            const c = String(candidates[i] ?? "").trim()
            if (!c)
                continue
            const bare = c.replace(/^.*\./, "").toLowerCase()
            const hit = map[c] || map[c.toLowerCase()] || map[bare]
            if (hit)
                return hit
            if (!c.startsWith("/")) {
                const found = Quickshell.iconPath(c, true)
                if (found && found !== "")
                    return found
                if (bare !== c) {
                    const foundBare = Quickshell.iconPath(bare, true)
                    if (foundBare && foundBare !== "")
                        return foundBare
                }
            }
        }
        return fallback
    }

    // Rounded thumbnail / app icon on the right edge (concentric with 24px pill radius)
    ClippingRectangle {
        id: artBox
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 56
        height: 56
        radius: 12
        color: Colors.surfaceAlt
        border.color: root.hasMedia ? Colors.border : Qt.rgba(Colors.border.r, Colors.border.g, Colors.border.b, 0.5)
        border.width: 1

        Image {
            id: artImg
            anchors.fill: parent
            visible: root.artUrl !== "" && status === Image.Ready
            source: root.artUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 112
            sourceSize.height: 112
        }

        IconImage {
            anchors.centerIn: parent
            width: 28
            height: 28
            visible: !artImg.visible && root.hasMedia
            asynchronous: true
            source: root.appIconSource
        }

        Text {
            anchors.centerIn: parent
            visible: !root.hasMedia
            text: "󰎇"
            font.family: "Gabarito"
            font.pixelSize: 20
            color: Colors.textMuted
            opacity: 0.45
        }

        // Small app badge when showing video/album artwork
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 3
            width: 18
            height: 18
            radius: 5
            color: "#cc1e2019"
            visible: artImg.visible

            IconImage {
                anchors.centerIn: parent
                width: 12
                height: 12
                asynchronous: true
                source: root.appIconSource
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.hasMedia && (root.activePlayer?.canTogglePlaying ?? false)
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.activePlayer?.togglePlaying()
        }
    }

    // Track title, subtitle, and playback controls
    Column {
        anchors.right: artBox.left
        anchors.rightMargin: 12
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: root.hasMedia ? (root.activePlayer.trackTitle || root.activePlayer.identity || "Playing") : "Nothing playing"
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 13
            color: root.hasMedia ? Colors.secondary : Colors.textMuted
            opacity: root.hasMedia ? 1.0 : 0.5
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: root.hasMedia ? (root.activePlayer.trackArtist || root.activePlayer.identity || "") : "No active media"
            font.family: "Gabarito"
            font.weight: Font.Medium
            font.pixelSize: 11
            color: Colors.textMuted
            opacity: root.hasMedia ? 0.85 : 0.4
        }

        Row {
            anchors.right: parent.right
            spacing: 12
            visible: root.hasMedia
            topPadding: 3

            Text {
                text: "󰒮"
                font.family: "Gabarito"
                font.pixelSize: 14
                color: Colors.secondary
                opacity: (root.activePlayer?.canGoPrevious ?? false) ? 0.85 : 0.3
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    enabled: root.activePlayer?.canGoPrevious ?? false
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.activePlayer?.previous()
                }
            }

            Text {
                text: (root.activePlayer?.isPlaying ?? false) ? "󰏤" : "󰐊"
                font.family: "Gabarito"
                font.pixelSize: 15
                color: Colors.secondary
                opacity: (root.activePlayer?.canTogglePlaying ?? false) ? 1.0 : 0.35
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    enabled: root.activePlayer?.canTogglePlaying ?? false
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.activePlayer?.togglePlaying()
                }
            }

            Text {
                text: "󰒭"
                font.family: "Gabarito"
                font.pixelSize: 14
                color: Colors.secondary
                opacity: (root.activePlayer?.canGoNext ?? false) ? 0.85 : 0.3
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    enabled: root.activePlayer?.canGoNext ?? false
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.activePlayer?.next()
                }
            }
        }
    }
}
