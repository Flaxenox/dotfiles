pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    property string outputHtml: ""
    property var history: []
    property int historyIdx: -1
    property bool stateLoaded: false
    property bool autoRanFetch: false
    property bool procReady: false
    property bool pendingFetch: false
    readonly property int maxChars: 160000
    readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-term-state.json"

    // Matched to ~/.config/kitty/kitty.conf + current-theme.conf
    property color termFg: Colors.text
    property color termCursor: Colors.primary
    property color termSelBg: "#733334"
    property color termSelFg: "#ffdad9"

    readonly property real cardW: 1020
    readonly property real cardH: 540

    Keys.onEscapePressed: view.requestClose()

    FileView {
        id: stateFile
        path: view.statePath
        blockLoading: true
        printErrors: false
    }

    Timer {
        id: saveTimer
        interval: 250
        repeat: false
        onTriggered: view.saveState()
    }

    function hasVisibleOutput(raw: string): bool {
        if (!raw)
            return false
        return raw.replace(/<[^>]*>/g, "").replace(/&nbsp;/g, "").trim().length > 0
    }

    Timer {
        id: fetchDelayTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (!view.pendingFetch)
                return
            if (!termProc.running) {
                termProc.running = true
                fetchDelayTimer.restart()
                return
            }
            if (!view.procReady) {
                fetchDelayTimer.restart()
                return
            }
            view.pendingFetch = false
            view.autoRanFetch = true
            view.sendOp({ op: "write", data: "fastfetch\n" })
        }
    }

    function loadStateOnce(): void {
        if (view.stateLoaded)
            return
        view.stateLoaded = true
        const raw = (stateFile.text() ?? "").trim()
        if (raw.length > 0) {
            try {
                const parsed = JSON.parse(raw)
                if (parsed && typeof parsed === "object") {
                    if (typeof parsed.outputHtml === "string")
                        view.outputHtml = parsed.outputHtml
                    if (Array.isArray(parsed.history))
                        view.history = parsed.history
                    if (parsed.ranFetch === true || (typeof parsed.outputHtml === "string" && parsed.outputHtml.length > 0))
                        view.autoRanFetch = true
                }
            } catch (e) {}
        }
    }

    function saveState(): void {
        stateFile.setText(JSON.stringify({
            outputHtml: view.outputHtml,
            history: view.history,
            ranFetch: view.autoRanFetch
        }))
    }

    onActiveChanged: {
        if (active) {
            view.loadStateOnce()
            if (!termProc.running)
                termProc.running = true
            if (!view.hasVisibleOutput(view.outputHtml)) {
                view.pendingFetch = true
                fetchDelayTimer.restart()
            }
        }
    }

    function focusDefault(): void {
        view.loadStateOnce()
        if (!termProc.running)
            termProc.running = true
        cmdInput.forceActiveFocus()
    }

    function sendOp(obj): void {
        if (!termProc.running)
            termProc.running = true
        termProc.write(JSON.stringify(obj) + "\n")
    }

    function escapeHtml(s: string): string {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/ /g, "&nbsp;")
    }

    function runCommand(): void {
        const cmd = cmdInput.text
        cmdInput.text = ""
        view.historyIdx = -1
        const trimmed = cmd.trim()
        if (trimmed.length > 0) {
            if (view.history.length === 0 || view.history[0] !== cmd) {
                const h = [cmd].concat(view.history)
                if (h.length > 200) h.length = 200
                view.history = h
            }
        }
        if (trimmed === "clear") {
            view.clearOutput()
            return
        }
        view.appendHtml("<span style=\"color:" + view.termCursor + ";font-weight:bold\">❯&nbsp;</span>" + view.escapeHtml(cmd) + "<br>", false)
        view.sendOp({ op: "write", data: cmd + "\n" })
    }

    function clearOutput(): void {
        view.outputHtml = ""
        saveTimer.stop()
        view.saveState()
    }

    function appendHtml(chunk: string, shouldClear: bool): void {
        if (shouldClear) {
            view.outputHtml = chunk
        } else {
            let next = view.outputHtml + chunk
            if (next.length > view.maxChars)
                next = next.slice(next.length - view.maxChars)
            view.outputHtml = next
        }
        saveTimer.restart()
        Qt.callLater(() => {
            if (outFlick.contentHeight > outFlick.height)
                outFlick.contentY = outFlick.contentHeight - outFlick.height
        })
    }

    Process {
        id: termProc
        stdinEnabled: true
        command: [
            "/bin/sh", "-c",
            "s=\"$HOME/.config/quickshell/scripts/qs-term.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/qs-term.py\"; exec python3 -u \"$s\""
        ]
        onExited: {
            view.procReady = false
        }
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const msg = JSON.parse(line)
                    if (!msg) return
                    if (msg.type === "theme" && msg.colors) {
                        view.procReady = true
                        if (msg.colors.foreground) view.termFg = msg.colors.foreground
                        if (msg.colors.cursor) view.termCursor = msg.colors.cursor
                        if (msg.colors.selection_background) view.termSelBg = msg.colors.selection_background
                        if (msg.colors.selection_foreground) view.termSelFg = msg.colors.selection_foreground
                        if (view.pendingFetch)
                            fetchDelayTimer.restart()
                    } else if (msg.type === "complete") {
                        if (typeof msg.line === "string") {
                            cmdInput.text = msg.line
                            cmdInput.cursorPosition = cmdInput.text.length
                        }
                        if (Array.isArray(msg.matches) && msg.matches.length > 1) {
                            const row = msg.matches.map(m => view.escapeHtml(String(m))).join("&nbsp;&nbsp;")
                            view.appendHtml("<span style=\"color:" + view.termCursor + "\">" + row + "</span><br>", false)
                        }
                    } else if (msg.type === "out") {
                        view.appendHtml(String(msg.html ?? ""), !!msg.clear)
                    }
                } catch (e) {}
            }
        }
    }

    Item {
        anchors.fill: parent
        anchors.margins: 12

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

            Text {
                id: promptGlyph
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "❯"
                font.family: "Comic Mono"
                font.weight: Font.Bold
                font.pixelSize: 15
                color: view.termCursor
            }

            Item {
                id: inputWrap
                anchors.left: parent.left
                anchors.right: termClock.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: promptGlyph.implicitWidth + 10
                anchors.rightMargin: 12
                clip: true

                TextInput {
                    id: cmdInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "Comic Mono"
                    font.pixelSize: 14
                    color: view.termFg
                    selectionColor: view.termSelBg
                    selectedTextColor: view.termSelFg
                    cursorVisible: true

                    cursorDelegate: Rectangle {
                        width: 8
                        color: view.termCursor
                        opacity: cmdInput.activeFocus ? 1.0 : 0.35
                    }

                    Keys.onReturnPressed: view.runCommand()
                    Keys.onEnterPressed: view.runCommand()
                    Keys.onTabPressed: (event) => {
                        view.sendOp({ op: "complete", line: cmdInput.text })
                        event.accepted = true
                    }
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
                                view.sendOp({ op: "interrupt" })
                                event.accepted = true
                            }
                        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_L) {
                            view.clearOutput()
                            event.accepted = true
                        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_R) {
                            view.clearOutput()
                            view.sendOp({ op: "reset" })
                            event.accepted = true
                        }
                    }
                }
            }

            Clock {
                id: termClock
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                fontSize: 15
                color: Colors.secondary
                opacity: view.active ? 1.0 : 0.0
                scale: view.active ? 1.0 : 0.86
                transform: Translate {
                    id: clockMove
                    x: view.active ? 0 : -(inputRow.width / 2 - termClock.width / 2)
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
