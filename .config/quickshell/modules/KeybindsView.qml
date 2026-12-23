pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    readonly property real cardW: 780
    readonly property real cardH: 492

    // Active modifier toggles on the visual keyboard (opens showing Super binds)
    property bool modSuper: true
    property bool modCtrl: false
    property bool modAlt: false
    property bool modShift: false

    // Hovered keycap ID (e.g. "K", "SPACE", "RETURN", "PRINT") or clicked list item
    property string hoveredKeyId: ""
    property string selectedBindSig: ""
    property var binds: []

    readonly property string keybindsPath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "")
        + "/.config/hypr/modules/keybinds.lua"

    FileView {
        id: keybindsFile
        path: view.keybindsPath
        watchChanges: true
        printErrors: false
        onLoaded: view.parseKeybinds(text())
        onFileChanged: reload()
    }

    onActiveChanged: {
        if (active) {
            keybindsFile.reload()
            view.hoveredKeyId = ""
            view.selectedBindSig = ""
            view.modSuper = true
            view.modCtrl = false
            view.modAlt = false
            view.modShift = false
        }
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function reset(): void {
        view.hoveredKeyId = ""
        view.selectedBindSig = ""
        view.modSuper = true
        view.modCtrl = false
        view.modAlt = false
        view.modShift = false
        listScroll.contentY = 0
    }

    function normalizeKeyId(k: string): string {
        const up = String(k ?? "").trim().toUpperCase()
        if (up === "RETURN" || up === "ENTER") return "RETURN"
        if (up === "ESCAPE" || up === "ESC") return "ESC"
        if (up === "SPACE") return "SPACE"
        if (up === "PRINT") return "PRINT"
        if (up === "LEFT") return "LEFT"
        if (up === "RIGHT") return "RIGHT"
        if (up === "UP") return "UP"
        if (up === "DOWN") return "DOWN"
        if (up === "TAB") return "TAB"
        if (up === "BACKSPACE") return "BKSP"
        return up
    }

    function describeAction(rhs: string): string {
        const r = rhs.trim()
        if (r.includes("open-browser.sh") && r.includes("--private")) return "Browser (incognito)"
        if (r.includes("open-browser.sh")) return "Default browser"
        if (r.includes("wallpaper toggle")) return "Wallpaper picker"
        if (r.includes("theme toggle")) return "Theme switcher"
        if (r.includes("control toggle")) return "Control center"
        if (r.includes("powerprofile toggle")) return "Power profiles"
        if (r.includes("resources toggle")) return "Resource monitor"
        if (r.includes("tailscale toggle")) return "Tailscale menu"
        if (r.includes("clipboard toggle")) return "Clipboard history"
        if (r.includes("keybinds toggle")) return "Keyboard shortcuts"
        if (r.includes("settings toggle")) return "Settings panel"
        if (r.includes("notifications toggle")) return "Notifications"
        if (r.includes("switcher nextAll")) return "All windows (next)"
        if (r.includes("switcher prevAll")) return "All windows (prev)"
        if (r.includes("switcher next")) return "Workspace windows (next)"
        if (r.includes("switcher prev")) return "Workspace windows (prev)"
        if (r.includes("switcher commit")) return "Commit window switch"
        if (r.includes("power toggle")) return "Power menu"
        if (r.includes("launcher toggle")) return "App launcher"
        if (r.includes("todo toggle")) return "Todo list"
        if (r.includes("lockscreen lock")) return "Lock screen"
        if (r.includes("screenshot region")) return "Screenshot region"
        if (r.includes("screenshot full")) return "Screenshot full"
        if (r.includes("kitty -e agy")) return "Launch Agy"
        if (r.includes("exec_cmd(terminal)")) return "Open terminal (kitty)"
        if (r.includes("exec_cmd(fileManager)")) return "File manager (kura)"
        if (r.includes("kura --new-window")) return "File manager (kura)"
        if (r.includes("exec_cmd(menu)")) return "Hyprlauncher"
        if (r.includes("codium")) return "VSCodium"
        if (r.includes("window.close()")) return "Close window"
        if (r.includes("hyprshutdown") || r.includes("hl.dsp.exit()")) return "Exit Hyprland"
        if (r.includes("window.float")) return "Toggle float"
        if (r.includes("window.pseudo")) return "Toggle pseudo"
        if (r.includes("togglesplit")) return "Toggle split"
        if (r.includes("toggle_special")) return "Toggle scratchpad"
        if (r.includes("special:magic")) return "Move to scratchpad"
        if (r.includes('direction = "left"')) return "Focus left"
        if (r.includes('direction = "right"')) return "Focus right"
        if (r.includes('direction = "up"')) return "Focus up"
        if (r.includes('direction = "down"')) return "Focus down"
        return r.replace(/hl\.dsp\.exec_cmd\(|\)|"/g, "").trim()
    }

    function parseKeybinds(raw: string): void {
        const out = []
        const seen = {}
        const lines = String(raw ?? "").split(/\r?\n/)

        const addBind = (modsArr, keyId, label, action, isSpecial) => {
            const normMods = modsArr.map(m => m.toUpperCase()).filter(Boolean)
            const hasS = normMods.indexOf("SUPER") >= 0
            const hasC = normMods.indexOf("CTRL") >= 0
            const hasA = normMods.indexOf("ALT") >= 0
            const hasSh = normMods.indexOf("SHIFT") >= 0
            const sig = (hasS ? "S" : "") + (hasC ? "C" : "") + (hasA ? "A" : "") + (hasSh ? "H" : "") + ":" + keyId
            if (seen[sig])
                return
            seen[sig] = true
            out.push({
                sig: sig,
                keyId: keyId,
                modSuper: hasS,
                modCtrl: hasC,
                modAlt: hasA,
                modShift: hasSh,
                combo: label,
                action: action,
                isSpecial: !!isSpecial
            })
        }

        // Parse simple hl.bind(...) lines (including single-line & wrapped lines)
        let buf = ""
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim()
            if (!line || line.startsWith("--"))
                continue
            if (line.startsWith("hl.bind(") || buf.length > 0) {
                buf += (buf.length > 0 ? " " : "") + line
                // Wait until paren closes
                let depth = 0
                for (let j = 0; j < buf.length; j++) {
                    if (buf[j] === "(") depth++
                    else if (buf[j] === ")") depth--
                }
                if (depth > 0)
                    continue

                const stmt = buf
                buf = ""

                // Skip lid switch, mouse, XF86 hardware keys (listed cleanly below), and loop template
                if (stmt.includes("Lid Switch") || stmt.includes("mouse") || stmt.includes("XF86") || stmt.includes(".. key"))
                    continue

                const m = stmt.match(/hl\.bind\(\s*(?:mainMod\s*\.\.\s*"([^"]*)"|"([^"]*)")\s*,\s*(.*)\)\s*$/)
                if (!m)
                    continue
                const isMain = m[1] !== undefined
                const rawCombo = (isMain ? "SUPER" + m[1] : m[2]).trim()
                const parts = rawCombo.split("+").map(s => s.trim()).filter(Boolean)
                if (parts.length === 0)
                    continue
                const keyPart = parts[parts.length - 1]
                const mods = parts.slice(0, parts.length - 1)
                const keyId = view.normalizeKeyId(keyPart)
                const niceMods = mods.map(x => x.charAt(0).toUpperCase() + x.slice(1).toLowerCase())
                const niceKey = keyId === "RETURN" ? "Enter"
                    : keyId === "ESC" ? "Esc"
                    : keyId === "SPACE" ? "Space"
                    : keyId === "PRINT" ? "Print"
                    : keyId === "LEFT" ? "←"
                    : keyId === "RIGHT" ? "→"
                    : keyId === "UP" ? "↑"
                    : keyId === "DOWN" ? "↓"
                    : keyId
                const label = niceMods.concat([niceKey]).join(" + ")
                addBind(mods, keyId, label, view.describeAction(m[3]), false)
            }
        }

        // Add workspace loop binds (1–0) explicitly so they light up the number row cleanly
        for (let ws = 1; ws <= 10; ws++) {
            const k = String(ws % 10)
            addBind(["SUPER"], k, "Super + " + k, "Workspace " + ws, false)
            addBind(["SUPER", "SHIFT"], k, "Super + Shift + " + k, "Move to WS " + ws, false)
        }

        // Add compact reference entries for mouse / media
        view.binds = out
    }

    function activeModMatch(b): bool {
        return b.modSuper === view.modSuper
            && b.modCtrl === view.modCtrl
            && b.modAlt === view.modAlt
            && b.modShift === view.modShift
    }

    function bindForExactMods(keyId: string): var {
        for (let i = 0; i < view.binds.length; i++) {
            const b = view.binds[i]
            if (b.keyId === keyId && view.activeModMatch(b))
                return b
        }
        return null
    }

    function hasAnyBind(keyId: string): bool {
        for (let i = 0; i < view.binds.length; i++) {
            if (view.binds[i].keyId === keyId)
                return true
        }
        return false
    }

    function selectedBind(): var {
        if (view.selectedBindSig.length > 0) {
            for (let i = 0; i < view.binds.length; i++) {
                if (view.binds[i].sig === view.selectedBindSig)
                    return view.binds[i]
            }
        }
        return null
    }

    readonly property var readoutBind: {
        if (view.hoveredKeyId.length > 0) {
            const exact = view.bindForExactMods(view.hoveredKeyId)
            if (exact)
                return exact
            for (let i = 0; i < view.binds.length; i++) {
                if (view.binds[i].keyId === view.hoveredKeyId)
                    return view.binds[i]
            }
        }
        return view.selectedBind()
    }

    readonly property var visibleBinds: {
        const out = []
        for (let i = 0; i < view.binds.length; i++) {
            const b = view.binds[i]
            // Collapse individual workspace number rows into clean single-line ranges in the list
            if ((b.action.startsWith("Workspace ") && b.keyId !== "1") || (b.action.startsWith("Move to WS ") && b.keyId !== "1"))
                continue
            if (b.action === "Workspace 1") {
                out.push({ sig: b.sig, keyId: "1", modSuper: true, modCtrl: false, modAlt: false, modShift: false, combo: "Super + 1–0", action: "Switch workspace" })
                continue
            }
            if (b.action === "Move to WS 1") {
                out.push({ sig: b.sig, keyId: "1", modSuper: true, modCtrl: false, modAlt: false, modShift: true, combo: "Super + Shift + 1–0", action: "Move to workspace" })
                continue
            }
            out.push(b)
        }
        return out
    }

    function toggleModifier(id: string): void {
        view.selectedBindSig = ""
        if (id === "SUPER") view.modSuper = !view.modSuper
        else if (id === "CTRL") view.modCtrl = !view.modCtrl
        else if (id === "ALT") view.modAlt = !view.modAlt
        else if (id === "SHIFT") view.modShift = !view.modShift
    }

    function selectBind(b): void {
        if (!b)
            return
        view.modSuper = b.modSuper
        view.modCtrl = b.modCtrl
        view.modAlt = b.modAlt
        view.modShift = b.modShift
        view.selectedBindSig = b.sig
    }

    readonly property string activeModSummary: {
        const m = []
        if (view.modSuper) m.push("Super")
        if (view.modCtrl) m.push("Ctrl")
        if (view.modAlt) m.push("Alt")
        if (view.modShift) m.push("Shift")
        return m.length > 0 ? m.join(" + ") : "No modifier"
    }

    // Visual ANSI keyboard geometry (width in key units, gap 4px)
    readonly property var keyRows: [
        [
            { id: "ESC", label: "Esc", w: 1.0 },
            { id: "1", label: "1", w: 1.0 },
            { id: "2", label: "2", w: 1.0 },
            { id: "3", label: "3", w: 1.0 },
            { id: "4", label: "4", w: 1.0 },
            { id: "5", label: "5", w: 1.0 },
            { id: "6", label: "6", w: 1.0 },
            { id: "7", label: "7", w: 1.0 },
            { id: "8", label: "8", w: 1.0 },
            { id: "9", label: "9", w: 1.0 },
            { id: "0", label: "0", w: 1.0 },
            { id: "-", label: "-", w: 1.0 },
            { id: "=", label: "=", w: 1.0 },
            { id: "BKSP", label: "⌫", w: 1.6 },
            { id: "PRINT", label: "Prt", w: 1.15 }
        ],
        [
            { id: "TAB", label: "Tab", w: 1.4 },
            { id: "Q", label: "Q", w: 1.0 },
            { id: "W", label: "W", w: 1.0 },
            { id: "E", label: "E", w: 1.0 },
            { id: "R", label: "R", w: 1.0 },
            { id: "T", label: "T", w: 1.0 },
            { id: "Y", label: "Y", w: 1.0 },
            { id: "U", label: "U", w: 1.0 },
            { id: "I", label: "I", w: 1.0 },
            { id: "O", label: "O", w: 1.0 },
            { id: "P", label: "P", w: 1.0 },
            { id: "[", label: "[", w: 1.0 },
            { id: "]", label: "]", w: 1.0 },
            { id: "\\", label: "\\", w: 2.35 }
        ],
        [
            { id: "CAPS", label: "Caps", w: 1.65 },
            { id: "A", label: "A", w: 1.0 },
            { id: "S", label: "S", w: 1.0 },
            { id: "D", label: "D", w: 1.0 },
            { id: "F", label: "F", w: 1.0 },
            { id: "G", label: "G", w: 1.0 },
            { id: "H", label: "H", w: 1.0 },
            { id: "J", label: "J", w: 1.0 },
            { id: "K", label: "K", w: 1.0 },
            { id: "L", label: "L", w: 1.0 },
            { id: ";", label: ";", w: 1.0 },
            { id: "'", label: "'", w: 1.0 },
            { id: "RETURN", label: "Enter", w: 3.1 }
        ],
        [
            { id: "SHIFT", label: "Shift", w: 2.15, mod: true },
            { id: "Z", label: "Z", w: 1.0 },
            { id: "X", label: "X", w: 1.0 },
            { id: "C", label: "C", w: 1.0 },
            { id: "V", label: "V", w: 1.0 },
            { id: "B", label: "B", w: 1.0 },
            { id: "N", label: "N", w: 1.0 },
            { id: "M", label: "M", w: 1.0 },
            { id: ",", label: ",", w: 1.0 },
            { id: ".", label: ".", w: 1.0 },
            { id: "/", label: "/", w: 1.0 },
            { id: "SHIFT", label: "Shift", w: 2.45, mod: true },
            { id: "UP", label: "↑", w: 1.15 }
        ],
        [
            { id: "CTRL", label: "Ctrl", w: 1.3, mod: true },
            { id: "SUPER", label: "Super", w: 1.35, mod: true },
            { id: "ALT", label: "Alt", w: 1.25, mod: true },
            { id: "SPACE", label: "Space", w: 5.95 },
            { id: "ALT", label: "Alt", w: 1.2, mod: true },
            { id: "CTRL", label: "Ctrl", w: 1.25, mod: true },
            { id: "LEFT", label: "←", w: 1.15 },
            { id: "DOWN", label: "↓", w: 1.15 },
            { id: "RIGHT", label: "→", w: 1.15 }
        ]
    ]

    Keys.onEscapePressed: view.requestClose()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Shift) { view.modShift = true; event.accepted = true }
        else if (event.key === Qt.Key_Control) { view.modCtrl = true; event.accepted = true }
        else if (event.key === Qt.Key_Alt) { view.modAlt = true; event.accepted = true }
    }
    Keys.onReleased: (event) => {
        if (event.key === Qt.Key_Shift) { view.modShift = false; event.accepted = true }
        else if (event.key === Qt.Key_Control) { view.modCtrl = false; event.accepted = true }
        else if (event.key === Qt.Key_Alt) { view.modAlt = false; event.accepted = true }
    }

    // Header
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        height: 28

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\ue312" // keyboard
                font.family: "Material Symbols Rounded"
                font.pixelSize: 19
                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                color: Colors.primary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Keyboard Shortcuts"
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.text
            }
        }

        // Active modifier / live readout pill
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 24
            width: Math.min(readoutText.implicitWidth + 18, 420)
            radius: 12
            color: view.readoutBind
                ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                : Colors.surfaceAlt
            border.width: 1
            border.color: view.readoutBind ? Colors.primary : Colors.border

            Behavior on color { ColorAnimation { duration: 130 } }
            Behavior on border.color { ColorAnimation { duration: 130 } }

            Text {
                id: readoutText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 404)
                elide: Text.ElideRight
                text: view.readoutBind
                    ? (view.readoutBind.combo + "  ·  " + view.readoutBind.action)
                    : ("Layer: " + view.activeModSummary + "  ·  click modifiers to explore")
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 11
                color: view.readoutBind ? Colors.primary : Colors.textMuted
            }
        }
    }

    // Visual ANSI keyboard tray
    Rectangle {
        id: kbTray
        anchors.top: headerRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 10
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 214
        radius: 16
        color: Colors.background
        border.width: 1
        border.color: Colors.border

        readonly property real unitW: 42.5
        readonly property real keyGap: 4
        readonly property real rowH: 36

        Column {
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: view.keyRows
                delegate: Row {
                    required property var modelData
                    spacing: kbTray.keyGap

                    Repeater {
                        model: modelData
                        delegate: Rectangle {
                            id: keyCap
                            required property var modelData
                            readonly property string kid: keyCap.modelData.id
                            readonly property bool isMod: !!keyCap.modelData.mod
                            readonly property bool modActive:
                                (kid === "SUPER" && view.modSuper)
                                || (kid === "CTRL" && view.modCtrl)
                                || (kid === "ALT" && view.modAlt)
                                || (kid === "SHIFT" && view.modShift)
                            readonly property var exactBind: isMod ? null : view.bindForExactMods(kid)
                            readonly property bool isLit: !!exactBind
                            readonly property bool isSelectedTarget: {
                                const sb = view.selectedBind()
                                return sb && sb.keyId === kid && view.activeModMatch(sb)
                            }
                            readonly property bool hasOtherBind: !isMod && !isLit && view.hasAnyBind(kid)

                            width: keyCap.modelData.w * kbTray.unitW + Math.max(0, keyCap.modelData.w - 1) * kbTray.keyGap
                            height: kbTray.rowH
                            radius: 8

                            color: modActive
                                ? Colors.primary
                                : (isSelectedTarget
                                    ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.34)
                                    : (isLit
                                        ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, keyHover.hovered ? 0.30 : 0.17)
                                        : (keyHover.hovered ? Colors.border : Colors.surfaceAlt)))

                            border.width: (modActive || isLit || isSelectedTarget) ? 1.5 : 1
                            border.color: (modActive || isLit || isSelectedTarget)
                                ? Colors.primary
                                : (keyHover.hovered ? Colors.secondary : Colors.border)

                            scale: keyMouse.pressed ? 0.94 : 1.0
                            Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: keyCap.modelData.label
                                font.family: "Rubik"
                                font.weight: (keyCap.modActive || keyCap.isLit) ? Font.Bold : Font.Medium
                                font.pixelSize: keyCap.modelData.label.length > 2 ? 10 : 12
                                color: keyCap.modActive
                                    ? Colors.onprimary
                                    : (keyCap.isLit ? Colors.primary : Colors.text)
                                opacity: (keyCap.modActive || keyCap.isLit || keyCap.hasOtherBind || keyHover.hovered) ? 1.0 : 0.65
                            }

                            // Subtle dot indicating this key has a shortcut under another modifier layer
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 3
                                width: 4
                                height: 4
                                radius: 2
                                visible: keyCap.hasOtherBind
                                color: Colors.secondary
                                opacity: 0.55
                            }

                            HoverHandler {
                                id: keyHover
                                onHoveredChanged: {
                                    if (hovered && !keyCap.isMod && (keyCap.isLit || keyCap.hasOtherBind))
                                        view.hoveredKeyId = keyCap.kid
                                    else if (!hovered && view.hoveredKeyId === keyCap.kid)
                                        view.hoveredKeyId = ""
                                }
                            }

                            MouseArea {
                                id: keyMouse
                                anchors.fill: parent
                                cursorShape: (keyCap.isMod || keyCap.isLit || keyCap.hasOtherBind) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (keyCap.isMod) {
                                        view.toggleModifier(keyCap.kid)
                                    } else if (keyCap.exactBind) {
                                        view.selectBind(keyCap.exactBind)
                                    } else if (keyCap.hasOtherBind) {
                                        for (let i = 0; i < view.binds.length; i++) {
                                            if (view.binds[i].keyId === keyCap.kid) {
                                                view.selectBind(view.binds[i])
                                                break
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Compact 2-column shortcuts reference list
    Flickable {
        id: listScroll
        anchors.top: kbTray.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.bottomMargin: 14
        clip: true
        contentWidth: width
        contentHeight: bindGrid.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Grid {
            id: bindGrid
            width: listScroll.width
            columns: 2
            columnSpacing: 8
            rowSpacing: 6

            Repeater {
                model: view.visibleBinds
                delegate: Rectangle {
                    id: bRow
                    required property var modelData
                    readonly property bool isMatch: view.activeModMatch(bRow.modelData)
                    readonly property bool isSel: view.selectedBindSig === bRow.modelData.sig

                    width: (bindGrid.width - bindGrid.columnSpacing) / 2
                    height: 30
                    radius: 10
                    color: isSel
                        ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)
                        : (isMatch
                            ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.09)
                            : (rowHover.hovered ? Colors.surfaceAlt : Colors.background))
                    border.width: 1
                    border.color: (isSel || isMatch) ? Colors.primary : (rowHover.hovered ? Colors.secondary : Colors.border)

                    Behavior on color { ColorAnimation { duration: 110 } }
                    Behavior on border.color { ColorAnimation { duration: 110 } }

                    HoverHandler { id: rowHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.selectBind(bRow.modelData)
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - comboPill.width - 26
                        elide: Text.ElideRight
                        text: bRow.modelData.action
                        font.family: "Rubik"
                        font.weight: (bRow.isMatch || bRow.isSel) ? Font.Medium : Font.Normal
                        font.pixelSize: 12
                        color: (bRow.isMatch || bRow.isSel) ? Colors.text : Colors.textMuted
                    }

                    Rectangle {
                        id: comboPill
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        height: 20
                        width: comboLbl.implicitWidth + 12
                        radius: 6
                        color: (bRow.isMatch || bRow.isSel)
                            ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                            : Colors.surfaceAlt

                        Text {
                            id: comboLbl
                            anchors.centerIn: parent
                            text: bRow.modelData.combo
                            font.family: "Rubik"
                            font.weight: Font.Medium
                            font.pixelSize: 10
                            color: (bRow.isMatch || bRow.isSel) ? Colors.primary : Colors.secondary
                        }
                    }
                }
            }
        }
    }
}
