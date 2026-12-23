pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."

Item {
    id: view

    required property bool active
    required property bool dndEnabled
    required property var history

    signal requestClose()
    signal toggleDnd()
    signal removeItem(int itemId)
    signal clearHistory()

    property int nowTick: 0

    readonly property real cardW: 440
    readonly property real cardH: {
        const headerH = 14 + 28 + 10
        const n = (view.history || []).length
        if (n === 0)
            return headerH + 64 + 14
        const bodyH = n * 62 + Math.max(0, n - 1) * 6
        return Math.min(Math.max(130, headerH + Math.min(bodyH, 370) + 14), 460)
    }

    onActiveChanged: {
        if (active)
            view.nowTick++
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function reset(): void {
        listView.contentY = 0
    }

    function formatAge(ts, _tick): string {
        const sec = Math.max(0, Math.floor((Date.now() - Number(ts ?? 0)) / 1000))
        if (sec < 60) return "now"
        if (sec < 3600) return Math.floor(sec / 60) + "m"
        if (sec < 86400) return Math.floor(sec / 3600) + "h"
        return Math.floor(sec / 86400) + "d"
    }

    function resolveGlyph(appName: string, appIcon: string, summary: string, img: string): string {
        const a = String(appName ?? "").trim().toLowerCase()
        const s = String(summary ?? "").trim().toLowerCase()
        const key = a + " " + String(appIcon ?? "").trim().toLowerCase() + " " + s
        const all = key + " " + String(img ?? "").trim().toLowerCase()
        if (all.includes("qs-record-failed") || (a === "screen record" && s.includes("failed")))
            return "\ue04c" // videocam_off
        if (all.includes("qs-screenshot-failed") || (a === "screenshot" && s.includes("failed")))
            return "\uf1a8" // no_photography
        if (/\b(screen\s*record|gpu-screen-recorder|obs|record)\b/.test(key)) return "\ue04b"
        if (/\b(screenshot|grim|slurp|flameshot)\b/.test(key)) return "\uf056"
        if (/\b(discord|vesktop|telegram|signal|slack|element|whatsapp|chat|message)\b/.test(key)) return "\ue0bf"
        if (/\b(thunderbird|mail|email|gmail|protonmail)\b/.test(key)) return "\ue158"
        if (/\b(helium|chromium|chrome|firefox|librewolf|zen|brave|vivaldi|browser)\b/.test(key)) return "\ue80b"
        if (/\b(kitty|alacritty|foot|ghostty|wezterm|terminal|shell|bash|zsh)\b/.test(key)) return "\ueb8e"
        if (/\b(vscode|codium|neovim|nvim|vim|git|github)\b/.test(key)) return "\ue86f"
        if (/\b(spotify|music|rhythmbox|mpd)\b/.test(key)) return "\ue405"
        if (/\b(mpv|vlc|video)\b/.test(key)) return "\ue02c"
        if (/\b(bluetooth|bluez)\b/.test(key)) return "\ue1a7"
        if (/\b(network|wifi|tailscale|vpn)\b/.test(key)) return "\ue63e"
        if (/\b(kura|nautilus|dolphin|thunar|files|folder)\b/.test(key)) return "\ue2c7"
        if (/\b(error|failed|failure)\b/.test(key)) return "\ue000"
        if (/\b(warn|warning)\b/.test(key)) return "\ue002"
        if (/\b(success|saved|connected|done)\b/.test(key)) return "\ue86c"
        return "\ue7f4" // notifications
    }

    function openEntry(entry): void {
        if (!entry)
            return
        const viewer = String(entry.mediaViewer ?? "").trim()
        const mediaPath = String(entry.mediaPath ?? "").trim()
        if ((viewer === "mpv" || viewer === "imv") && mediaPath.length > 0) {
            const cmd = viewer === "imv"
                ? ["imv", "-s", "shrink", mediaPath]
                : ["mpv", mediaPath]
            Quickshell.execDetached(cmd)
            view.requestClose()
            return
        }

        const list = Hyprland.toplevels.values ?? []
        const norm = (s) => String(s ?? "").toLowerCase().replace(/[^a-z0-9]/g, "")
        const tokens = [
            String(entry.desktopEntry ?? ""),
            String(entry.desktopEntry ?? "").replace(/^.*\./, ""),
            String(entry.appName ?? "")
        ].map(norm).filter(t => t.length >= 3)
        const summary = String(entry.summary ?? "").toLowerCase()
        const browserRe = /(brave|chromium|chrome|helium|firefox|librewolf|floorp|waterfox|zen|vivaldi|opera|edge|arc)/
        const isBrowser = tokens.some(t => browserRe.test(t))

        let bestAddr = ""
        let bestScore = 0
        let bestHist = 999999
        for (let i = 0; i < list.length; i++) {
            const top = list[i]
            if (!top) continue
            const ipc = top.lastIpcObject ?? ({})
            const addr = String(ipc["address"] ?? (top.address ? ("0x" + top.address) : "")).trim()
            if (!addr) continue
            const winClasses = [
                String(ipc["class"] ?? ""),
                String(ipc["initialClass"] ?? ""),
                String(top.wayland?.appId ?? "")
            ].map(norm).filter(s => s.length >= 2)
            const winTitle = String(ipc["title"] ?? top.title ?? "").trim().toLowerCase()
            const hist = Number(ipc["focusHistoryID"] ?? 9999)
            let score = 0
            if (entry.senderPid > 0 && Number(ipc["pid"] ?? 0) === entry.senderPid)
                score += 1000
            let matched = false
            for (let c = 0; c < winClasses.length && !matched; c++) {
                for (let t = 0; t < tokens.length; t++) {
                    if (winClasses[c] === tokens[t]) { score += 100; matched = true; break }
                    if (winClasses[c].length >= 3 && (winClasses[c].includes(tokens[t]) || tokens[t].includes(winClasses[c]))) {
                        score = Math.max(score, 60); matched = true
                    }
                }
            }
            if (!matched && isBrowser && winClasses.some(wc => browserRe.test(wc)))
                score += 45
            if (winTitle.length >= 3 && summary.length >= 3 && (winTitle.includes(summary) || summary.includes(winTitle)))
                score += 35
            if (score > bestScore || (score > 0 && score === bestScore && hist < bestHist)) {
                bestScore = score; bestHist = hist; bestAddr = addr
            }
        }
        if (bestScore >= 25 && bestAddr.length > 0) {
            Quickshell.execDetached([
                "hyprctl", "dispatch",
                'hl.dsp.focus({ window = "address:' + bestAddr + '" })'
            ])
        }
        view.requestClose()
    }

    Keys.onEscapePressed: view.requestClose()

    // Header
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 18
        anchors.rightMargin: 14
        height: 28

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.dndEnabled ? "\ue7f6" : "\ue7f4" // notifications_off / notifications
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                color: view.dndEnabled ? "#f38ba8" : Colors.primary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Notifications"
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.text
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: 18
                width: cntText.implicitWidth + 10
                radius: 9
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)

                Text {
                    id: cntText
                    anchors.centerIn: parent
                    text: String((view.history || []).length)
                    font.family: "Rubik"
                    font.weight: Font.Medium
                    font.pixelSize: 11
                    color: Colors.primary
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // DND toggle
            Rectangle {
                width: 28; height: 28; radius: 14
                color: view.dndEnabled
                    ? Qt.rgba(0.953, 0.545, 0.659, 0.20)
                    : (dndHover.hovered ? Colors.border : Colors.surfaceAlt)
                border.width: 1
                border.color: view.dndEnabled ? "#f38ba8" : Colors.border
                HoverHandler { id: dndHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.toggleDnd()
                }
                Text {
                    anchors.centerIn: parent
                    text: view.dndEnabled ? "\ue7f6" : "\ue7f4"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 15
                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                    color: view.dndEnabled ? "#f38ba8" : Colors.textMuted
                }
            }

            // Clear all
            Rectangle {
                width: 28; height: 28; radius: 14
                readonly property bool hasItems: (view.history || []).length > 0
                opacity: hasItems ? 1.0 : 0.35
                color: clrHover.hovered && hasItems ? Qt.rgba(0.953, 0.545, 0.659, 0.18) : Colors.surfaceAlt
                border.width: 1
                border.color: clrHover.hovered && hasItems ? "#f38ba8" : Colors.border
                HoverHandler { id: clrHover }
                MouseArea {
                    anchors.fill: parent
                    enabled: parent.hasItems
                    cursorShape: parent.hasItems ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: view.clearHistory()
                }
                Text {
                    anchors.centerIn: parent
                    text: "\ue0b8" // clear_all
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 16
                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                    color: clrHover.hovered && parent.hasItems ? "#f38ba8" : Colors.textMuted
                }
            }
        }
    }

    // Empty state
    Item {
        anchors.top: headerRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: (view.history || []).length === 0

        Text {
            anchors.centerIn: parent
            text: view.dndEnabled ? "Do Not Disturb is on" : "No notifications"
            font.family: "Rubik"
            font.pixelSize: 13
            color: Colors.textMuted
            opacity: 0.75
        }
    }

    // Notification history list
    ListView {
        id: listView
        anchors.top: headerRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottomMargin: 12
        clip: true
        spacing: 6
        model: view.history
        visible: (view.history || []).length > 0
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: nCard
            required property var modelData
            readonly property bool isCrit: !!modelData.critical
            readonly property bool isTerminal: /\b(kitty|alacritty|foot|ghostty|wezterm|terminal)\b/.test(
                (String(modelData.appName ?? "") + " " + String(modelData.appIcon ?? "")).toLowerCase()
            )
            readonly property string rawImg: {
                if (nCard.isTerminal) return ""
                const s = String(modelData.imgSource ?? "").trim()
                if (!s || s.startsWith("image://icon/") || s.includes("/share/icons/")) return ""
                return s.startsWith("/") ? ("file://" + s) : s
            }

            width: listView.width
            height: 62
            radius: 14
            color: nHover.hovered
                ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                : Colors.surfaceAlt
            border.width: 1
            border.color: nCard.isCrit ? "#f38ba8" : (nHover.hovered ? Colors.primary : Colors.border)

            Behavior on color { ColorAnimation { duration: 110 } }
            Behavior on border.color { ColorAnimation { duration: 110 } }

            HoverHandler { id: nHover }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton)
                        view.removeItem(nCard.modelData.id)
                    else
                        view.openEntry(nCard.modelData)
                }
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                Rectangle {
                    width: 36; height: 36; radius: 18
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    color: nCard.isCrit
                        ? Qt.rgba(0.953, 0.545, 0.659, 0.16)
                        : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)

                    Image {
                        id: nImg
                        anchors.fill: parent
                        visible: nCard.rawImg.length > 0 && status !== Image.Error
                        source: nCard.rawImg
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 72
                        sourceSize.height: 72
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !nImg.visible
                        text: view.resolveGlyph(nCard.modelData.appName, nCard.modelData.appIcon, nCard.modelData.summary, nCard.modelData.imgSource)
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 19
                        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                        color: nCard.isCrit ? "#f38ba8" : Colors.primary
                    }
                }

                Column {
                    width: parent.width - 36 - 10 - 28
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: Math.min(implicitWidth, parent.width - metaLbl.width - 6)
                            elide: Text.ElideRight
                            text: String(nCard.modelData.summary || nCard.modelData.appName || "Notification")
                            font.family: "Rubik"
                            font.weight: Font.Medium
                            font.pixelSize: 13
                            color: Colors.text
                            textFormat: Text.PlainText
                        }

                        Text {
                            id: metaLbl
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.formatAge(nCard.modelData.ts, view.nowTick)
                            font.family: "Rubik"
                            font.pixelSize: 11
                            color: Colors.textMuted
                            opacity: 0.7
                        }
                    }

                    Text {
                        width: parent.width
                        visible: String(nCard.modelData.body ?? "").length > 0
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.WordWrap
                        text: String(nCard.modelData.body ?? "")
                        font.family: "Rubik"
                        font.pixelSize: 12
                        color: Colors.textMuted
                        textFormat: Text.PlainText
                    }
                }

                Rectangle {
                    width: 22; height: 22; radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: rmHover.hovered ? Qt.rgba(0.953, 0.545, 0.659, 0.2) : "transparent"
                    HoverHandler { id: rmHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.removeItem(nCard.modelData.id)
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5cd" // close
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 14
                        color: rmHover.hovered ? "#f38ba8" : Colors.textMuted
                        opacity: (nHover.hovered || rmHover.hovered) ? 0.9 : 0.3
                    }
                }
            }
        }
    }
}
