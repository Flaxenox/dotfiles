pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    readonly property real cardW: 420
    readonly property real cardH: {
        const headerH = 14 + 28 + 10
        if (!view.installed || !view.daemonRunning || view.needsLogin || view.devices.length === 0)
            return headerH + 54 + 14
        let bodyH = Math.max(0, view.devices.length - 1) * 5
        for (let i = 0; i < view.devices.length; i++) {
            const d = view.devices[i]
            const isExp = view.expandedKey === d.key
            const count = d.allEntries ? d.allEntries.length : 0
            bodyH += isExp ? (46 + count * 26 + 8) : 46
        }
        return Math.min(Math.max(120, headerH + Math.max(46, bodyH) + 14), 380)
    }

    property bool installed: true
    property bool daemonRunning: false
    property bool backendRunning: false
    property bool needsLogin: false
    property bool toggling: false
    property string tailnetName: ""
    property string copiedValue: ""
    property string expandedKey: ""
    property var devices: []
    property int selectedIndex: 0

    readonly property int onlineCount: {
        let count = 0
        for (let i = 0; i < view.devices.length; i++) {
            if (view.devices[i].online)
                count++
        }
        return count
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function resetSelection(): void {
        view.selectedIndex = 0
    }

    function reset(): void {
        copiedClearTimer.stop()
        view.copiedValue = ""
        view.expandedKey = ""
        view.selectedIndex = 0
    }

    function refresh(): void {
        if (!statusProc.running)
            statusProc.running = true
    }

    function toggleTailscale(): void {
        if (!view.installed || !view.daemonRunning || view.toggling)
            return
        view.toggling = true
        toggleProc.command = ["tailscale", view.backendRunning ? "down" : "up"]
        toggleProc.running = false
        toggleProc.running = true
    }

    function copyValue(val: string): void {
        if (!val)
            return
        view.copiedValue = val
        copiedClearTimer.restart()
        Quickshell.execDetached(["wl-copy", "--", val])
    }

    function osIcon(os: string, name: string): string {
        const low = String(os ?? "").toLowerCase()
        const n = String(name ?? "").toLowerCase()
        if (low === "android" || low === "ios")
            return "\ue32f" // tablet / mobile
        if (n.includes("server"))
            return "\ue875" // dns
        if (low === "linux" || low === "windows" || low === "macos")
            return "\ue30a" // computer
        return "\ue875" // dns
    }

    function ensureVisible(item): void {
        if (!item || devScroll.height <= 0)
            return
        const p = item.mapToItem(devScroll.contentItem, 0, 0)
        const top = p.y
        const bottom = top + item.height
        const margin = 4
        if (top - margin < devScroll.contentY)
            devScroll.contentY = Math.max(0, top - margin)
        else if (bottom + margin > devScroll.contentY + devScroll.height)
            devScroll.contentY = Math.min(Math.max(0, devScroll.contentHeight - devScroll.height), bottom + margin - devScroll.height)
    }

    function moveSelection(delta: int): void {
        const n = view.devices.length
        if (n === 0)
            return
        view.selectedIndex = (Math.max(0, Math.min(n - 1, view.selectedIndex)) + delta + n) % n
    }

    function triggerSelected(): void {
        const n = view.devices.length
        if (n === 0)
            return
        const idx = Math.max(0, Math.min(n - 1, view.selectedIndex))
        const d = view.devices[idx]
        if (d && d.ip)
            view.copyValue(d.ip)
    }

    function toggleExpandSelected(): void {
        const n = view.devices.length
        if (n === 0)
            return
        const idx = Math.max(0, Math.min(n - 1, view.selectedIndex))
        const d = view.devices[idx]
        if (!d)
            return
        view.expandedKey = (view.expandedKey === d.key) ? "" : d.key
    }

    onActiveChanged: {
        if (view.active) {
            view.selectedIndex = 0
            view.copiedValue = ""
            view.expandedKey = ""
            view.refresh()
        }
    }

    Timer {
        id: pollTimer
        interval: 5000
        repeat: true
        running: view.active
        onTriggered: view.refresh()
    }

    Timer {
        id: copiedClearTimer
        interval: 1500
        repeat: false
        onTriggered: view.copiedValue = ""
    }

    Process {
        id: toggleProc
        onExited: {
            view.toggling = false
            refreshAfterToggle.restart()
        }
    }

    Timer {
        id: refreshAfterToggle
        interval: 350
        repeat: false
        onTriggered: view.refresh()
    }

    Process {
        id: statusProc
        command: [
            "/bin/sh", "-c",
            "command -v tailscale >/dev/null 2>&1 || { echo '__NO_TS__'; exit 0; }; tailscale status --json 2>/dev/null || echo '__NO_DAEMON__'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text ?? "").trim()
                if (raw === "" || raw === "__NO_TS__") {
                    view.installed = false
                    view.daemonRunning = false
                    view.backendRunning = false
                    view.needsLogin = false
                    view.tailnetName = ""
                    view.devices = []
                    return
                }
                view.installed = true
                if (raw === "__NO_DAEMON__") {
                    view.daemonRunning = false
                    view.backendRunning = false
                    view.needsLogin = false
                    view.tailnetName = ""
                    view.devices = []
                    return
                }
                try {
                    const data = JSON.parse(raw)
                    const state = String(data.BackendState ?? "")
                    view.daemonRunning = true
                    view.backendRunning = (state === "Running")
                    view.needsLogin = (state === "NeedsLogin" || state === "NeedsMachineAuth" || state === "NoState")
                    view.tailnetName = String(data.CurrentTailnet?.Name ?? "")

                    const out = []
                    const addNode = (node, isSelf) => {
                        if (!node)
                            return
                        const rawIps = Array.isArray(node.TailscaleIPs) ? node.TailscaleIPs.map(x => String(x)).filter(x => x.length > 0) : []
                        const ipv4 = rawIps.find(ip => ip.indexOf(":") === -1) || rawIps[0] || ""
                        const dns = String(node.DNSName ?? "").replace(/\.$/, "")
                        const dnsShort = dns ? dns.split(".")[0] : ""
                        const rawHost = String(node.HostName ?? "").trim()
                        const isGeneric = rawHost === "" || rawHost.toLowerCase() === "localhost" || rawHost.toLowerCase() === "localhost.localdomain"
                        const host = isGeneric ? (dnsShort || rawHost || "device") : rawHost
                        const entries = []
                        for (let j = 0; j < rawIps.length; j++) {
                            const addr = rawIps[j]
                            entries.push({
                                label: addr.indexOf(":") === -1 ? "IPv4" : "IPv6",
                                value: addr
                            })
                        }
                        if (dns)
                            entries.push({ label: "DNS", value: dns })

                        out.push({
                            key: String(node.ID ?? dns ?? ipv4 ?? host),
                            name: host,
                            dnsName: dns,
                            ip: String(ipv4),
                            allEntries: entries,
                            os: String(node.OS ?? ""),
                            online: isSelf ? view.backendRunning : Boolean(node.Online),
                            isSelf: isSelf
                        })
                    }

                    if (data.Self)
                        addNode(data.Self, true)
                    const peers = data.Peer && typeof data.Peer === "object" ? Object.values(data.Peer) : []
                    peers.sort((a, b) => {
                        const ao = Boolean(a?.Online)
                        const bo = Boolean(b?.Online)
                        if (ao !== bo) return ao ? -1 : 1
                        return String(a?.DNSName ?? a?.HostName ?? "").localeCompare(String(b?.DNSName ?? b?.HostName ?? ""))
                    })
                    for (let i = 0; i < peers.length; i++)
                        addNode(peers[i], false)

                    view.devices = out
                    if (view.selectedIndex >= out.length)
                        view.selectedIndex = Math.max(0, out.length - 1)
                } catch (e) {
                    view.daemonRunning = false
                    view.backendRunning = false
                    view.needsLogin = false
                    view.devices = []
                }
            }
        }
    }

    Keys.onUpPressed: view.moveSelection(-1)
    Keys.onDownPressed: view.moveSelection(1)
    Keys.onRightPressed: view.toggleExpandSelected()
    Keys.onLeftPressed: {
        if (view.expandedKey !== "")
            view.expandedKey = ""
        else
            view.requestClose()
    }
    Keys.onReturnPressed: view.triggerSelected()
    Keys.onEnterPressed: view.triggerSelected()
    Keys.onSpacePressed: view.triggerSelected()
    Keys.onEscapePressed: {
        if (view.expandedKey !== "")
            view.expandedKey = ""
        else
            view.requestClose()
    }
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Backspace) {
            if (view.expandedKey !== "")
                view.expandedKey = ""
            else
                view.requestClose()
            event.accepted = true
        } else if (event.key === Qt.Key_K) {
            view.moveSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_J) {
            view.moveSelection(1)
            event.accepted = true
        } else if (event.key === Qt.Key_L) {
            view.toggleExpandSelected()
            event.accepted = true
        } else if (event.key === Qt.Key_H) {
            if (view.expandedKey !== "")
                view.expandedKey = ""
            else
                view.requestClose()
            event.accepted = true
        } else if (event.key === Qt.Key_R) {
            view.refresh()
            event.accepted = true
        }
    }

    // Header
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 28

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\ueb2f"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 19
                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                color: view.backendRunning ? Colors.primary : Colors.secondary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Tailscale"
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.secondary
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: view.daemonRunning && !view.needsLogin && view.devices.length > 0
                width: countTxt.implicitWidth + 12
                height: 20
                radius: 10
                color: Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.8)
                border.width: 1
                border.color: Colors.border

                Text {
                    id: countTxt
                    anchors.centerIn: parent
                    text: view.onlineCount + "/" + view.devices.length
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 10
                    color: view.onlineCount > 0 ? "#a6e3a1" : Colors.textMuted
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Refresh button
            Rectangle {
                width: 26
                height: 26
                radius: 13
                color: refreshHover.hovered ? Colors.surfaceAlt : "transparent"
                HoverHandler { id: refreshHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.refresh()
                }
                Text {
                    anchors.centerIn: parent
                    text: "\ue5d5"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 17
                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                    color: refreshHover.hovered ? Colors.primary : Colors.textMuted
                }
            }

            // Up / Down toggle pill
            Rectangle {
                visible: view.installed && view.daemonRunning && !view.needsLogin
                width: 44
                height: 24
                radius: 12
                opacity: view.toggling ? 0.6 : 1.0
                color: view.backendRunning ? Colors.primary : Colors.surfaceAlt
                border.width: 1
                border.color: view.backendRunning ? Colors.primary : Colors.border
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    x: view.backendRunning ? parent.width - width - 3 : 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 9
                    color: view.backendRunning ? Colors.onprimary : Colors.textMuted
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.toggleTailscale()
                }
            }
        }
    }

    // Empty / setup states
    Item {
        visible: !view.installed || !view.daemonRunning || view.needsLogin || view.devices.length === 0
        anchors.top: headerRow.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14

        Text {
            anchors.centerIn: parent
            text: {
                if (!view.installed) return "Tailscale is not installed"
                if (!view.daemonRunning) return "tailscaled is not running"
                if (view.needsLogin) return "Not logged in · run tailscale up"
                return "No devices on your tailnet"
            }
            font.family: "Rubik"
            font.pixelSize: 12
            color: Colors.textMuted
        }
    }

    // Devices list
    Flickable {
        id: devScroll
        visible: view.installed && view.daemonRunning && !view.needsLogin && view.devices.length > 0
        anchors.top: headerRow.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottomMargin: 14
        clip: true
        contentWidth: width
        contentHeight: devListCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: devListCol
            width: devScroll.width
            spacing: 5

            Repeater {
                model: view.devices

                delegate: Rectangle {
                    id: devRow
                    required property int index
                    required property var modelData
                    readonly property bool isSelected: view.active && view.selectedIndex === devRow.index
                    readonly property bool isExpanded: view.expandedKey === devRow.modelData.key
                    readonly property bool isCopied: view.copiedValue !== "" && view.copiedValue === devRow.modelData.ip
                    readonly property int extraCount: devRow.modelData.allEntries ? devRow.modelData.allEntries.length : 0

                    onIsSelectedChanged: {
                        if (isSelected)
                            Qt.callLater(() => view.ensureVisible(devRow))
                    }

                    width: devListCol.width
                    height: devRow.isExpanded ? (46 + devRow.extraCount * 26 + 8) : 46
                    radius: 12
                    clip: true
                    color: devRow.isCopied
                           ? Qt.rgba(0.651, 0.890, 0.631, 0.14)
                           : ((devHover.hovered || devRow.isSelected || devRow.isExpanded)
                               ? Colors.surfaceAlt
                               : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45))
                    border.width: 1
                    border.color: devRow.isCopied
                                  ? "#a6e3a1"
                                  : ((devRow.isSelected || devRow.isExpanded)
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.72)
                                      : (devHover.hovered ? Colors.border : Qt.rgba(Colors.border.r, Colors.border.g, Colors.border.b, 0.6)))
                    Behavior on height { enabled: view.active; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 130 } }
                    Behavior on border.color { ColorAnimation { duration: 130 } }

                    Item {
                        id: devHeader
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 46

                        HoverHandler { id: devHover }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: view.selectedIndex = devRow.index
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton)
                                    view.expandedKey = devRow.isExpanded ? "" : devRow.modelData.key
                                else
                                    view.copyValue(devRow.modelData.ip)
                            }
                        }

                        Item {
                            id: devIconWrap
                            anchors.left: parent.left
                            anchors.leftMargin: 11
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24

                            Text {
                                anchors.centerIn: parent
                                text: view.osIcon(devRow.modelData.os, devRow.modelData.name)
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 20
                                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                color: devRow.modelData.online ? Colors.primary : Colors.textMuted
                            }

                            // Online / offline status dot
                            Rectangle {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.rightMargin: -1
                                anchors.bottomMargin: -1
                                width: 8
                                height: 8
                                radius: 4
                                color: devRow.modelData.online ? "#a6e3a1" : Colors.textMuted
                                border.width: 1.5
                                border.color: Colors.surface
                            }
                        }

                        Column {
                            anchors.left: devIconWrap.right
                            anchors.leftMargin: 10
                            anchors.right: ipPill.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: devRow.modelData.name
                                font.family: "Rubik"
                                font.weight: devRow.modelData.online ? Font.Medium : Font.Normal
                                font.pixelSize: 13
                                color: devRow.modelData.online ? Colors.text : Colors.textMuted
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: devRow.modelData.isSelf
                                      ? ("This PC" + (devRow.modelData.os ? (" · " + devRow.modelData.os) : ""))
                                      : ((devRow.modelData.os || "Device") + (devRow.modelData.online ? "" : " · Offline"))
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: devRow.modelData.isSelf ? Colors.primary : Colors.textMuted
                            }
                        }

                        Rectangle {
                            id: ipPill
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: ipRow.implicitWidth + 14
                            height: 24
                            radius: 10
                            color: devRow.isCopied
                                   ? Qt.rgba(0.651, 0.890, 0.631, 0.20)
                                   : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.65)
                            border.width: 1
                            border.color: devRow.isCopied ? "#a6e3a1" : Colors.border

                            Row {
                                id: ipRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: devRow.isCopied ? "Copied" : (devRow.modelData.ip || "—")
                                    font.family: "Comic Mono"
                                    font.pixelSize: 10
                                    color: devRow.isCopied ? "#a6e3a1" : (devRow.modelData.online ? Colors.secondary : Colors.textMuted)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: devRow.modelData.ip !== ""
                                    text: devRow.isCopied ? "\ue5ca" : "\ue14d"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 13
                                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                    color: devRow.isCopied ? "#a6e3a1" : Colors.textMuted
                                }
                            }
                        }
                    }

                    // Expanded list of all IPs (IPv4, IPv6, DNS) shown on right-click
                    Column {
                        anchors.top: devHeader.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 2
                        opacity: devRow.isExpanded ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: devRow.isExpanded ? 140 : 100; easing.type: Easing.OutCubic } }

                        Repeater {
                            model: devRow.modelData.allEntries || []

                            delegate: Rectangle {
                                id: entryRow
                                required property var modelData
                                readonly property bool entryCopied: view.copiedValue !== "" && view.copiedValue === entryRow.modelData.value

                                width: parent.width
                                height: 24
                                radius: 8
                                color: entryRow.entryCopied
                                       ? Qt.rgba(0.651, 0.890, 0.631, 0.18)
                                       : (entryHover.hovered
                                           ? Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.82)
                                           : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.48))
                                border.width: 1
                                border.color: entryRow.entryCopied ? "#a6e3a1" : "transparent"

                                HoverHandler { id: entryHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.copyValue(entryRow.modelData.value)
                                }

                                Text {
                                    id: entryTag
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 34
                                    text: entryRow.modelData.label
                                    font.family: "Gabarito"
                                    font.weight: Font.Bold
                                    font.pixelSize: 10
                                    color: Colors.primary
                                }

                                Text {
                                    anchors.left: entryTag.right
                                    anchors.leftMargin: 6
                                    anchors.right: entryIcon.left
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideMiddle
                                    text: entryRow.entryCopied ? "Copied" : entryRow.modelData.value
                                    font.family: "Comic Mono"
                                    font.pixelSize: 10
                                    color: entryRow.entryCopied ? "#a6e3a1" : Colors.text
                                }

                                Text {
                                    id: entryIcon
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: entryRow.entryCopied ? "\ue5ca" : "\ue14d"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 13
                                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                    color: entryRow.entryCopied ? "#a6e3a1" : (entryHover.hovered ? Colors.primary : Colors.textMuted)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
