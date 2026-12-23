pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    required property var appIconMap
    focus: active

    onVisibleChanged: {
        if (visible && active)
            view.forceActiveFocus()
    }

    signal requestOpen()
    signal requestClose()

    property var windows: []
    property int selectedIndex: 0
    property string scope: "workspace" // "workspace" | "all"
    property bool pendingOpen: false
    property int pendingStep: 1
    property string pendingScope: "workspace"
    property bool pendingCommit: false
    property string pendingFocusAddr: ""

    readonly property int cardSlotW: 156
    readonly property int cardSlotGap: 10
    readonly property int visibleCount: Math.max(1, Math.min(6, windows.length))
    readonly property real cardW: {
        if (visibleCount === 1)
            return Math.max(236, cardSlotW + 36)
        return Math.max(358, visibleCount * cardSlotW + Math.max(0, visibleCount - 1) * cardSlotGap + 36)
    }
    readonly property real cardH: 196

    readonly property var selectedWin: (selectedIndex >= 0 && selectedIndex < windows.length) ? windows[selectedIndex] : null

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function reset(): void {
        view.pendingOpen = false
        view.pendingCommit = false
    }

    function openAndStep(delta: int, reqScope: string): void {
        const sc = (reqScope === "all") ? "all" : "workspace"
        if (view.active && view.scope === sc && view.windows.length > 0) {
            view.step(delta)
            return
        }
        view.pendingOpen = true
        view.pendingCommit = false
        view.pendingStep = delta
        view.pendingScope = sc
        clientsProc.running = false
        clientsProc.running = true
    }

    function step(delta: int): void {
        const n = view.windows.length
        if (n <= 0)
            return
        let next = (view.selectedIndex + delta) % n
        if (next < 0)
            next += n
        view.selectedIndex = next
        view.ensureVisible(next)
    }

    function ensureVisible(idx: int): void {
        const itemX = idx * (view.cardSlotW + view.cardSlotGap)
        const itemRight = itemX + view.cardSlotW
        const viewW = rowFlick.width
        if (itemX < rowFlick.contentX)
            rowFlick.contentX = itemX
        else if (itemRight > rowFlick.contentX + viewW)
            rowFlick.contentX = Math.max(0, itemRight - viewW)
    }

    function focusWindow(addr: string): void {
        if (!addr || addr.length === 0)
            return
        Quickshell.execDetached([
            "hyprctl", "dispatch",
            "hl.dsp.focus({ window = \"address:" + addr + "\" })"
        ])
    }

    function commit(): void {
        if (view.pendingOpen) {
            view.pendingCommit = true
            return
        }
        if (!view.active)
            return
        const w = view.selectedWin
        const addr = (w && w.address) ? String(w.address) : ""
        view.requestClose()
        if (addr.length > 0) {
            view.pendingFocusAddr = addr
            focusDelayTimer.restart()
        }
    }

    function cancel(): void {
        view.pendingOpen = false
        view.pendingCommit = false
        view.requestClose()
    }

    function iconForClass(cls: string): string {
        const map = view.appIconMap
        if (!map || !cls)
            return ""
        const low = cls.toLowerCase().trim()
        if (map[low]) return String(map[low])
        if (map[cls]) return String(map[cls])
        const norm = low.replace(/[^a-z0-9]/g, "")
        if (norm && map[norm]) return String(map[norm])
        const first = low.split(/[\s._-]+/)[0]
        if (first && map[first]) return String(map[first])
        return ""
    }

    function wsLabel(wsName: string): string {
        if (!wsName) return "?"
        if (wsName.indexOf("special:") === 0) {
            const sub = wsName.substring(8)
            return sub === "magic" ? "Scratch" : sub
        }
        return "WS " + wsName
    }

    function appDisplayName(w: var): string {
        if (!w) return ""
        const cls = String(w.class || w.initialClass || "").trim()
        if (!cls) return String(w.title || "Window")
        return cls
            .replace(/^org\.[^.]+\./i, "")
            .replace(/[-_]+/g, " ")
            .replace(/\b\w/g, function(ch) { return ch.toUpperCase() })
    }

    Timer {
        id: focusDelayTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (view.pendingFocusAddr.length > 0) {
                const a = view.pendingFocusAddr
                view.pendingFocusAddr = ""
                view.focusWindow(a)
            }
        }
    }

    Process {
        id: clientsProc
        command: [
            "python3", "-c",
            "import json, subprocess\n" +
            "aw = json.loads(subprocess.check_output(['hyprctl', 'activeworkspace', '-j'], text=True))\n" +
            "mons = json.loads(subprocess.check_output(['hyprctl', 'monitors', '-j'], text=True))\n" +
            "ws = aw.get('name', '')\n" +
            "for m in mons:\n" +
            "    if m.get('focused'):\n" +
            "        sp = (m.get('specialWorkspace') or {}).get('name', '')\n" +
            "        if sp:\n" +
            "            ws = sp\n" +
            "        break\n" +
            "cs = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j'], text=True))\n" +
            "print(json.dumps({'ws': ws, 'clients': cs}))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                let curWs = ""
                try {
                    const data = JSON.parse(text)
                    curWs = String(data.ws || "")
                    const raw = Array.isArray(data.clients) ? data.clients : []
                    list = raw.filter(function(c) {
                        if (!c || c.mapped === false || c.hidden === true || !c.address)
                            return false
                        if (view.pendingScope === "workspace") {
                            const cws = String((c.workspace && c.workspace.name) || "")
                            return cws === curWs
                        }
                        return true
                    })
                    list.sort(function(a, b) {
                        const fa = Number(a.focusHistoryID ?? 999)
                        const fb = Number(b.focusHistoryID ?? 999)
                        return fa - fb
                    })
                } catch (e) {
                    list = []
                }

                view.pendingOpen = false
                if (list.length === 0) {
                    view.pendingCommit = false
                    return
                }

                view.scope = view.pendingScope
                view.windows = list
                let startIdx = 0
                if (list.length > 1)
                    startIdx = view.pendingStep >= 0 ? 1 : list.length - 1
                view.selectedIndex = startIdx
                rowFlick.contentX = 0
                view.ensureVisible(startIdx)

                if (view.pendingCommit) {
                    view.pendingCommit = false
                    const target = list[startIdx]
                    if (target && target.address)
                        view.focusWindow(String(target.address))
                    return
                }

                view.requestOpen()
                Qt.callLater(function() { view.focusDefault() })
            }
        }
    }

    Keys.onPressed: function(event) {
        if (!view.active)
            return
        if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
            view.step(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right) {
            view.step(1)
            event.accepted = true
        } else if (event.key === Qt.Key_Left) {
            view.step(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            view.commit()
            event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
            view.cancel()
            event.accepted = true
        }
    }

    Keys.onReleased: function(event) {
        if (!view.active)
            return
        if (view.scope === "workspace"
            && (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr || event.key === Qt.Key_Meta)) {
            view.commit()
            event.accepted = true
        } else if (view.scope === "all"
            && (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Meta)) {
            view.commit()
            event.accepted = true
        }
    }

    // Window cards strip
    Flickable {
        id: rowFlick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 18
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 128
        clip: true
        contentWidth: cardRow.implicitWidth
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds

        Behavior on contentX {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        Row {
            id: cardRow
            height: parent.height
            spacing: view.cardSlotGap
            x: Math.max(0, (rowFlick.width - cardRow.implicitWidth) / 2)

            Repeater {
                model: view.windows
                delegate: Rectangle {
                    id: winCard
                    required property var modelData
                    required property int index
                    readonly property bool isSel: view.selectedIndex === winCard.index
                    readonly property string iconUrl: view.iconForClass(String(winCard.modelData.class || winCard.modelData.initialClass || ""))
                    readonly property string wsText: view.wsLabel(String((winCard.modelData.workspace && winCard.modelData.workspace.name) || ""))
                    readonly property bool isScratch: wsText === "Scratch"

                    width: view.cardSlotW
                    height: 124
                    radius: 16
                    scale: isSel ? 1.0 : 0.96
                    color: isSel
                        ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.2)
                        : (wHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.72))
                    border.width: isSel ? 2 : 1
                    border.color: isSel ? Colors.primary : (wHover.hovered ? Colors.secondary : Colors.border)

                    Behavior on color { ColorAnimation { duration: 110 } }
                    Behavior on border.color { ColorAnimation { duration: 110 } }
                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                    HoverHandler { id: wHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.selectedIndex = winCard.index
                        onClicked: {
                            view.selectedIndex = winCard.index
                            view.commit()
                        }
                    }

                    // Workspace badge (shown in "all" mode)
                    Rectangle {
                        visible: view.scope === "all"
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 8
                        anchors.rightMargin: 8
                        height: 18
                        width: wsLbl.implicitWidth + 10
                        radius: 6
                        color: winCard.isScratch
                            ? Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.24)
                            : Colors.background
                        border.width: 1
                        border.color: winCard.isSel ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.45) : Colors.border

                        Text {
                            id: wsLbl
                            anchors.centerIn: parent
                            text: winCard.wsText
                            font.family: "Rubik"
                            font.weight: Font.Bold
                            font.pixelSize: 9
                            color: winCard.isSel ? Colors.primary : Colors.textMuted
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 4
                        width: parent.width - 20
                        spacing: 7

                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 44
                            height: 44

                            Image {
                                id: winIconImg
                                anchors.fill: parent
                                visible: winCard.iconUrl.length > 0 && status === Image.Ready
                                source: winCard.iconUrl
                                sourceSize.width: 64
                                sourceSize.height: 64
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                visible: !(winCard.iconUrl.length > 0 && winIconImg.status === Image.Ready)
                                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                                Text {
                                    anchors.centerIn: parent
                                    text: "\ue8f0"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 22
                                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                    color: Colors.primary
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 1

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: view.appDisplayName(winCard.modelData)
                                font.family: "Rubik"
                                font.weight: winCard.isSel ? Font.Bold : Font.Medium
                                font.pixelSize: 12
                                color: winCard.isSel ? Colors.text : Colors.textMuted
                            }

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: String(winCard.modelData.title || "")
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: Colors.textMuted
                                opacity: winCard.isSel ? 0.9 : 0.65
                            }
                        }
                    }
                }
            }
        }
    }

    // Bottom info bar
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.bottomMargin: 12
        height: 28

        Text {
            anchors.left: parent.left
            anchors.right: hintText.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: view.selectedWin ? String(view.selectedWin.title || view.appDisplayName(view.selectedWin)) : ""
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 13
            color: Colors.text
        }

        Text {
            id: hintText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: view.windows.length <= 1
                ? "Release " + (view.scope === "all" ? "Super" : "Alt")
                : (view.scope === "all"
                    ? "All windows  ·  Tab / ⇧Tab  ·  Release Super"
                    : "This workspace  ·  Tab / ⇧Tab  ·  Release Alt")
            font.family: "Rubik"
            font.weight: Font.Medium
            font.pixelSize: 11
            color: Colors.textMuted
            opacity: 0.78
        }
    }
}
