pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    property var chats: []
    property string selectedId: ""
    property string outputText: ""
    property string outputHtml: ""
    property var history: []
    property int historyIdx: -1
    property bool busy: false
    property bool stateLoaded: false
    property bool sidebarOpen: true
    property string activeReply: ""
    property string activeErr: ""
    property string lastStepSig: ""

    readonly property bool selectedIsActive: {
        for (let i = 0; i < view.chats.length; i++) {
            if (view.chats[i] && view.chats[i].id === view.selectedId)
                return view.chats[i].status === "active"
        }
        return false
    }

    readonly property string helperScript:
        "s=\"$HOME/.config/quickshell/scripts/qs-agy.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/qs-agy.py\"; exec python3 \"$s\" "
    readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-agy-state.json"
    readonly property string kittyThemePath: (Quickshell.env("HOME") || "") + "/.config/kitty/current-theme.conf"

    // Matched to ~/.config/kitty/kitty.conf + current-theme.conf
    property color termFg: Colors.text
    property color termCursor: Colors.primary
    property color termSelBg: "#733334"
    property color termSelFg: "#ffdad9"
    property string colMuted: "#a08c8b"
    property string colGreen: "#7aff91"
    property string colYellow: "#ffe285"
    property string colBlue: "#85c2ff"
    property string colMagenta: "#f68fff"
    property string colCyan: "#7afffb"
    property string colCodeBg: "#271d1d"

    readonly property real cardW: 1020
    readonly property real cardH: 540

    Keys.onEscapePressed: view.requestClose()

    FileView {
        id: themeFile
        path: view.kittyThemePath
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: view.loadTheme()
    }

    function loadTheme(): void {
        const raw = themeFile.text() ?? ""
        const lines = raw.split(/\r?\n/)
        for (let i = 0; i < lines.length; i++) {
            const s = lines[i].trim()
            if (!s || s.startsWith("#")) continue
            const parts = s.split(/\s+/)
            if (parts.length < 2 || !parts[1].startsWith("#")) continue
            const k = parts[0]
            const v = parts[1]
            if (k === "foreground") view.termFg = v
            else if (k === "cursor") view.termCursor = v
            else if (k === "selection_background") view.termSelBg = v
            else if (k === "selection_foreground") view.termSelFg = v
            else if (k === "color0") view.colCodeBg = v
            else if (k === "color2") view.colGreen = v
            else if (k === "color3") view.colYellow = v
            else if (k === "color4") view.colBlue = v
            else if (k === "color5") view.colMagenta = v
            else if (k === "color6") view.colCyan = v
            else if (k === "color8") view.colMuted = v
        }
    }

    Component.onCompleted: view.loadTheme()

    function escHtml(s: string): string {
        return String(s ?? "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
    }

    function formatInline(raw: string): string {
        let s = view.escHtml(raw)
        // Markdown links [label](url)
        s = s.replace(/\[([^\]]+)\]\(([^)]+)\)/g, "<span style=\"color:" + view.colBlue + ";text-decoration:underline\">$1</span>")
        // Inline code `...`
        s = s.replace(/`([^`]+)`/g, "<span style=\"color:" + view.colCyan + ";background-color:" + view.colCodeBg + "\">&nbsp;$1&nbsp;</span>")
        // Bold **...**
        s = s.replace(/\*\*([^*]+)\*\*/g, "<span style=\"font-weight:bold;color:#f0dedd\">$1</span>")
        // Italic *...*
        s = s.replace(/(^|[^*])\*([^*\n]+)\*/g, "$1<span style=\"font-style:italic\">$2</span>")
        return s
    }

    function formatMarkdown(raw: string): string {
        const lines = String(raw ?? "").split(/\r?\n/)
        const out = []
        let inCode = false
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i]
            if (line.trim().startsWith("```")) {
                inCode = !inCode
                const lang = line.trim().slice(3).trim()
                if (inCode)
                    out.push("<span style=\"color:" + view.colMuted + ";font-style:italic\">" + (lang ? "─── " + view.escHtml(lang) + " ───" : "───────────") + "</span>")
                else
                    out.push("<span style=\"color:" + view.colMuted + "\">───────────</span>")
                continue
            }
            if (inCode) {
                const esc = view.escHtml(line).replace(/ /g, "&nbsp;")
                out.push("<span style=\"color:" + view.colGreen + ";background-color:" + view.colCodeBg + "\">&nbsp;" + esc + "&nbsp;</span>")
                continue
            }
            const hm = line.match(/^(#{1,4})\s+(.*)$/)
            if (hm) {
                const hcol = hm[1].length === 1 ? String(view.termCursor) : (hm[1].length === 2 ? view.colBlue : view.colMagenta)
                out.push("<span style=\"color:" + hcol + ";font-weight:bold\">" + view.formatInline(hm[2]) + "</span>")
                continue
            }
            const bm = line.match(/^(\s*)[-*]\s+(.*)$/)
            if (bm) {
                const pad = bm[1].replace(/ /g, "&nbsp;")
                out.push(pad + "<span style=\"color:" + String(view.termCursor) + "\">•</span> " + view.formatInline(bm[2]))
                continue
            }
            const nm = line.match(/^(\s*\d+\.)\s+(.*)$/)
            if (nm) {
                out.push("<span style=\"color:" + view.colYellow + ";font-weight:bold\">" + view.escHtml(nm[1]).replace(/ /g, "&nbsp;") + "</span> " + view.formatInline(nm[2]))
                continue
            }
            out.push(view.formatInline(line))
        }
        return out.join("<br>")
    }

    function appendRawHtml(chunk: string): void {
        view.outputHtml += chunk
        view.scrollBottom()
    }

    FileView {
        id: stateFile
        path: view.statePath
        blockLoading: true
        printErrors: false
    }

    function loadStateOnce(): void {
        if (view.stateLoaded)
            return
        view.stateLoaded = true
        try {
            const raw = (stateFile.text() ?? "").trim()
            if (raw.length > 0) {
                const p = JSON.parse(raw)
                if (p && typeof p.selectedId === "string")
                    view.selectedId = p.selectedId
            }
        } catch (e) {}
    }

    function saveState(): void {
        stateFile.setText(JSON.stringify({ selectedId: view.selectedId }))
    }

    function refreshChats(): void {
        listProc.running = false
        listProc.running = true
    }

    function loadTranscript(convId: string): void {
        if (!convId || convId.length === 0) {
            view.outputText = ""
            view.outputHtml = ""
            return
        }
        trProc.command = ["/bin/sh", "-c", view.helperScript + "transcript \"$1\"", "qs-agy-tr", convId]
        trProc.running = false
        trProc.running = true
    }

    function selectChat(convId: string): void {
        view.selectedId = convId
        view.saveState()
        view.loadTranscript(convId)
        cmdInput.forceActiveFocus()
    }

    function newChat(): void {
        if (agyProc.running)
            agyProc.running = false
        view.busy = false
        view.selectedId = ""
        view.outputText = ""
        view.outputHtml = ""
        view.saveState()
        cmdInput.forceActiveFocus()
    }

    function scrollBottom(): void {
        Qt.callLater(() => {
            if (outFlick.contentHeight > outFlick.height)
                outFlick.contentY = outFlick.contentHeight - outFlick.height
        })
    }

    function formatMessagesHtml(msgs): string {
        if (!Array.isArray(msgs) || msgs.length === 0)
            return ""
        const parts = []
        for (let i = 0; i < msgs.length; i++) {
            const m = msgs[i]
            if (!m) continue
            if (m.role === "user") {
                parts.push("<span style=\"color:" + String(view.termCursor) + ";font-weight:bold\">❯&nbsp;</span><span style=\"color:" + view.colYellow + ";font-weight:bold\">" + view.escHtml(String(m.text ?? "")).replace(/\n/g, "<br>") + "</span>")
            } else if (m.role === "thinking") {
                parts.push("<span style=\"color:" + view.colMagenta + ";font-style:italic\">💭&nbsp;" + view.escHtml(String(m.text ?? "")) + "</span>")
            } else if (m.role === "tool") {
                parts.push("<span style=\"color:" + view.colCyan + "\">⚙&nbsp;" + view.escHtml(String(m.text ?? "")) + "</span>")
            } else if (m.role === "error") {
                parts.push("<span style=\"color:#f38ba8;font-weight:bold\">✗&nbsp;" + view.escHtml(String(m.text ?? "")) + "</span>")
            } else {
                parts.push(view.formatMarkdown(String(m.text ?? "")) + "<br>")
            }
        }
        if (view.busy && view.activeReply.length > 0)
            parts.push(view.formatMarkdown(view.activeReply))
        else if (view.busy || view.selectedIsActive)
            parts.push("<span style=\"color:" + view.colMuted + ";font-style:italic\">⋯ working…</span>")
        return parts.join("<br>")
    }

    function runPrompt(): void {
        const cmd = cmdInput.text
        const trimmed = cmd.trim()
        cmdInput.text = ""
        view.historyIdx = -1
        if (trimmed.length === 0)
            return
        if (view.history.length === 0 || view.history[0] !== cmd) {
            const h = [cmd].concat(view.history)
            if (h.length > 200) h.length = 200
            view.history = h
        }
        if (trimmed === "clear") {
            view.outputText = ""
            view.outputHtml = ""
            return
        }
        if (trimmed === "/new") {
            view.newChat()
            return
        }
        if (view.busy)
            return

        view.appendRawHtml((view.outputHtml.length > 0 ? "<br><br>" : "") + "<span style=\"color:" + String(view.termCursor) + ";font-weight:bold\">❯&nbsp;</span><span style=\"color:" + view.colYellow + ";font-weight:bold\">" + view.escHtml(trimmed) + "</span><br>")
        view.activeReply = ""
        view.activeErr = ""
        view.busy = true

        const args = ["agy", "-p", trimmed, "--output-format", "text"]
        if (view.selectedId.length > 0)
            args.push("--conversation", view.selectedId)
        agyProc.command = args
        agyProc.running = false
        agyProc.running = true
    }

    function stopRun(): void {
        if (agyProc.running) {
            agyProc.running = false
            view.busy = false
            view.appendRawHtml("<span style=\"color:#f38ba8\">^C</span><br>")
        }
    }

    onActiveChanged: {
        if (active) {
            view.loadStateOnce()
            view.refreshChats()
            if (view.selectedId.length > 0)
                view.loadTranscript(view.selectedId)
            trPollTimer.restart()
            listPollTimer.restart()
        } else {
            trPollTimer.stop()
            listPollTimer.stop()
        }
    }

    function focusDefault(): void {
        view.loadStateOnce()
        cmdInput.forceActiveFocus()
    }

    // Fast live transcript poll (runs even while busy so thoughts & tools stream live)
    Timer {
        id: trPollTimer
        interval: 700
        repeat: true
        running: false
        onTriggered: {
            if (!view.active || view.selectedId.length === 0)
                return
            if (!trProc.running)
                view.loadTranscript(view.selectedId)
        }
    }

    Timer {
        id: listPollTimer
        interval: 3000
        repeat: true
        running: false
        onTriggered: {
            if (!view.active) return
            if (!listProc.running)
                view.refreshChats()
        }
    }

    Process {
        id: listProc
        command: ["/bin/sh", "-c", view.helperScript + "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    if (Array.isArray(parsed)) {
                        view.chats = parsed
                        if (view.selectedId.length === 0 && parsed.length > 0 && view.outputText.length === 0 && !view.busy) {
                            view.selectedId = parsed[0].id
                            view.saveState()
                            view.loadTranscript(view.selectedId)
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: trProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    if (Array.isArray(parsed)) {
                        const nearBottom = (outFlick.contentHeight - outFlick.height - outFlick.contentY) < 80
                        const prev = view.outputHtml
                        const next = view.formatMessagesHtml(parsed)
                        if (next !== prev) {
                            view.outputHtml = next
                            if (nearBottom || prev.length === 0)
                                view.scrollBottom()
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: agyProc
        stdout: SplitParser {
            onRead: (line) => {
                view.activeReply += line + "\n"
                view.appendRawHtml(view.formatMarkdown(line) + "<br>")
            }
        }
        stderr: SplitParser {
            onRead: (line) => {
                view.activeErr += (view.activeErr.length > 0 ? "\n" : "") + line
            }
        }
        onExited: (exitCode) => {
            view.busy = false
            if (view.activeReply.length === 0) {
                if (view.activeErr.trim().length > 0)
                    view.appendRawHtml("<span style=\"color:#f38ba8\">" + view.escHtml(view.activeErr.trim()).replace(/\n/g, "<br>") + "</span><br>")
                else if (exitCode !== 0)
                    view.appendRawHtml("<span style=\"color:" + view.colMuted + "\">[exited " + exitCode + "]</span><br>")
            }
            view.refreshChats()
        }
    }

    Row {
        id: mainRow
        anchors.fill: parent
        anchors.margins: 12
        spacing: view.sidebarOpen ? 12 : 0

        // Compact ongoing/recent chats sidebar
        Item {
            id: sidebar
            visible: width > 0
            width: view.sidebarOpen ? 230 : 0
            height: parent.height
            clip: true
            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Column {
                width: 230
                height: parent.height
                spacing: 6

                Item {
                    width: parent.width
                    height: 22

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "chats"
                        font.family: "Comic Mono"
                        font.weight: Font.Bold
                        font.pixelSize: 14
                        color: Colors.primary
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: 22
                            width: newLbl.implicitWidth + 12
                            radius: 7
                            color: newHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18) : "transparent"
                            HoverHandler { id: newHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.newChat()
                            }
                            Text {
                                id: newLbl
                                anchors.centerIn: parent
                                text: "+ new"
                                font.family: "Comic Mono"
                                font.pixelSize: 12
                                color: newHover.hovered ? Colors.primary : Colors.textMuted
                            }
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24
                            radius: 7
                            color: hideHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18) : "transparent"
                            HoverHandler { id: hideHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    view.sidebarOpen = false
                                    cmdInput.forceActiveFocus()
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\uf717"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 18
                                color: hideHover.hovered ? Colors.primary : Colors.textMuted
                            }
                        }
                    }
                }

                ListView {
                    id: chatList
                    width: parent.width
                    height: parent.height - 28
                    clip: true
                    spacing: 4
                    model: view.chats

                    delegate: Rectangle {
                        id: chatItem
                        required property var modelData
                        readonly property bool sel: modelData.id === view.selectedId
                        readonly property bool isActive: modelData.status === "active"
                        width: chatList.width
                        height: 44
                        radius: 9
                        color: sel
                            ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                            : (ciHover.hovered ? Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55) : "transparent")
                        border.width: sel ? 1 : 0
                        border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.45)

                        HoverHandler { id: ciHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.selectChat(chatItem.modelData.id)
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            spacing: 2

                            Row {
                                width: parent.width
                                spacing: 5

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: chatItem.isActive ? "#a6e3a1" : Colors.textMuted
                                    opacity: chatItem.isActive ? 1.0 : 0.45
                                }

                                Text {
                                    width: parent.width - 12
                                    elide: Text.ElideRight
                                    text: chatItem.modelData.title
                                    font.family: "Comic Mono"
                                    font.weight: chatItem.sel ? Font.Bold : Font.Normal
                                    font.pixelSize: 13
                                    color: chatItem.sel ? Colors.text : Colors.textMuted
                                }
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: chatItem.modelData.status + " · " + chatItem.modelData.modified.slice(11) + " · " + chatItem.modelData.size
                                font.family: "Comic Mono"
                                font.pixelSize: 11
                                color: Colors.textMuted
                                opacity: 0.65
                            }
                        }
                    }
                }
            }
        }

        // Subtle divider
        Rectangle {
            visible: view.sidebarOpen
            width: 1
            height: parent.height
            color: Colors.border
            opacity: 0.4
        }

        // TUI transcript & prompt pane
        Item {
            width: mainRow.width - (sidebar.width > 0 ? (sidebar.width + mainRow.spacing * 2 + 1) : 0)
            height: parent.height

            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: cmdInput.forceActiveFocus()
            }

            Flickable {
                id: outFlick
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: inputRow.top
                anchors.bottomMargin: 4
                contentWidth: width
                contentHeight: Math.max(height, outTxt.implicitHeight)
                clip: true

                TextEdit {
                    id: outTxt
                    width: outFlick.width
                    textFormat: TextEdit.RichText
                    text: view.outputHtml
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    font.family: "Comic Mono"
                    font.pixelSize: 14
                    color: view.termFg
                    selectionColor: view.termSelBg
                    selectedTextColor: view.termSelFg
                    Keys.onEscapePressed: view.requestClose()
                }
            }

            Item {
                id: inputRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 28

                Rectangle {
                    id: showChatsBtn
                    visible: !view.sidebarOpen
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: 7
                    color: showHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18) : "transparent"
                    HoverHandler { id: showHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.sidebarOpen = true
                            cmdInput.forceActiveFocus()
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\uf716"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 18
                        color: showHover.hovered ? Colors.primary : Colors.textMuted
                    }
                }

                Text {
                    id: promptGlyph
                    anchors.left: showChatsBtn.visible ? showChatsBtn.right : parent.left
                    anchors.leftMargin: showChatsBtn.visible ? 8 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: (view.busy || view.selectedIsActive) ? "⋯" : "❯"
                    font.family: "Comic Mono"
                    font.weight: Font.Bold
                    font.pixelSize: 15
                    color: view.termCursor
                }

                Item {
                    id: inputWrap
                    anchors.left: promptGlyph.right
                    anchors.right: agyClock.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    clip: true

                    TextInput {
                        id: cmdInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: "Comic Mono"
                        font.pixelSize: 15
                        color: view.termFg
                        selectionColor: view.termSelBg
                        selectedTextColor: view.termSelFg
                        cursorVisible: true

                        cursorDelegate: Rectangle {
                            width: 8
                            color: view.termCursor
                            opacity: cmdInput.activeFocus ? 1.0 : 0.35
                        }

                        Keys.onReturnPressed: view.runPrompt()
                        Keys.onEnterPressed: view.runPrompt()
                        Keys.onEscapePressed: view.requestClose()
                        Keys.onUpPressed: {
                            if (view.history.length > 0 && view.historyIdx < view.history.length - 1) {
                                view.historyIdx++
                                text = view.history[view.historyIdx]
                            }
                        }
                        Keys.onDownPressed: {
                            if (view.historyIdx > 0) {
                                view.historyIdx--
                                text = view.history[view.historyIdx]
                            } else if (view.historyIdx === 0) {
                                view.historyIdx = -1
                                text = ""
                            }
                        }
                        Keys.onPressed: (event) => {
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C) {
                                if (selectedText.length === 0) {
                                    view.stopRun()
                                    event.accepted = true
                                }
                            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_L) {
                                view.outputText = ""
                                view.outputHtml = ""
                                event.accepted = true
                            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_R) {
                                view.refreshChats()
                                view.loadTranscript(view.selectedId)
                                event.accepted = true
                            }
                        }
                    }
                }

                Clock {
                    id: agyClock
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    fontSize: 15
                    color: Colors.secondary
                    opacity: view.active ? 1.0 : 0.0
                    scale: view.active ? 1.0 : 0.86
                    transform: Translate {
                        x: view.active ? 0 : -(inputRow.width / 2 - agyClock.width / 2)
                        y: view.active ? 0 : -(view.cardH - 48)
                        Behavior on x { NumberAnimation { duration: view.active ? 420 : 220; easing.type: view.active ? Easing.OutQuint : Easing.InCubic } }
                        Behavior on y { NumberAnimation { duration: view.active ? 420 : 220; easing.type: view.active ? Easing.OutQuint : Easing.InCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: view.active ? 280 : 140; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: view.active ? 420 : 220; easing.type: Easing.OutQuint } }
                }
            }
        }
    }
}
