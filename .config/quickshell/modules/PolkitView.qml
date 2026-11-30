pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import ".."

Item {
    id: view

    property bool active: false
    property AuthFlow flow: null
    property bool askpassMode: false
    property string askpassFifo: ""
    property string askpassPromptText: ""
    property bool wifiMode: false
    property var wifiNetwork: null
    property bool submitting: false
    property bool authError: false
    property bool showVisibleText: (view.askpassMode || view.wifiMode) ? false : (view.flow?.responseVisible ?? false)

    signal requestClose()

    Keys.onEscapePressed: view.cancel()

    readonly property bool hasText: passInput.text.length > 0
    readonly property int dotStep: 11
    readonly property int promptWidth: view.showVisibleText
        ? Math.min(Math.max(140, passInput.text.length * 9 + 44), 380)
        : Math.min(Math.max(90, passInput.text.length * view.dotStep + 32), 380)

    function reset(): void {
        view.askpassMode = false
        view.askpassFifo = ""
        view.askpassPromptText = ""
        view.wifiMode = false
        view.wifiNetwork = null
        view.submitting = false
        view.authError = false
        closeDelayTimer.stop()
        wifiTimeoutTimer.stop()
        passInput.text = ""
        dotsRow.sync()
    }

    function cancelWifi(): void {
        view.wifiMode = false
        view.wifiNetwork = null
        view.submitting = false
        wifiTimeoutTimer.stop()
    }

    function startWifi(net): void {
        cancelAskpass()
        cancelWifi()
        closeDelayTimer.stop()
        view.wifiMode = true
        view.wifiNetwork = net
        view.submitting = false
        view.authError = false
        passInput.text = ""
        dotsRow.sync()
    }

    function cancelAskpass(): void {
        const fifo = view.askpassFifo
        view.askpassFifo = ""
        view.askpassMode = false
        if (fifo !== "") {
            Quickshell.execDetached([
                "/bin/sh", "-c",
                "printf 'CANCEL\\n' > \"$1\" 2>/dev/null || true",
                "qs-askpass-cancel", fifo
            ])
        }
    }

    function startAskpass(promptText: string, fifoPath: string, isRetry: bool): void {
        cancelAskpass()
        closeDelayTimer.stop()
        view.askpassMode = true
        view.askpassFifo = fifoPath
        view.askpassPromptText = promptText
        view.submitting = false
        view.authError = isRetry
        passInput.text = ""
        dotsRow.sync()
        if (isRetry)
            Qt.callLater(() => shakeAnim.restart())
    }

    function focusInput(): void {
        passInput.forceActiveFocus()
    }

    function handleRetryError(): void {
        view.submitting = false
        view.authError = true
        passInput.text = ""
        dotsRow.sync()
        shakeAnim.restart()
        Qt.callLater(() => passInput.forceActiveFocus())
    }

    function handleFlowFailed(): void {
        view.submitting = false
        view.authError = true
        passInput.text = ""
        dotsRow.sync()
        shakeAnim.restart()
        closeDelayTimer.restart()
    }

    function submit(): void {
        if (!view.active || view.submitting)
            return
        if (passInput.text.length === 0)
            return
        if (view.wifiMode) {
            if (!view.wifiNetwork)
                return
            view.authError = false
            view.submitting = true
            view.wifiNetwork.connectWithPsk(passInput.text)
            passInput.text = ""
            dotsRow.sync()
            wifiTimeoutTimer.restart()
            return
        }
        if (view.askpassMode) {
            const fifo = view.askpassFifo
            const pw = passInput.text
            view.askpassFifo = ""
            view.askpassMode = false
            view.authError = false
            passInput.text = ""
            dotsRow.sync()
            if (fifo !== "") {
                Quickshell.execDetached([
                    "/bin/sh", "-c",
                    "printf 'OK:%s\\n' \"$1\" > \"$2\" 2>/dev/null || true",
                    "qs-askpass-reply", pw, fifo
                ])
            }
            view.requestClose()
            return
        }
        if (!view.flow)
            return
        view.authError = false
        view.submitting = true
        view.flow.submit(passInput.text)
        passInput.text = ""
        dotsRow.sync()
    }

    function cancel(): void {
        closeDelayTimer.stop()
        if (view.wifiMode) {
            cancelWifi()
            passInput.text = ""
            dotsRow.sync()
            view.requestClose()
            return
        }
        if (view.askpassMode) {
            cancelAskpass()
            passInput.text = ""
            dotsRow.sync()
            view.requestClose()
            return
        }
        if (view.flow && !view.flow.isCompleted)
            view.flow.cancelAuthenticationRequest()
        view.requestClose()
    }

    Timer {
        id: wifiTimeoutTimer
        interval: 12000
        repeat: false
        onTriggered: {
            if (view.wifiMode && view.submitting) {
                view.submitting = false
                view.cancelWifi()
                view.requestClose()
            }
        }
    }

    Connections {
        target: view.wifiNetwork
        function onConnectedChanged(): void {
            if (view.wifiMode && view.submitting && view.wifiNetwork?.connected) {
                wifiTimeoutTimer.stop()
                view.submitting = false
                view.cancelWifi()
                view.requestClose()
            }
        }
        function onConnectionFailed(reason): void {
            if (view.wifiMode && view.submitting) {
                wifiTimeoutTimer.stop()
                view.handleRetryError()
            }
        }
    }

    Timer {
        id: closeDelayTimer
        interval: 340
        repeat: false
        onTriggered: view.requestClose()
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: promptShake; property: "x"; to: -8; duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: promptShake; property: "x"; to: 8;  duration: 60; easing.type: Easing.InOutCubic }
        NumberAnimation { target: promptShake; property: "x"; to: -5; duration: 50; easing.type: Easing.InOutCubic }
        NumberAnimation { target: promptShake; property: "x"; to: 3;  duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: promptShake; property: "x"; to: 0;  duration: 45; easing.type: Easing.OutCubic }
    }

    // Compact pill password prompt
    Rectangle {
        id: promptPill
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        clip: true
        transform: Translate { id: promptShake; x: 0 }

        // Lock / Wi-Fi icon inside the compact pill when empty
        Text {
            id: lockIcon
            anchors.centerIn: parent
            text: view.wifiMode ? "\ue63e" : "\ue897"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 19
            font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 700 })
            color: view.authError ? "#f38ba8" : Colors.secondary
            opacity: (!view.hasText && !view.submitting) ? 1 : 0
            scale: (!view.hasText && !view.submitting) ? 1.0 : 0.7
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuint } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuint } }
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }

        // Centered animated password dots (matches LockScreen.qml)
        Item {
            id: dotsRow
            anchors.centerIn: parent
            width: 0
            height: promptPill.height
            visible: !view.showVisibleText && !view.submitting

            function sync(): void {
                const n = passInput.text.length
                while (dotModel.count > n) dotModel.remove(dotModel.count - 1)
                while (dotModel.count < n) dotModel.append({})
            }

            ListModel { id: dotModel }

            Repeater {
                model: dotModel
                delegate: Item {
                    id: dotSlot
                    required property int index
                    readonly property int total: dotModel.count
                    x: (index - (total - 1) / 2) * view.dotStep - width / 2
                    width: view.dotStep
                    height: promptPill.height
                    Behavior on x { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                    Text {
                        id: dot
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: (parent.height - height) / 2
                        text: "•"
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 26
                        color: Colors.secondary
                        transformOrigin: Item.Center
                        opacity: 0
                        scale: 0.2
                        transform: Translate { id: dotJump; x: 10; y: 12 }

                        Component.onCompleted: dotIn.start()

                        ParallelAnimation {
                            id: dotIn
                            NumberAnimation { target: dot; property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
                            NumberAnimation { target: dot; property: "scale"; from: 0.2; to: 1.0; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.35 }
                            NumberAnimation { target: dotJump; property: "y"; from: 12; to: 0; duration: 280; easing.type: Easing.OutQuint }
                            NumberAnimation { target: dotJump; property: "x"; from: 10; to: 0; duration: 280; easing.type: Easing.OutQuint }
                        }
                    }
                }
            }
        }

        TextInput {
            id: passInput
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            horizontalAlignment: view.showVisibleText ? TextInput.AlignHCenter : TextInput.AlignLeft
            verticalAlignment: TextInput.AlignVCenter
            focus: view.active
            enabled: view.active && !view.submitting
            echoMode: view.showVisibleText ? TextInput.Normal : TextInput.Password
            passwordCharacter: "•"
            font.family: "Rubik"
            font.weight: Font.Medium
            font.pixelSize: view.showVisibleText ? 14 : 26
            color: view.showVisibleText ? Colors.text : "transparent"
            cursorVisible: false
            cursorDelegate: emptyCursor
            selectionColor: view.showVisibleText ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.3) : "transparent"
            selectedTextColor: view.showVisibleText ? Colors.text : "transparent"

            HoverHandler {
                cursorShape: Qt.BlankCursor
            }

            Component {
                id: emptyCursor
                Item {}
            }

            onTextChanged: {
                dotsRow.sync()
                if (view.authError && text.length > 0)
                    view.authError = false
            }

            Keys.onReturnPressed: view.submit()
            Keys.onEnterPressed: view.submit()
            Keys.onEscapePressed: view.cancel()
        }
    }
}
