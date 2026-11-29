pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Greetd
import Quickshell.Services.UPower
import Quickshell.Wayland
import "."

PanelWindow {
    id: greeterPanel

    property bool entered: false
    property bool authenticating: false
    property bool authError: false
    property bool launching: false
    property string submittedPassword: ""
    readonly property bool hasWallpaper: wallpaperImg.status === Image.Ready
    readonly property bool onBattery: UPower.onBattery

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-greeter"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    visible: true
    color: Colors.background

    ShortcutInhibitor {
        window: greeterPanel
        enabled: true
    }

    HyprlandFocusGrab {
        active: !greeterPanel.launching
        windows: [ greeterPanel ]
        onCleared: {
            if (!greeterPanel.launching)
                Qt.callLater(() => passwordInput.forceActiveFocus())
        }
    }

    onOnBatteryChanged: {
        if (greeterPanel.launching)
            return
        if (onBattery) {
            batteryOutAnim.stop()
            batteryWrap.leftFrac = 0.0
            batteryWrap.rightFrac = 0.0
            batteryWrap.opacity = 0.0
            batteryWrap.scale = 0.94
            batteryInAnim.restart()
        } else {
            batteryInAnim.stop()
            batteryWrap.leftFrac = 0.0
            batteryWrap.rightFrac = 1.0
            batteryOutAnim.restart()
        }
    }

    Component.onCompleted: {
        enterAnim.restart()
        Qt.callLater(() => passwordInput.forceActiveFocus())
    }

    function refreshGlassTextures(): void {
        if (!greeterPanel.hasWallpaper)
            return
        wallHiddenTex.scheduleUpdate()
        Qt.callLater(() => {
            bgBlurDisplay.scheduleUpdate()
            glassBlurTex.scheduleUpdate()
            Qt.callLater(() => glassBgCrop.scheduleUpdate())
        })
    }

    function submitPassword(): void {
        if (greeterPanel.authenticating || greeterPanel.launching)
            return
        if (passwordInput.text.length === 0)
            return
        greeterPanel.authError = false
        greeterPanel.submittedPassword = passwordInput.text
        greeterPanel.authenticating = true

        if (!Greetd.available) {
            failAuth()
            return
        }
        if (Greetd.state === GreetdState.ReadyToLaunch) {
            greeterPanel.authenticating = false
            greeterPanel.submittedPassword = ""
            startLaunch()
            return
        }
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession()
        Greetd.createSession(GreeterConfig.user)
    }

    function failAuth(): void {
        if (Greetd.available && Greetd.state !== GreetdState.Inactive && Greetd.state !== GreetdState.Launched)
            Greetd.cancelSession()
        greeterPanel.authenticating = false
        greeterPanel.submittedPassword = ""
        passwordInput.text = ""
        dotsRow.sync()
        greeterPanel.authError = true
        shakeAnim.start()
        Qt.callLater(() => passwordInput.forceActiveFocus())
    }

    function startLaunch(): void {
        if (greeterPanel.launching)
            return
        greeterPanel.launching = true
        enterAnim.stop()
        batteryInAnim.stop()
        batteryOutAnim.stop()
        launchAnim.restart()
    }

    function finishLaunch(): void {
        if (Greetd.available && Greetd.state === GreetdState.ReadyToLaunch) {
            Greetd.launch(
                [GreeterConfig.sessionCommand],
                [
                    "XDG_SESSION_TYPE=wayland",
                    "XDG_CURRENT_DESKTOP=Hyprland",
                    "XDG_SESSION_DESKTOP=Hyprland"
                ],
                true
            )
        }
    }

    Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool): void {
            if (responseRequired) {
                const pw = greeterPanel.submittedPassword
                greeterPanel.submittedPassword = ""
                Greetd.respond(pw)
            } else if (error) {
                greeterPanel.failAuth()
            }
        }

        function onReadyToLaunch(): void {
            greeterPanel.authenticating = false
            greeterPanel.submittedPassword = ""
            greeterPanel.startLaunch()
        }

        function onAuthFailure(message: string): void {
            greeterPanel.failAuth()
        }

        function onError(error: string): void {
            greeterPanel.failAuth()
        }

        function onLaunched(): void {
            Qt.quit()
        }
    }

    // Active wallpaper source (falls back cleanly to Colors.background if missing)
    Image {
        id: wallpaperImg
        anchors.fill: parent
        source: "file://" + GreeterConfig.wallpaperPath
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        smooth: true
        onStatusChanged: {
            if (status === Image.Ready)
                greeterPanel.refreshGlassTextures()
        }
    }

    ShaderEffectSource {
        id: wallHiddenTex
        anchors.fill: parent
        sourceItem: wallpaperImg
        hideSource: true
        live: false
        visible: false
    }

    Item {
        id: rawBgBlur
        anchors.fill: parent
        MultiEffect {
            anchors.fill: parent
            source: wallHiddenTex
            visible: greeterPanel.hasWallpaper
            blurEnabled: true
            blur: 0.72
            blurMax: 48
            autoPaddingEnabled: false
        }
    }

    ShaderEffectSource {
        id: bgBlurDisplay
        anchors.fill: parent
        sourceItem: rawBgBlur
        hideSource: true
        live: false
        visible: greeterPanel.hasWallpaper
    }

    Item {
        id: rawGlassBlur
        anchors.fill: parent
        MultiEffect {
            anchors.fill: parent
            source: wallHiddenTex
            visible: greeterPanel.hasWallpaper
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            autoPaddingEnabled: false
        }
    }

    ShaderEffectSource {
        id: glassBlurTex
        anchors.fill: parent
        sourceItem: rawGlassBlur
        hideSource: true
        live: false
        visible: false
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: clockMover; property: "y"; from: clockMover.restY + 18; to: clockMover.restY; duration: 380; easing.type: Easing.OutCubic }
        NumberAnimation { target: bigClock; property: "scale"; from: 0.92; to: 1.0; duration: 380; easing.type: Easing.InOutBack; easing.overshoot: 1.05 }
        NumberAnimation { target: bigClock; property: "opacity"; from: 0.0; to: greeterPanel.hasWallpaper ? 0.28 : 0.48; duration: 340; easing.type: Easing.InOutCubic }
        SequentialAnimation {
            PauseAnimation { duration: 100 }
            ScriptAction { script: if (greeterPanel.hasWallpaper) glassBgCrop.scheduleUpdate() }
            NumberAnimation { target: glassClockLayer; property: "opacity"; from: 0.0; to: 1.0; duration: 240; easing.type: Easing.InOutCubic }
        }
        SequentialAnimation {
            PauseAnimation { duration: 220 }
            ScriptAction {
                script: {
                    if (greeterPanel.onBattery && !greeterPanel.launching)
                        batteryInAnim.restart()
                }
            }
        }
        SequentialAnimation {
            PauseAnimation { duration: 80 }
            ParallelAnimation {
                NumberAnimation { target: lockIcon; property: "opacity"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { target: lockIcon; property: "scale"; from: 0.75; to: 1.0; duration: 220; easing.type: Easing.InOutCubic }
            }
            ScriptAction { script: greeterPanel.entered = true }
        }
    }

    ParallelAnimation {
        id: batteryInAnim
        NumberAnimation { target: batteryWrap; property: "opacity"; from: 0.0; to: 1.0; duration: 320; easing.type: Easing.InOutCubic }
        NumberAnimation { target: batteryWrap; property: "scale"; from: 0.94; to: 1.0; duration: 360; easing.type: Easing.InOutCubic }
        NumberAnimation { target: batteryWrap; property: "rightFrac"; from: 0.0; to: 1.0; duration: 680; easing.type: Easing.InOutCubic }
    }

    ParallelAnimation {
        id: batteryOutAnim
        NumberAnimation { target: batteryWrap; property: "leftFrac"; from: 0.0; to: 1.0; duration: 580; easing.type: Easing.InOutCubic }
        SequentialAnimation {
            PauseAnimation { duration: 280 }
            ParallelAnimation {
                NumberAnimation { target: batteryWrap; property: "opacity"; to: 0.0; duration: 300; easing.type: Easing.InOutCubic }
                NumberAnimation { target: batteryWrap; property: "scale"; to: 0.94; duration: 300; easing.type: Easing.InOutCubic }
            }
        }
    }

    SequentialAnimation {
        id: launchAnim
        PauseAnimation { duration: 20 }
        ParallelAnimation {
            NumberAnimation { target: launchCover; property: "opacity"; to: 1.0; duration: 260; easing.type: Easing.InOutCubic }
            NumberAnimation { target: glassClockLayer; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: batteryWrap; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: pill; property: "opacity"; to: 0.0; duration: 220; easing.type: Easing.InOutCubic }
        }
        ScriptAction { script: greeterPanel.finishLaunch() }
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: islandShake; property: "x"; to: -10; duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: 10; duration: 60; easing.type: Easing.InOutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: -6; duration: 50; easing.type: Easing.InOutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: 4; duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: 0; duration: 45; easing.type: Easing.OutCubic }
    }

    // Dim backdrop over blurred wallpaper (solid Colors.background if no wallpaper)
    Rectangle {
        id: dimBackdrop
        anchors.fill: parent
        color: Colors.background
        opacity: greeterPanel.hasWallpaper ? 0.36 : 1.0

        Behavior on opacity {
            NumberAnimation { duration: 280; easing.type: Easing.InOutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: passwordInput.forceActiveFocus()
        }
    }

    // Giant frosted glass clock matching LockScreen.qml
    Item {
        id: clockMover
        z: 2
        width: bigClock.width
        height: bigClock.height
        x: (greeterPanel.width - width) / 2
        y: restY

        readonly property real restY: (greeterPanel.height - height) / 2

        onXChanged: if (greeterPanel.hasWallpaper) Qt.callLater(() => glassBgCrop.scheduleUpdate())
        onYChanged: if (greeterPanel.hasWallpaper && !enterAnim.running && !launchAnim.running) Qt.callLater(() => glassBgCrop.scheduleUpdate())
        onWidthChanged: if (greeterPanel.hasWallpaper) Qt.callLater(() => glassBgCrop.scheduleUpdate())
        onHeightChanged: if (greeterPanel.hasWallpaper) Qt.callLater(() => glassBgCrop.scheduleUpdate())

        Clock {
            id: maskClock
            anchors.centerIn: parent
            fontFamily: "Gabarito"
            fontWeight: Font.ExtraBold
            fontSize: bigClock.fontSize
            color: "#ffffff"
            onTimeStrChanged: greeterPanel.refreshGlassTextures()
        }

        ShaderEffectSource {
            id: clockMaskTex
            anchors.fill: maskClock
            sourceItem: maskClock
            hideSource: true
            live: true
            visible: false
        }

        ShaderEffectSource {
            id: glassBgCrop
            anchors.fill: parent
            sourceItem: glassBlurTex
            sourceRect: Qt.rect(clockMover.x, clockMover.restY, clockMover.width, clockMover.height)
            live: false
            visible: false
        }

        Item {
            id: glassClockLayer
            anchors.fill: parent
            visible: greeterPanel.hasWallpaper
            opacity: 0
            scale: bigClock.scale
            transformOrigin: Item.Center

            MultiEffect {
                anchors.fill: parent
                source: glassBgCrop
                maskEnabled: true
                maskSource: clockMaskTex
                brightness: 0.16
                contrast: 0.08
                saturation: 0.25
                colorization: 0.45
                colorizationColor: Colors.primary
            }
        }

        Clock {
            id: bigClock
            anchors.centerIn: parent
            fontFamily: "Gabarito"
            fontWeight: Font.ExtraBold
            fontSize: Math.round(greeterPanel.width * 0.20)
            color: Colors.primary
            opacity: greeterPanel.hasWallpaper ? 0.28 : 0.48
            scale: 1.0
            transformOrigin: Item.Center
        }
    }

    // Battery bar under the clock when on battery
    Item {
        id: batteryWrap
        z: 2
        visible: opacity > 0
        property real leftFrac: 0.0
        property real rightFrac: 0.0
        width: Math.round(greeterPanel.width * 0.16)
        height: 10
        x: (greeterPanel.width - width) / 2
        y: clockMover.restY + clockMover.height - 26
        opacity: 0
        scale: 0.94
        transformOrigin: Item.Center

        Rectangle {
            id: batteryTrack
            anchors.fill: parent
            radius: height / 2
            clip: true
            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)

            Rectangle {
                readonly property real targetWidth: batteryTrack.width * (UPower.displayDevice?.percentage ?? 0)
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                x: targetWidth * batteryWrap.leftFrac
                width: Math.max(0, targetWidth * (batteryWrap.rightFrac - batteryWrap.leftFrac))
                radius: parent.radius
                color: (UPower.displayDevice?.percentage ?? 0) <= 0.2
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.78)
                       : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.65)
            }
        }
    }

    // Top Dynamic Island pill password prompt matching Pill.qml + LockScreen.qml
    Item {
        id: island
        z: 3
        anchors.fill: parent

        readonly property bool hasText: passwordInput.text.length > 0
        readonly property int dotStep: 11
        readonly property int promptWidth: Math.min(Math.max(90, passwordInput.text.length * dotStep + 28), parent.width - 32)

        CardShadow {
            target: pill
        }

        Rectangle {
            id: pill
            anchors.top: parent.top
            anchors.topMargin: 12
            anchors.horizontalCenter: parent.horizontalCenter
            width: greeterPanel.launching ? 90 : island.promptWidth
            height: 40
            radius: height / 2
            color: "#1e2019"
            clip: true
            border.width: 1
            border.color: greeterPanel.authError ? "#f38ba8" : "transparent"
            transform: Translate { id: islandShake; x: 0 }

            Behavior on width {
                NumberAnimation {
                    duration: greeterPanel.launching ? 240 : 150
                    easing.type: greeterPanel.launching ? Easing.InOutCubic : Easing.OutQuint
                }
            }
            Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Text {
                id: lockIcon
                anchors.centerIn: parent
                text: "\ue897"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 19
                font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 700 })
                color: Colors.secondary
                opacity: greeterPanel.launching ? 0 : (greeterPanel.entered ? (island.hasText ? 0 : 1) : 0)
                scale: greeterPanel.entered ? (island.hasText ? 0.7 : 1) : 0.75

                Behavior on opacity { enabled: greeterPanel.entered; NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                Behavior on scale { enabled: greeterPanel.entered; NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
            }

            Item {
                id: dotsRow
                anchors.centerIn: parent
                width: 0
                height: pill.height
                opacity: greeterPanel.launching ? 0 : 1
                scale: greeterPanel.launching ? 0.75 : 1

                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.InOutCubic } }

                function sync(): void {
                    const n = passwordInput.text.length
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
                        x: (index - (total - 1) / 2) * island.dotStep - width / 2
                        width: island.dotStep
                        height: pill.height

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
                            transform: Translate { id: dotJump; x: 12; y: 14 }

                            Component.onCompleted: dotIn.start()

                            ParallelAnimation {
                                id: dotIn
                                NumberAnimation { target: dot; property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
                                NumberAnimation { target: dot; property: "scale"; from: 0.2; to: 1.0; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
                                NumberAnimation { target: dotJump; property: "y"; from: 14; to: 0; duration: 300; easing.type: Easing.OutQuint }
                                NumberAnimation { target: dotJump; property: "x"; from: 12; to: 0; duration: 300; easing.type: Easing.OutQuint }
                            }
                        }
                    }
                }
            }

            TextInput {
                id: passwordInput
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                verticalAlignment: TextInput.AlignVCenter
                focus: !greeterPanel.launching
                enabled: !greeterPanel.authenticating && !greeterPanel.launching
                echoMode: TextInput.Password
                passwordCharacter: "•"
                font.family: "Gabarito"
                font.weight: Font.Bold
                font.pixelSize: 26
                color: "transparent"
                cursorVisible: false
                cursorDelegate: Item {}
                selectionColor: "transparent"
                selectedTextColor: "transparent"

                HoverHandler {
                    cursorShape: Qt.BlankCursor
                }

                onTextChanged: {
                    dotsRow.sync()
                    if (greeterPanel.authError && text.length > 0)
                        greeterPanel.authError = false
                }

                Keys.onEscapePressed: {
                    text = ""
                    greeterPanel.authError = false
                }
                Keys.onReturnPressed: greeterPanel.submitPassword()
                Keys.onEnterPressed: greeterPanel.submitPassword()
            }
        }
    }

    // Smooth dark fade to compositor transition
    Rectangle {
        id: launchCover
        z: 10
        anchors.fill: parent
        color: Colors.background
        opacity: 0
        visible: opacity > 0
    }
}
