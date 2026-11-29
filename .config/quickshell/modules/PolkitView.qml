pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Polkit
import ".."

Item {
    id: view

    property bool active: false
    property bool hovered: false
    property AuthFlow flow: null
    property bool submitting: false
    property bool authError: false
    property bool showVisibleText: view.flow?.responseVisible ?? false

    signal requestClose()

    Keys.onEscapePressed: view.cancel()

    readonly property bool hasText: passInput.text.length > 0
    readonly property int dotStep: 11
    readonly property int promptWidth: view.showVisibleText
        ? Math.min(Math.max(140, passInput.text.length * 9 + 44), 380)
        : Math.min(Math.max(90, passInput.text.length * view.dotStep + 32), 380)
    readonly property string promptLabel: {
        const raw = String(view.flow?.inputPrompt ?? "")
        const cleaned = raw.replace(/:\s*$/, "").trim()
        return cleaned.length > 0 ? cleaned : "Password"
    }

    function reset(): void {
        view.submitting = false
        view.authError = false
        closeDelayTimer.stop()
        passInput.text = ""
        dotsRow.sync()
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
        if (!view.active || !view.flow || view.submitting)
            return
        if (passInput.text.length === 0)
            return
        view.authError = false
        view.submitting = true
        view.flow.submit(passInput.text)
        passInput.text = ""
        dotsRow.sync()
    }

    function cancel(): void {
        closeDelayTimer.stop()
        if (view.flow && !view.flow.isCompleted)
            view.flow.cancelAuthenticationRequest()
        view.requestClose()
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

    // Password prompt stays pinned at the top so typing never shifts when hovering
    Rectangle {
        id: promptPill
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: view.hovered ? 10 : 0
        anchors.leftMargin: view.hovered ? 12 : 0
        anchors.rightMargin: view.hovered ? 12 : 0
        height: view.hovered ? 38 : 40
        radius: height / 2
        color: view.hovered ? Colors.background : "transparent"
        clip: true
        border.width: view.hovered ? 1 : 0
        border.color: view.authError ? "#f38ba8" : (passInput.activeFocus ? Colors.primary : Colors.border)
        transform: Translate { id: promptShake; x: 0 }

        Behavior on anchors.topMargin { NumberAnimation { duration: 280; easing.type: Easing.InOutCubic } }
        Behavior on anchors.leftMargin { NumberAnimation { duration: 280; easing.type: Easing.InOutCubic } }
        Behavior on anchors.rightMargin { NumberAnimation { duration: 280; easing.type: Easing.InOutCubic } }
        Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.InOutCubic } }
        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Lock icon inside the compact unhovered pill (or hovered when empty)
        Text {
            id: lockIcon
            anchors.centerIn: parent
            text: "\ue897"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 19
            font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 700 })
            color: view.authError ? "#f38ba8" : Colors.secondary
            opacity: (!view.hasText && !view.hovered && !view.submitting) ? 1 : 0
            scale: (!view.hasText && !view.hovered && !view.submitting) ? 1.0 : 0.7
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuint } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuint } }
            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }

        // Hint shown inside prompt bar when hovered & empty
        Text {
            anchors.centerIn: parent
            text: view.authError ? "Wrong password" : (view.submitting ? "Authenticating..." : view.promptLabel)
            color: view.authError ? "#f38ba8" : Colors.textMuted
            font.family: "Rubik"
            font.weight: Font.Medium
            font.pixelSize: 14
            opacity: (view.hovered && (!view.hasText || view.submitting)) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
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

    // Hover details below the password prompt: Material icon + bold polkit message
    Item {
        id: infoWrap
        anchors.top: promptPill.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 8
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.bottomMargin: 12
        opacity: view.hovered ? 1 : 0
        visible: opacity > 0
        scale: view.hovered ? 1.0 : 0.94
        transformOrigin: Item.Top
        transform: Translate {
            y: view.hovered ? 0 : -10
            Behavior on y { NumberAnimation { duration: view.hovered ? 280 : 100; easing.type: Easing.OutCubic } }
        }

        Behavior on opacity {
            NumberAnimation { duration: view.hovered ? 220 : 80; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: view.hovered ? 280 : 100; easing.type: Easing.OutCubic }
        }

        Row {
            anchors.fill: parent
            spacing: 10

            Rectangle {
                width: 30
                height: 30
                radius: 15
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "\ue897"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 17
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 700 })
                    color: Colors.primary
                }
            }

            Text {
                width: parent.width - 42
                anchors.verticalCenter: parent.verticalCenter
                text: view.flow?.message ?? "Authentication required"
                color: Colors.text
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 15
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
    }
}
