pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Wayland
import ".."

Item {
    id: root

    readonly property alias active: sessionLock.locked
    property bool desktopReady: false
    property bool unlocking: false
    property string wallpaperPath: ""
    property string passwordText: ""
    property string submittedPassword: ""
    property bool authenticating: false
    property bool authError: false
    property int shakeTick: 0

    FileView {
        id: bootLockSentinel
        path: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/qs_boot_lock"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: bootWallFile
        path: (Quickshell.env("HOME") ?? "") + "/.cache/quickshell_wall"
        blockLoading: true
        printErrors: false
    }

    property bool fpActive: false
    property bool fpAborted: false
    property string fpErr: ""
    property double fpStartMs: 0
    property int fpFastFails: 0
    readonly property string userName: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""

    function handleFpLine(line: string): void {
        root.fpErr += line + "\n"
        if (line.includes("Fingerprint didn't match") && !root.fpAborted && sessionLock.locked && !root.authenticating && !root.unlocking) {
            root.authError = true
            root.shakeTick++
        }
    }

    function startFingerprint(): void {
        if (!sessionLock.locked || root.authenticating || root.unlocking || root.fpActive || root.userName.length === 0)
            return
        fpRetryTimer.stop()
        root.fpAborted = false
        root.fpErr = ""
        root.fpStartMs = Date.now()
        root.fpActive = true
        fpProc.running = false
        fpProc.running = true
    }

    function stopFingerprint(): void {
        fpRetryTimer.stop()
        root.fpAborted = true
        root.fpFastFails = 0
        if (root.fpActive || fpProc.running) {
            root.fpActive = false
            fpProc.running = false
        }
    }

    Timer {
        id: fpRetryTimer
        interval: 250
        repeat: false
        onTriggered: root.startFingerprint()
    }

    Component.onCompleted: {
        const bootFlag = (bootLockSentinel.text() ?? "").trim()
        if (bootFlag === "1" || Quickshell.env("QS_BOOT_LOCK") === "1") {
            if (bootFlag === "1")
                Quickshell.execDetached(["rm", "-f", bootLockSentinel.path])
            root.wallpaperPath = (bootWallFile.text() ?? "").trim()
            root.passwordText = ""
            root.submittedPassword = ""
            root.authenticating = false
            root.authError = false
            root.unlocking = false
            root.desktopReady = false
            sessionLock.locked = true
            Qt.callLater(() => root.startFingerprint())
        } else {
            root.desktopReady = true
        }
    }

    function finishBootUnlock(): void {
        root.stopFingerprint()
        root.passwordText = ""
        root.authError = false
        root.desktopReady = true
        sessionLock.locked = false
    }

    function submitPassword(): void {
        if (!sessionLock.locked || root.authenticating || root.unlocking)
            return
        if (root.passwordText.length === 0)
            return
        root.stopFingerprint()
        root.authError = false
        root.submittedPassword = root.passwordText
        root.authenticating = true
        if (!pam.start()) {
            root.authenticating = false
            root.submittedPassword = ""
            root.authError = true
            root.shakeTick++
        }
    }

    Process {
        id: fpProc
        command: [
            "sudo", "-n",
            "/usr/local/bin/elan7001-cli", "verify",
            "--user", root.userName,
            "--confirm-hardware-write"
        ]
        stdout: SplitParser {
            onRead: (line) => root.handleFpLine(line)
        }
        stderr: SplitParser {
            onRead: (line) => root.handleFpLine(line)
        }
        onExited: (exitCode) => {
            root.fpActive = false
            if (root.fpAborted || !sessionLock.locked || root.unlocking)
                return
            if (exitCode === 0) {
                root.fpFastFails = 0
                root.desktopReady = true
                root.unlocking = true
            } else {
                const err = (root.fpErr || "").toLowerCase()
                // Ignore cleanly only if sudoers rule / binary / template isn't set up on this host
                const isPermanent = err.includes("password is required")
                    || err.includes("no enrolled templates")
                    || err.includes("command not found")
                    || (err.includes("elan7001-cli") && (err.includes("not found") || err.includes("no such file")))
                if (isPermanent)
                    return
                const elapsed = Date.now() - root.fpStartMs
                const isMismatch = err.includes("fingerprint didn't match")
                const isTimeout = !isMismatch && (err.includes("timed out") || err.includes("timeout") || err.includes("no finger") || elapsed >= 12000)
                if (isTimeout) {
                    root.fpFastFails = 0
                    if (!root.authenticating) {
                        fpRetryTimer.interval = 250
                        fpRetryTimer.restart()
                    }
                    return
                }
                if (elapsed < 1000)
                    root.fpFastFails++
                else
                    root.fpFastFails = 0
                if (!root.authenticating) {
                    if (!isMismatch && root.fpFastFails === 0) {
                        root.authError = true
                        root.shakeTick++
                    }
                    const backoffs = [600, 1200, 2000, 3000, 5000]
                    if (root.fpFastFails <= backoffs.length) {
                        fpRetryTimer.interval = root.fpFastFails > 0 ? backoffs[root.fpFastFails - 1] : 500
                        fpRetryTimer.restart()
                    }
                }
            }
        }
    }

    PamContext {
        id: pam
        config: "system-auth"

        onPamMessage: {
            if (pam.responseRequired) {
                pam.respond(root.submittedPassword)
                root.submittedPassword = ""
            }
        }

        onCompleted: (result) => {
            root.authenticating = false
            root.submittedPassword = ""
            if (result === PamResult.Success) {
                // Map Pill & IslandOverlay underneath WlSessionLock before the
                // unlock animation completes so there is zero vanish gap on release.
                root.stopFingerprint()
                root.desktopReady = true
                root.unlocking = true
            } else {
                root.passwordText = ""
                root.authError = true
                root.shakeTick++
                root.startFingerprint()
            }
        }

        onError: {
            root.authenticating = false
            root.submittedPassword = ""
            root.passwordText = ""
            root.authError = true
            root.shakeTick++
            root.startFingerprint()
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false

        WlSessionLockSurface {
            id: surface
            color: Colors.background

            readonly property bool hasWallpaper: wallpaperImg.status === Image.Ready && surface.width > 0 && surface.height > 0
            readonly property bool onBattery: UPower.onBattery

            function refreshGlassTextures(): void {
                if (!surface.hasWallpaper)
                    return
                Qt.callLater(() => {
                    glassBlurTex.scheduleUpdate()
                    Qt.callLater(() => glassBgCrop.scheduleUpdate())
                })
            }

            onWidthChanged: surface.refreshGlassTextures()
            onHeightChanged: surface.refreshGlassTextures()

            onOnBatteryChanged: {
                if (!sessionLock.locked || root.unlocking)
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

            Connections {
                target: root
                function onShakeTickChanged(): void {
                    if (root.shakeTick > 0) {
                        shakeAnim.start()
                        Qt.callLater(() => passwordInput.forceActiveFocus())
                    }
                }
                function onUnlockingChanged(): void {
                    if (root.unlocking) {
                        batteryInAnim.stop()
                        batteryOutAnim.stop()
                        unlockAnim.restart()
                    }
                }
            }

            Component.onCompleted: {
                if (surface.onBattery) {
                    batteryWrap.opacity = 1.0
                    batteryWrap.scale = 1.0
                    batteryWrap.leftFrac = 0.0
                    batteryWrap.rightFrac = 1.0
                }
                surface.refreshGlassTextures()
                Qt.callLater(() => passwordInput.forceActiveFocus())
            }

            // Sharp desktop wallpaper underneath (revealed smoothly as bgBlur fades out during unlockAnim)
            Image {
                id: wallpaperImg
                anchors.fill: parent
                source: root.wallpaperPath !== "" ? ("file://" + root.wallpaperPath) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                onStatusChanged: {
                    if (status === Image.Ready)
                        surface.refreshGlassTextures()
                }
            }

            // Blurred wallpaper directly over wallpaperImg (avoids 0x0 snapshot race on lock surface init)
            MultiEffect {
                id: bgBlur
                anchors.fill: parent
                source: wallpaperImg
                visible: surface.hasWallpaper && opacity > 0
                opacity: 1.0
                blurEnabled: true
                blur: 0.72
                blurMax: 48
                autoPaddingEnabled: false
            }

            Item {
                id: rawGlassBlur
                anchors.fill: parent
                MultiEffect {
                    anchors.fill: parent
                    source: wallpaperImg
                    visible: surface.hasWallpaper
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
                id: unlockAnim
                PauseAnimation { duration: 20 }
                ParallelAnimation {
                    NumberAnimation { target: bgBlur; property: "opacity"; to: 0.0; duration: 280; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: dimBackdrop; property: "opacity"; to: 0.0; duration: 280; easing.type: Easing.InOutCubic }
                    NumberAnimation { target: glassClockLayer; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.OutCubic }
                    NumberAnimation { target: batteryWrap; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.OutCubic }
                    NumberAnimation { target: batteryWrap; property: "scale"; to: 0.88; duration: 180; easing.type: Easing.OutCubic }
                    SequentialAnimation {
                        NumberAnimation { target: clockMover; property: "y"; to: clockMover.restY + 14; duration: 60; easing.type: Easing.OutCubic }
                        NumberAnimation { target: clockMover; property: "y"; to: clockMover.pillY; duration: 260; easing.type: Easing.InOutCubic }
                    }
                    SequentialAnimation {
                        NumberAnimation { target: bigClock; property: "scale"; to: 1.05; duration: 60; easing.type: Easing.OutCubic }
                        NumberAnimation { target: bigClock; property: "scale"; to: clockMover.pillStartScale; duration: 260; easing.type: Easing.InOutCubic }
                    }
                    NumberAnimation { target: bigClock; property: "opacity"; to: 1.0; duration: 260; easing.type: Easing.InOutCubic }
                    ColorAnimation { target: bigClock; property: "color"; to: Colors.secondary; duration: 280; easing.type: Easing.InOutCubic }
                }
                onFinished: root.finishBootUnlock()
            }

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: islandShake; property: "x"; to: -10; duration: 45; easing.type: Easing.OutCubic }
                NumberAnimation { target: islandShake; property: "x"; to: 10; duration: 60; easing.type: Easing.InOutCubic }
                NumberAnimation { target: islandShake; property: "x"; to: -6; duration: 50; easing.type: Easing.InOutCubic }
                NumberAnimation { target: islandShake; property: "x"; to: 4; duration: 45; easing.type: Easing.OutCubic }
                NumberAnimation { target: islandShake; property: "x"; to: 0; duration: 45; easing.type: Easing.OutCubic }
            }

            Rectangle {
                id: dimBackdrop
                anchors.fill: parent
                color: Colors.background
                opacity: surface.hasWallpaper ? 0.34 : 1.0

                MouseArea {
                    anchors.fill: parent
                    onClicked: passwordInput.forceActiveFocus()
                }
            }

            // z: 4 keeps bigClock visible inside the pill during the closing unlock animation
            Item {
                id: clockMover
                z: 4
                width: bigClock.width
                height: bigClock.height
                x: (surface.width - width) / 2
                y: restY

                readonly property real restY: (surface.height - height) / 2
                readonly property real pillY: (pill.y + pill.height / 2) - height / 2 - (surface.onBattery ? 2.5 : 0)
                readonly property real pillStartScale: bigClock.fontSize > 0 ? (18 / bigClock.fontSize) : 0.05

                onXChanged: if (surface.hasWallpaper) Qt.callLater(() => glassBgCrop.scheduleUpdate())
                onYChanged: if (surface.hasWallpaper && !unlockAnim.running) Qt.callLater(() => glassBgCrop.scheduleUpdate())
                onWidthChanged: if (surface.hasWallpaper) Qt.callLater(() => glassBgCrop.scheduleUpdate())
                onHeightChanged: if (surface.hasWallpaper) Qt.callLater(() => glassBgCrop.scheduleUpdate())

                Clock {
                    id: maskClock
                    anchors.centerIn: parent
                    fontFamily: "Gabarito"
                    fontWeight: Font.Black
                    fontSize: bigClock.fontSize
                    color: "#ffffff"
                    onTimeStrChanged: surface.refreshGlassTextures()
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
                    visible: surface.hasWallpaper
                    opacity: 1.0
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
                    fontWeight: Font.Black
                    fontSize: Math.round(surface.width * 0.20)
                    color: Colors.primary
                    opacity: surface.hasWallpaper ? 0.28 : 0.48
                    scale: 1.0
                    transformOrigin: Item.Center
                }
            }

            Item {
                id: batteryWrap
                z: 2
                visible: opacity > 0
                property real leftFrac: 0.0
                property real rightFrac: 0.0
                width: Math.round(surface.width * 0.16)
                height: 10
                x: (surface.width - width) / 2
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

            Item {
                id: island
                z: 3
                anchors.fill: parent

                readonly property bool hasText: root.passwordText.length > 0
                readonly property int dotStep: 11
                readonly property int promptWidth: Math.min(Math.max(90, root.passwordText.length * dotStep + 28), parent.width - 32)

                CardShadow {
                    target: pill
                }

                Rectangle {
                    id: pill
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.unlocking ? 90 : island.promptWidth
                    height: 40
                    radius: height / 2
                    color: "#1e2019"
                    clip: true
                    border.width: root.authError ? 1 : 0
                    border.color: root.authError ? "#f38ba8" : "transparent"
                    transform: Translate { id: islandShake; x: 0 }

                    Behavior on width {
                        NumberAnimation {
                            duration: root.unlocking ? 240 : 300
                            easing.type: root.unlocking ? Easing.InOutCubic : Easing.BezierSpline
                            easing.bezierCurve: root.unlocking ? [0.42, 0.0, 0.58, 1.0, 1.0, 1.0] : [0.25, 0.80, 0.30, 1.0, 1.0, 1.0]
                        }
                    }
                    Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

                    Text {
                        id: lockIcon
                        anchors.centerIn: parent
                        text: "\ue897"
                        font.family: "Material Symbols Rounded"
                        font.weight: Font.Bold
                        font.pixelSize: 20
                        font.variableAxes: ({ "FILL": 0, "GRAD": 200, "opsz": 24, "wght": 700 })
                        color: root.authError ? "#f38ba8" : Colors.secondary
                        opacity: root.unlocking ? 0 : (island.hasText ? 0 : 1)
                        scale: island.hasText ? 0.7 : 1

                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                    }

                    Item {
                        id: dotsRow
                        property double nextSpawnMs: 0
                        readonly property real totalW: dotModel.count * island.dotStep
                        anchors.verticalCenter: parent.verticalCenter
                        x: (pill.width - dotsRow.totalW) / 2
                        width: dotsRow.totalW
                        height: pill.height
                        opacity: root.unlocking ? 0 : 1
                        scale: root.unlocking ? 0.75 : 1

                        Behavior on x {
                            NumberAnimation {
                                duration: 300
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: [0.25, 0.80, 0.30, 1.0, 1.0, 1.0]
                            }
                        }
                        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.InOutCubic } }

                        function sync(): void {
                            const n = root.passwordText.length
                            if (n === 0)
                                dotsRow.nextSpawnMs = 0
                            while (dotModel.count > n) dotModel.remove(dotModel.count - 1)
                            while (dotModel.count < n) {
                                const now = Date.now()
                                const minGap = 42
                                const startAt = Math.max(now, dotsRow.nextSpawnMs)
                                const delay = Math.min(140, Math.max(0, Math.round(startAt - now)))
                                dotsRow.nextSpawnMs = startAt + minGap
                                dotModel.append({ entryDelay: delay })
                            }
                        }

                        ListModel { id: dotModel }

                        Connections {
                            target: root
                            function onPasswordTextChanged(): void {
                                dotsRow.sync()
                                if (passwordInput.text !== root.passwordText)
                                    passwordInput.text = root.passwordText
                            }
                        }

                        Repeater {
                            model: dotModel
                            delegate: Item {
                                id: dotSlot
                                required property int index
                                required property int entryDelay
                                x: dotSlot.index * island.dotStep
                                width: island.dotStep
                                height: pill.height

                                PasswordDot {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    height: parent.height
                                    dotColor: Colors.secondary
                                    entryDelay: dotSlot.entryDelay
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
                        focus: true
                        enabled: !root.authenticating && !root.unlocking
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
                        text: root.passwordText

                        HoverHandler {
                            cursorShape: Qt.BlankCursor
                        }

                        onTextEdited: {
                            root.passwordText = text
                            if (root.authError && text.length > 0)
                                root.authError = false
                        }

                        Keys.onEscapePressed: {
                            root.passwordText = ""
                            root.authError = false
                        }
                        Keys.onReturnPressed: root.submitPassword()
                        Keys.onEnterPressed: root.submitPassword()
                    }
                }
            }
        }
    }
}
