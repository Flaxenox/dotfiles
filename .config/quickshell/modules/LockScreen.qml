pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Wayland
import ".."

PanelWindow {
    id: lockPanel

    signal locking()

    property bool externalLocked: false
    property bool caffeineEnabled: false
    property bool autoLockEnabled: true
    property int autoLockTimeout: 180
    property bool autoDpmsEnabled: true
    property int autoDpmsTimeout: 210
    property bool autoSuspendEnabled: true
    property int autoSuspendTimeout: 900
    property bool respectInhibitors: true
    property bool capturing: false
    property bool scReady: false
    property bool useWallpaperGlass: false
    property string wallpaperPath: ""
    property bool active: false
    property bool locked: false
    property bool authenticating: false
    property bool authError: false
    property bool entered: false
    property bool unlocking: false
    property string submittedPassword: ""

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins {
        top: -4
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-lockscreen"
    WlrLayershell.keyboardFocus: lockPanel.locked ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    visible: true
    color: "transparent"

    mask: Region {
        item: lockPanel.active ? dimBackdrop : emptyMask
    }

    BackgroundEffect.blurRegion: Region {
        item: lockPanel.active ? dimBackdrop : emptyMask
    }

    Item {
        id: emptyMask
        width: 0
        height: 0
    }

    ShortcutInhibitor {
        window: lockPanel
        enabled: lockPanel.locked
    }

    HyprlandFocusGrab {
        active: lockPanel.locked
        windows: [ lockPanel ]
        onCleared: {
            if (lockPanel.locked)
                Qt.callLater(() => passwordInput.forceActiveFocus())
        }
    }

    readonly property bool onBattery: UPower.onBattery
    onOnBatteryChanged: {
        if (!lockPanel.locked || lockPanel.unlocking)
            return
        if (onBattery) {
            batteryOutAnim.stop()
            lockBatteryWrap.leftFrac = 0.0
            lockBatteryWrap.rightFrac = 0.0
            lockBatteryWrap.opacity = 0.0
            lockBatteryWrap.scale = 0.94
            batteryInAnim.restart()
        } else {
            batteryInAnim.stop()
            lockBatteryWrap.leftFrac = 0.0
            lockBatteryWrap.rightFrac = 1.0
            batteryOutAnim.restart()
        }
    }

    FileView {
        id: wallPathFile
        path: (Quickshell.env("HOME") ?? "") + "/.cache/quickshell_wall"
        blockLoading: true
        printErrors: false
    }

    function lockForLogout(): void {
        if (lockPanel.locked || lockPanel.active || lockPanel.capturing)
            return
        lockPanel.locking()
        lockPanel.useWallpaperGlass = true
        lockPanel.wallpaperPath = (wallPathFile.text() ?? "").trim()
        lockPanel.unlocking = false
        lockPanel.entered = false
        lockPanel.authError = false
        lockPanel.authenticating = false
        lockPanel.submittedPassword = ""
        lockPanel.scReady = false
        passwordInput.text = ""
        dotsRow.sync()
        lockPanel.engageLock(lockPanel.wallpaperPath !== "")
    }

    function lock(): void {
        if (lockPanel.locked || lockPanel.active || lockPanel.capturing)
            return
        lockPanel.locking()
        lockPanel.useWallpaperGlass = false
        lockPanel.unlocking = false
        lockPanel.entered = false
        lockPanel.authError = false
        lockPanel.authenticating = false
        lockPanel.submittedPassword = ""
        lockPanel.scReady = false
        passwordInput.text = ""
        dotsRow.sync()
        lockPanel.capturing = true
        captureTimeout.restart()
    }

    function engageLock(hasCapture: bool): void {
        captureTimeout.stop()
        lockPanel.capturing = false
        lockPanel.scReady = hasCapture
        lockPanel.active = true
        lockPanel.locked = true
        unlockAnim.stop()
        clockMover.y = clockMover.pillY
        bigClock.scale = clockMover.pillStartScale
        bigClock.opacity = 1.0
        bigClock.color = Colors.secondary
        glassClockLayer.opacity = 0.0
        lockBatteryWrap.opacity = 0.0
        lockBatteryWrap.scale = 0.94
        lockBatteryWrap.leftFrac = 0.0
        lockBatteryWrap.rightFrac = 0.0
        batteryInAnim.stop()
        batteryOutAnim.stop()
        if (hasCapture) {
            Qt.callLater(() => {
                glassBlurTex.scheduleUpdate()
                Qt.callLater(() => glassBgCrop.scheduleUpdate())
            })
        }
        enterAnim.restart()
        Qt.callLater(() => {
            passwordInput.forceActiveFocus()
            lockPanel.startFingerprint()
        })
    }

    property bool fpActive: false
    property bool fpAborted: false
    property string fpErr: ""
    property double fpStartMs: 0
    property int fpFastFails: 0
    readonly property string userName: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""

    function handleFpLine(line: string): void {
        lockPanel.fpErr += line + "\n"
        if (line.includes("Fingerprint didn't match") && !lockPanel.fpAborted && lockPanel.locked && !lockPanel.authenticating && !lockPanel.unlocking) {
            lockPanel.authError = true
            shakeAnim.start()
        }
    }

    function startFingerprint(): void {
        if (!lockPanel.locked || lockPanel.authenticating || lockPanel.unlocking || lockPanel.fpActive || lockPanel.userName.length === 0)
            return
        fpRetryTimer.stop()
        lockPanel.fpAborted = false
        lockPanel.fpErr = ""
        lockPanel.fpStartMs = Date.now()
        lockPanel.fpActive = true
        fpProc.running = false
        fpProc.running = true
    }

    function stopFingerprint(): void {
        fpRetryTimer.stop()
        lockPanel.fpAborted = true
        lockPanel.fpFastFails = 0
        if (lockPanel.fpActive || fpProc.running) {
            lockPanel.fpActive = false
            fpProc.running = false
        }
    }

    Timer {
        id: fpRetryTimer
        interval: 250
        repeat: false
        onTriggered: lockPanel.startFingerprint()
    }

    function submitPassword(): void {
        if (!lockPanel.locked || lockPanel.authenticating || lockPanel.unlocking)
            return
        if (passwordInput.text.length === 0)
            return
        lockPanel.stopFingerprint()
        lockPanel.authError = false
        lockPanel.submittedPassword = passwordInput.text
        lockPanel.authenticating = true
        if (!pam.start()) {
            lockPanel.authenticating = false
            lockPanel.submittedPassword = ""
            lockPanel.authError = true
            shakeAnim.start()
        }
    }

    function finishUnlock(): void {
        lockPanel.stopFingerprint()
        unlockAnim.stop()
        batteryInAnim.stop()
        batteryOutAnim.stop()
        lockPanel.locked = false
        lockPanel.active = false
        lockPanel.capturing = false
        lockPanel.scReady = false
        lockPanel.useWallpaperGlass = false
        lockPanel.unlocking = false
        lockPanel.entered = false
        lockPanel.authError = false
        lockPanel.submittedPassword = ""
        passwordInput.text = ""
        dotsRow.sync()
    }

    Timer {
        id: captureTimeout
        interval: 120
        repeat: false
        onTriggered: {
            if (lockPanel.capturing)
                lockPanel.engageLock(false)
        }
    }

    readonly property string autoLockConfigPath: (Quickshell.env("HOME") ?? "") + "/.config/quickshell/autolock.json"

    function applyAutoLockText(raw: string): void {
        if (!raw || raw.trim().length === 0)
            return
        try {
            const cfg = JSON.parse(raw)
            if (!cfg || typeof cfg !== "object")
                return
            if (typeof cfg.lock_enabled === "boolean")
                lockPanel.autoLockEnabled = cfg.lock_enabled
            if (typeof cfg.lock_timeout === "number" && cfg.lock_timeout >= 15)
                lockPanel.autoLockTimeout = Math.round(cfg.lock_timeout)
            if (typeof cfg.dpms_enabled === "boolean")
                lockPanel.autoDpmsEnabled = cfg.dpms_enabled
            if (typeof cfg.dpms_timeout === "number" && cfg.dpms_timeout >= 15)
                lockPanel.autoDpmsTimeout = Math.round(cfg.dpms_timeout)
            if (typeof cfg.suspend_enabled === "boolean")
                lockPanel.autoSuspendEnabled = cfg.suspend_enabled
            if (typeof cfg.suspend_timeout === "number" && cfg.suspend_timeout >= 60)
                lockPanel.autoSuspendTimeout = Math.round(cfg.suspend_timeout)
            if (typeof cfg.respect_inhibitors === "boolean")
                lockPanel.respectInhibitors = cfg.respect_inhibitors
        } catch (e) {}
    }

    FileView {
        id: autoLockFile
        path: lockPanel.autoLockConfigPath
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: lockPanel.applyAutoLockText(text() ?? "")
    }

    Component.onCompleted: lockPanel.applyAutoLockText(autoLockFile.text() ?? "")

    function setDpms(on: bool): void {
        const proc = on ? dpmsOnProc : dpmsOffProc
        proc.running = false
        proc.running = true
    }

    IpcHandler {
        target: "lockscreen"
        function lock(): void {
            lockPanel.lock()
        }
        function reloadAutoLock(): void {
            autoLockFile.reload()
        }
    }

    Process {
        id: dpmsOffProc
        command: ["hyprctl", "dispatch", "hl.dsp.dpms({ action = \"disable\" })"]
    }

    Process {
        id: dpmsOnProc
        command: ["hyprctl", "dispatch", "hl.dsp.dpms({ action = \"enable\" })"]
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
    }

    Timer {
        id: suspendDelayTimer
        interval: 300
        repeat: false
        onTriggered: {
            suspendProc.running = false
            suspendProc.running = true
        }
    }

    IdleMonitor {
        id: lockIdle
        enabled: !lockPanel.externalLocked && !lockPanel.caffeineEnabled && lockPanel.autoLockEnabled && lockPanel.autoLockTimeout > 0
        timeout: lockPanel.autoLockTimeout
        respectInhibitors: lockPanel.respectInhibitors
        onIsIdleChanged: {
            if (lockIdle.enabled && isIdle && !lockPanel.locked && !lockPanel.externalLocked)
                lockPanel.lock()
        }
    }

    IdleMonitor {
        id: dpmsIdle
        enabled: !lockPanel.externalLocked && !lockPanel.caffeineEnabled && lockPanel.autoDpmsEnabled && lockPanel.autoDpmsTimeout > 0
        timeout: lockPanel.autoDpmsTimeout
        respectInhibitors: lockPanel.respectInhibitors
        onIsIdleChanged: {
            if (!dpmsIdle.enabled)
                return
            lockPanel.setDpms(!isIdle)
        }
    }

    IdleMonitor {
        id: suspendIdle
        enabled: !lockPanel.externalLocked && !lockPanel.caffeineEnabled && lockPanel.autoSuspendEnabled && lockPanel.autoSuspendTimeout > 0
        timeout: lockPanel.autoSuspendTimeout
        respectInhibitors: lockPanel.respectInhibitors
        onIsIdleChanged: {
            if (!suspendIdle.enabled)
                return
            if (isIdle) {
                if (!lockPanel.locked && !lockPanel.externalLocked)
                    lockPanel.lock()
                suspendDelayTimer.restart()
            } else {
                suspendDelayTimer.stop()
            }
        }
    }

    Process {
        id: fpProc
        command: [
            "sudo", "-n",
            "/usr/local/bin/elan7001-cli", "verify",
            "--user", lockPanel.userName,
            "--confirm-hardware-write"
        ]
        stdout: SplitParser {
            onRead: (line) => lockPanel.handleFpLine(line)
        }
        stderr: SplitParser {
            onRead: (line) => lockPanel.handleFpLine(line)
        }
        onExited: (exitCode) => {
            lockPanel.fpActive = false
            if (lockPanel.fpAborted || !lockPanel.locked || lockPanel.unlocking)
                return
            if (exitCode === 0) {
                lockPanel.fpFastFails = 0
                lockPanel.unlocking = true
                enterAnim.stop()
                batteryInAnim.stop()
                batteryOutAnim.stop()
                unlockAnim.restart()
            } else {
                const err = (lockPanel.fpErr || "").toLowerCase()
                const isPermanent = err.includes("password is required")
                    || err.includes("no enrolled templates")
                    || err.includes("command not found")
                    || (err.includes("elan7001-cli") && (err.includes("not found") || err.includes("no such file")))
                if (isPermanent)
                    return
                const elapsed = Date.now() - lockPanel.fpStartMs
                const isMismatch = err.includes("fingerprint didn't match")
                const isTimeout = !isMismatch && (err.includes("timed out") || err.includes("timeout") || err.includes("no finger") || elapsed >= 12000)
                if (isTimeout) {
                    lockPanel.fpFastFails = 0
                    if (!lockPanel.authenticating) {
                        fpRetryTimer.interval = 250
                        fpRetryTimer.restart()
                    }
                    return
                }
                if (elapsed < 1000)
                    lockPanel.fpFastFails++
                else
                    lockPanel.fpFastFails = 0
                if (!lockPanel.authenticating) {
                    if (!isMismatch && lockPanel.fpFastFails === 0) {
                        lockPanel.authError = true
                        shakeAnim.start()
                    }
                    const backoffs = [600, 1200, 2000, 3000, 5000]
                    if (lockPanel.fpFastFails <= backoffs.length) {
                        fpRetryTimer.interval = lockPanel.fpFastFails > 0 ? backoffs[lockPanel.fpFastFails - 1] : 500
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
                pam.respond(lockPanel.submittedPassword)
                lockPanel.submittedPassword = ""
            }
        }

        onCompleted: (result) => {
            lockPanel.authenticating = false
            lockPanel.submittedPassword = ""
            if (result === PamResult.Success) {
                lockPanel.stopFingerprint()
                lockPanel.unlocking = true
                enterAnim.stop()
                batteryInAnim.stop()
                batteryOutAnim.stop()
                unlockAnim.restart()
            } else {
                passwordInput.text = ""
                lockPanel.authError = true
                shakeAnim.start()
                Qt.callLater(() => passwordInput.forceActiveFocus())
                lockPanel.startFingerprint()
            }
        }

        onError: {
            lockPanel.authenticating = false
            lockPanel.submittedPassword = ""
            passwordInput.text = ""
            lockPanel.authError = true
            shakeAnim.start()
            Qt.callLater(() => passwordInput.forceActiveFocus())
            lockPanel.startFingerprint()
        }
    }

    // Offscreen one-frame desktop capture used strictly as the refractive glass texture behind bigClock
    Item {
        id: scHost
        anchors.fill: parent

        Loader {
            id: scLoader
            anchors.fill: parent
            active: !lockPanel.useWallpaperGlass && (lockPanel.capturing || lockPanel.active)
            sourceComponent: ScreencopyView {
                captureSource: lockPanel.screen
                paintCursor: false
                live: false
                constraintSize: Qt.size(960, 540)

                Component.onCompleted: Qt.callLater(() => captureFrame())

                onHasContentChanged: {
                    if (hasContent && lockPanel.capturing)
                        Qt.callLater(() => lockPanel.engageLock(true))
                }
            }
        }
    }

    ShaderEffectSource {
        id: scHiddenTex
        anchors.fill: parent
        sourceItem: scHost
        hideSource: true
        live: lockPanel.capturing || lockPanel.active
        visible: false
    }

    Item {
        id: rawGlassBlur
        anchors.fill: parent

        Image {
            id: lockWallpaperImg
            anchors.fill: parent
            z: -1
            visible: lockPanel.useWallpaperGlass && lockPanel.wallpaperPath !== ""
            source: (lockPanel.useWallpaperGlass && lockPanel.wallpaperPath !== "") ? ("file://" + lockPanel.wallpaperPath) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            onStatusChanged: {
                if (status === Image.Ready && lockPanel.useWallpaperGlass && lockPanel.active) {
                    Qt.callLater(() => {
                        glassBlurTex.scheduleUpdate()
                        Qt.callLater(() => glassBgCrop.scheduleUpdate())
                    })
                }
            }
        }

        MultiEffect {
            anchors.fill: parent
            source: lockPanel.useWallpaperGlass ? lockWallpaperImg : scHiddenTex
            visible: lockPanel.scReady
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
        NumberAnimation {
            target: dimBackdrop
            property: "opacity"
            from: 0.0
            to: 0.34
            duration: 340
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: clockMover
            property: "y"
            from: clockMover.pillY
            to: clockMover.restY
            duration: 360
            easing.type: Easing.InOutBack
            easing.overshoot: 0.85
        }
        NumberAnimation {
            target: bigClock
            property: "scale"
            from: clockMover.pillStartScale
            to: 1.0
            duration: 380
            easing.type: Easing.InOutBack
            easing.overshoot: 1.15
        }
        NumberAnimation {
            target: bigClock
            property: "opacity"
            from: 1.0
            to: lockPanel.scReady ? 0.28 : 0.48
            duration: 340
            easing.type: Easing.InOutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: 100 }
            ScriptAction {
                script: if (lockPanel.scReady) glassBgCrop.scheduleUpdate()
            }
            NumberAnimation {
                target: glassClockLayer
                property: "opacity"
                from: 0.0
                to: 1.0
                duration: 240
                easing.type: Easing.InOutCubic
            }
        }
        ColorAnimation {
            target: bigClock
            property: "color"
            from: Colors.secondary
            to: Colors.primary
            duration: 360
            easing.type: Easing.InOutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: 240 }
            ScriptAction {
                script: {
                    if (lockPanel.onBattery && !lockPanel.unlocking)
                        batteryInAnim.restart()
                }
            }
        }
        SequentialAnimation {
            PauseAnimation { duration: 90 }
            ParallelAnimation {
                NumberAnimation {
                    target: lockIcon
                    property: "opacity"
                    from: 0.0
                    to: 1.0
                    duration: 200
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: lockIcon
                    property: "scale"
                    from: 0.75
                    to: 1.0
                    duration: 220
                    easing.type: Easing.InOutCubic
                }
            }
            ScriptAction {
                script: lockPanel.entered = true
            }
        }
    }

    ParallelAnimation {
        id: batteryInAnim
        NumberAnimation {
            target: lockBatteryWrap
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 320
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: lockBatteryWrap
            property: "scale"
            from: 0.94
            to: 1.0
            duration: 360
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: lockBatteryWrap
            property: "rightFrac"
            from: 0.0
            to: 1.0
            duration: 680
            easing.type: Easing.InOutCubic
        }
    }

    ParallelAnimation {
        id: batteryOutAnim
        NumberAnimation {
            target: lockBatteryWrap
            property: "leftFrac"
            from: 0.0
            to: 1.0
            duration: 580
            easing.type: Easing.InOutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: 280 }
            ParallelAnimation {
                NumberAnimation {
                    target: lockBatteryWrap
                    property: "opacity"
                    to: 0.0
                    duration: 300
                    easing.type: Easing.InOutCubic
                }
                NumberAnimation {
                    target: lockBatteryWrap
                    property: "scale"
                    to: 0.94
                    duration: 300
                    easing.type: Easing.InOutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: unlockAnim
        PauseAnimation { duration: 20 }
        ParallelAnimation {
            NumberAnimation {
                target: dimBackdrop
                property: "opacity"
                to: 0.0
                duration: 280
                easing.type: Easing.InOutCubic
            }
            NumberAnimation {
                target: glassClockLayer
                property: "opacity"
                to: 0.0
                duration: 160
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: lockBatteryWrap
                property: "opacity"
                to: 0.0
                duration: 160
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: lockBatteryWrap
                property: "scale"
                to: 0.88
                duration: 180
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                NumberAnimation {
                    target: clockMover
                    property: "y"
                    to: clockMover.restY + 14
                    duration: 60
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: clockMover
                    property: "y"
                    to: clockMover.pillY
                    duration: 260
                    easing.type: Easing.InOutCubic
                }
            }
            SequentialAnimation {
                NumberAnimation {
                    target: bigClock
                    property: "scale"
                    to: 1.05
                    duration: 60
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: bigClock
                    property: "scale"
                    to: clockMover.pillStartScale
                    duration: 260
                    easing.type: Easing.InOutCubic
                }
            }
            NumberAnimation {
                target: bigClock
                property: "opacity"
                to: 1.0
                duration: 260
                easing.type: Easing.InOutCubic
            }
            ColorAnimation {
                target: bigClock
                property: "color"
                to: Colors.secondary
                duration: 280
                easing.type: Easing.InOutCubic
            }
        }
        ScriptAction {
            script: lockPanel.finishUnlock()
        }
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: islandShake; property: "x"; to: -10; duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: 10;  duration: 60; easing.type: Easing.InOutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: -6;  duration: 50; easing.type: Easing.InOutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: 4;   duration: 45; easing.type: Easing.OutCubic }
        NumberAnimation { target: islandShake; property: "x"; to: 0;   duration: 45; easing.type: Easing.OutCubic }
    }

    // Normal live compositor blur + dim backdrop
    Rectangle {
        id: dimBackdrop
        anchors.fill: parent
        visible: lockPanel.active
        color: "#12140e"
        opacity: 0

        MouseArea {
            anchors.fill: parent
            onClicked: passwordInput.forceActiveFocus()
        }
    }

    // Clock that flies out from the pill into the center (and back into the pill on unlock)
    Item {
        id: clockMover
        z: 2
        visible: lockPanel.active
        width: bigClock.width
        height: bigClock.height
        x: (lockPanel.width - width) / 2
        y: restY

        readonly property real restY: (lockPanel.height - height) / 2
        readonly property real pillY: (pill.y + pill.height / 2) - height / 2 - (lockPanel.onBattery ? 2.5 : 0)
        readonly property real pillStartScale: bigClock.fontSize > 0 ? (18 / bigClock.fontSize) : 0.05

        onXChanged: if (lockPanel.scReady) Qt.callLater(() => glassBgCrop.scheduleUpdate())
        onYChanged: if (lockPanel.scReady && !enterAnim.running && !unlockAnim.running) Qt.callLater(() => glassBgCrop.scheduleUpdate())
        onWidthChanged: if (lockPanel.scReady) Qt.callLater(() => glassBgCrop.scheduleUpdate())
        onHeightChanged: if (lockPanel.scReady) Qt.callLater(() => glassBgCrop.scheduleUpdate())

        Clock {
            id: maskClock
            anchors.centerIn: parent
            fontFamily: "Gabarito"
            fontWeight: Font.Black
            fontSize: bigClock.fontSize
            color: "#ffffff"
            onTimeStrChanged: {
                if (lockPanel.scReady) {
                    Qt.callLater(() => {
                        glassBlurTex.scheduleUpdate()
                        Qt.callLater(() => glassBgCrop.scheduleUpdate())
                    })
                }
            }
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

        // See-through frosted glass layer (heavier blur + Colors.primary tint) masked to the clock glyphs
        Item {
            id: glassClockLayer
            anchors.fill: parent
            visible: lockPanel.scReady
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

        // Translucent primary glaze on top (also serves as the smooth pill->center morphing clock)
        Clock {
            id: bigClock
            anchors.centerIn: parent
            fontFamily: "Gabarito"
            fontWeight: Font.Black
            fontSize: Math.round(lockPanel.width * 0.20)
            color: Colors.primary
            opacity: 0.28
            scale: 1.0
            transformOrigin: Item.Center
        }
    }

    // Battery bar under the center clock when on battery
    Item {
        id: lockBatteryWrap
        z: 2
        visible: lockPanel.active && opacity > 0
        property real leftFrac: 0.0
        property real rightFrac: 0.0
        width: Math.round(lockPanel.width * 0.16)
        height: 10
        x: (lockPanel.width - width) / 2
        y: clockMover.restY + clockMover.height - 26
        opacity: 0
        scale: 0.94
        transformOrigin: Item.Center

        Rectangle {
            id: lockBatteryTrack
            anchors.fill: parent
            radius: height / 2
            clip: true
            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)

            Rectangle {
                id: lockBatteryFill
                readonly property real targetWidth: lockBatteryTrack.width * (UPower.displayDevice?.percentage ?? 0)
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                x: targetWidth * lockBatteryWrap.leftFrac
                width: Math.max(0, targetWidth * (lockBatteryWrap.rightFrac - lockBatteryWrap.leftFrac))
                radius: parent.radius
                color: (UPower.displayDevice?.percentage ?? 0) <= 0.2
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.78)
                       : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.65)
            }
        }
    }

    // Top island pill - exact match with Pill.qml position (topMargin: 12 with margins.top: -4)
    Item {
        id: island
        z: 1
        anchors.fill: parent
        visible: lockPanel.active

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
            width: lockPanel.unlocking ? 90 : island.promptWidth
            height: 40
            radius: height / 2
            color: "#1e2019"
            clip: true
            border.width: lockPanel.authError ? 1 : 0
            border.color: lockPanel.authError ? "#f38ba8" : "transparent"
            transform: Translate { id: islandShake; x: 0 }

            Behavior on width {
                NumberAnimation {
                    duration: lockPanel.unlocking ? 240 : 300
                    easing.type: lockPanel.unlocking ? Easing.InOutCubic : Easing.BezierSpline
                    easing.bezierCurve: lockPanel.unlocking ? [0.42, 0.0, 0.58, 1.0, 1.0, 1.0] : [0.25, 0.80, 0.30, 1.0, 1.0, 1.0]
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
                color: lockPanel.authError ? "#f38ba8" : Colors.secondary
                opacity: lockPanel.unlocking ? 0 : (lockPanel.entered ? (island.hasText ? 0 : 1) : 0)
                scale: lockPanel.entered ? (island.hasText ? 0.7 : 1) : 0.75

                Behavior on opacity { enabled: lockPanel.entered; NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                Behavior on scale { enabled: lockPanel.entered; NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
            }

            Item {
                id: dotsRow
                property double nextSpawnMs: 0
                readonly property real totalW: dotModel.count * island.dotStep
                anchors.verticalCenter: parent.verticalCenter
                x: (pill.width - dotsRow.totalW) / 2
                width: dotsRow.totalW
                height: pill.height
                opacity: lockPanel.unlocking ? 0 : 1
                scale: lockPanel.unlocking ? 0.75 : 1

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
                    const n = passwordInput.text.length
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
                focus: lockPanel.locked
                enabled: lockPanel.locked && !lockPanel.authenticating && !lockPanel.unlocking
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
                    if (lockPanel.authError && text.length > 0)
                        lockPanel.authError = false
                }

                Keys.onReturnPressed: lockPanel.submitPassword()
                Keys.onEnterPressed: lockPanel.submitPassword()
            }
        }
    }
}
