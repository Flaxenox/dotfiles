pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Services.Polkit
import Quickshell.Wayland
import ".."

PanelWindow {
    id: panel

    // "closed" | "wallpaper" | "theme" | "launcher" | "control" | "polkit" | "notification" | "mediaToast" | "osd"
    property string mode: "closed"
    property string lastMode: "closed"
    property bool pillHovered: false
    property bool dndEnabled: false
    signal requestLock()
    readonly property bool open: panel.mode !== "closed"
    readonly property bool modalOpen: panel.mode === "wallpaper" || panel.mode === "theme" || panel.mode === "launcher" || panel.mode === "control" || panel.mode === "polkit"
    readonly property bool nonBlockingOpen: panel.mode === "notification" || panel.mode === "mediaToast" || panel.mode === "osd"

    property var currentNotif: null
    property var notifQueue: []

    readonly property MprisPlayer activePlayer: {
        const list = Mpris.players.values ?? []
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (p && p.isPlaying)
                return p
        }
        return null
    }
    readonly property MprisPlayer controlPlayer: {
        if (panel.activePlayer)
            return panel.activePlayer
        const list = Mpris.players.values ?? []
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (p && (p.trackTitle || p.identity))
                return p
        }
        return null
    }
    readonly property string liveTrackTitle: String(panel.activePlayer?.trackTitle ?? "").trim()
    readonly property string liveTrackArtist: String(panel.activePlayer?.trackArtist ?? "").trim()
    readonly property string liveTrackArt: String(panel.activePlayer?.trackArtUrl ?? "")
    readonly property string liveTrackKey: panel.activePlayer && panel.liveTrackTitle.length > 0
        ? (panel.liveTrackTitle + "\u0000" + panel.liveTrackArtist)
        : ""
    property string lastAnnouncedTrackKey: ""
    property bool mprisInitialized: false

    function showMediaToastFor(player, glyph: string, durationMs: int): void {
        if (!player)
            return
        if (panel.modalOpen || panel.mode === "notification")
            return
        const title = String(player.trackTitle ?? "").trim() || String(player.identity ?? "Media")
        const artist = String(player.trackArtist ?? "").trim()
        mediaToastView.player = player
        mediaToastView.title = title
        mediaToastView.artist = artist
        mediaToastView.artUrl = String(player.trackArtUrl ?? "")
        mediaToastView.appIcon = player.desktopEntry
            || (player.identity ? player.identity.toLowerCase() : "multimedia-player")
        mediaToastView.actionGlyph = glyph
        mediaToastTimer.interval = durationMs

        if (panel.mode !== "mediaToast")
            panel.mode = "mediaToast"
        else
            mediaToastTimer.restart()
    }

    function triggerMediaToast(): void {
        if (!panel.activePlayer || panel.liveTrackTitle.length === 0)
            return
        if (panel.liveTrackKey === panel.lastAnnouncedTrackKey)
            return
        panel.lastAnnouncedTrackKey = panel.liveTrackKey
        if (panel.pillHovered || panel.dndEnabled)
            return
        panel.showMediaToastFor(panel.activePlayer, "", 2800)
    }

    IpcHandler {
        target: "media"
        function playPause(): void {
            const p = panel.controlPlayer
            if (!p || !p.canTogglePlaying)
                return
            const willPlay = !p.isPlaying
            p.togglePlaying()
            panel.showMediaToastFor(p, willPlay ? "\ue037" : "\ue034", 2000)
        }
        function next(): void {
            const p = panel.controlPlayer
            if (!p || !p.canGoNext)
                return
            p.next()
            panel.showMediaToastFor(p, "\ue044", 2400)
        }
        function previous(): void {
            const p = panel.controlPlayer
            if (!p || !p.canGoPrevious)
                return
            p.previous()
            panel.showMediaToastFor(p, "\ue045", 2400)
        }
        function stop(): void {
            const p = panel.controlPlayer
            if (!p)
                return
            p.stop()
            panel.showMediaToastFor(p, "\ue047", 1800)
        }
    }

    // PipeWire volume & mic state for automatic OSD
    property bool audioOsdReady: false
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property real sinkVol: panel.sink?.audio?.volume ?? 0.0
    readonly property bool sinkMuted: panel.sink?.audio?.muted ?? false
    readonly property bool sourceMuted: panel.source?.audio?.muted ?? false

    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ]
    }

    Component.onCompleted: {
        panel.lastAnnouncedTrackKey = panel.liveTrackKey
        mprisInitTimer.start()
        audioInitTimer.start()
    }

    Timer {
        id: audioInitTimer
        interval: 900
        repeat: false
        onTriggered: panel.audioOsdReady = true
    }

    onSinkChanged: {
        if (!panel.audioOsdReady)
            return
        audioInitTimer.restart()
        panel.audioOsdReady = false
    }

    onSinkVolChanged: {
        if (panel.audioOsdReady && panel.sink)
            panel.showOsd("volume", panel.sinkVol, panel.sinkMuted)
    }

    onSinkMutedChanged: {
        if (panel.audioOsdReady && panel.sink)
            panel.showOsd("volume", panel.sinkVol, panel.sinkMuted)
    }

    onSourceMutedChanged: {
        if (panel.audioOsdReady && panel.source)
            panel.showOsd("mic", panel.source.audio?.volume ?? 1.0, panel.sourceMuted)
    }

    Timer {
        id: osdTimer
        interval: 1800
        repeat: false
        onTriggered: {
            if (panel.mode === "osd")
                panel.mode = "closed"
        }
    }

    // Backlight state + coalesced logind SetBrightness for zero-lag brightness keys
    property int cachedBrightnessPct: -1
    property int pendingBrightnessRaw: -1

    FileView {
        id: curBrightnessFile
        path: "/sys/class/backlight/intel_backlight/brightness"
    }

    FileView {
        id: maxBrightnessFile
        path: "/sys/class/backlight/intel_backlight/max_brightness"
    }

    Process {
        id: brightnessSetProc
        property int rawTarget: 1000
        command: [
            "busctl", "call",
            "org.freedesktop.login1",
            "/org/freedesktop/login1/session/auto",
            "org.freedesktop.login1.Session",
            "SetBrightness", "ssu",
            "backlight", "intel_backlight", String(brightnessSetProc.rawTarget)
        ]
        onExited: {
            if (panel.pendingBrightnessRaw >= 0 && panel.pendingBrightnessRaw !== brightnessSetProc.rawTarget) {
                const nextRaw = panel.pendingBrightnessRaw
                panel.pendingBrightnessRaw = -1
                brightnessSetProc.rawTarget = nextRaw
                brightnessSetProc.running = true
            } else {
                panel.pendingBrightnessRaw = -1
            }
        }
    }

    function applyBrightnessPct(pct: int): void {
        const clamped = Math.max(5, Math.min(100, Math.round(pct / 5) * 5))
        panel.cachedBrightnessPct = clamped
        panel.showOsd("brightness", clamped / 100.0, false)
        const maxVal = parseInt(maxBrightnessFile.text().trim()) || 19200
        const raw = Math.max(2, Math.min(maxVal, Math.round(Math.pow(clamped / 100.0, 4) * maxVal)))
        if (brightnessSetProc.running) {
            panel.pendingBrightnessRaw = raw
        } else {
            brightnessSetProc.rawTarget = raw
            brightnessSetProc.running = true
        }
    }

    function refreshBrightnessCache(): void {
        const cur = parseInt(curBrightnessFile.text().trim()) || 0
        const maxVal = parseInt(maxBrightnessFile.text().trim()) || 19200
        const pct = Math.round((Math.pow(cur / maxVal, 0.25) * 100) / 5) * 5
        panel.cachedBrightnessPct = Math.max(5, Math.min(100, pct))
    }

    function stepBrightness(delta: int): void {
        if (panel.cachedBrightnessPct < 0)
            panel.refreshBrightnessCache()
        panel.applyBrightnessPct(panel.cachedBrightnessPct + delta)
    }

    function showOsd(kind: string, val: real, isMuted: bool): void {
        if (panel.modalOpen || panel.mode === "notification")
            return
        const clamped = Math.max(0.0, Math.min(1.0, val))
        if (panel.mode !== "osd") {
            osdView.openFresh(kind, clamped, isMuted)
            panel.mode = "osd"
        } else {
            osdView.kind = kind
            osdView.value = clamped
            osdView.muted = isMuted
            osdTimer.restart()
        }
    }

    IpcHandler {
        target: "osd"
        function volume(): void {
            if (panel.sink)
                panel.showOsd("volume", panel.sinkVol, panel.sinkMuted)
        }
        function mic(): void {
            if (panel.source)
                panel.showOsd("mic", panel.source.audio?.volume ?? 1.0, panel.sourceMuted)
        }
        function brightness(pct: string): void {
            const n = parseFloat(pct)
            if (!isNaN(n))
                panel.showOsd("brightness", n / 100.0, false)
        }
        function brightnessStep(delta: int): void {
            panel.stepBrightness(delta)
        }
    }

    Timer {
        id: mprisInitTimer
        interval: 1200
        repeat: false
        onTriggered: {
            panel.lastAnnouncedTrackKey = panel.liveTrackKey
            panel.mprisInitialized = true
        }
    }

    onLiveTrackKeyChanged: {
        if (!panel.mprisInitialized)
            return
        if (panel.liveTrackKey === "" || panel.liveTrackKey === panel.lastAnnouncedTrackKey)
            return
        mediaDebounceTimer.restart()
    }

    Timer {
        id: mediaDebounceTimer
        interval: 180
        repeat: false
        onTriggered: panel.triggerMediaToast()
    }

    Timer {
        id: mediaToastTimer
        interval: 2800
        repeat: false
        onTriggered: {
            if (panel.mode === "mediaToast")
                panel.mode = "closed"
        }
    }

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
    WlrLayershell.layer: panel.mode === "polkit" ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: panel.mode === "polkit"
        ? WlrKeyboardFocus.Exclusive
        : ((panel.modalOpen || (panel.mode === "notification" && notifView.replyFocused))
           ? WlrKeyboardFocus.OnDemand
           : WlrKeyboardFocus.None)
    visible: true
    color: "transparent"

    onModeChanged: {
        if (panel.lastMode === "polkit" && panel.mode !== "polkit"
                && polkitAgent.flow && !polkitAgent.flow.isCompleted) {
            polkitAgent.flow.cancelAuthenticationRequest()
        }
        panel.lastMode = panel.mode

        if (panel.mode === "wallpaper") {
            notifExpireTimer.stop()
            mediaToastTimer.stop()
            osdTimer.stop()
            resetTimer.stop()
            wallView.schedulePreview()
            Qt.callLater(() => wallView.focusList())
        } else if (panel.mode === "theme") {
            notifExpireTimer.stop()
            mediaToastTimer.stop()
            osdTimer.stop()
            wallView.cancelPreview()
            resetTimer.stop()
            Qt.callLater(() => themeView.focusList())
        } else if (panel.mode === "launcher") {
            wallView.cancelPreview()
            resetTimer.stop()
            launcherView.resetIndex()
            Qt.callLater(() => launcherView.focusSearch())
        } else if (panel.mode === "control") {
            notifExpireTimer.stop()
            mediaToastTimer.stop()
            osdTimer.stop()
            wallView.cancelPreview()
            resetTimer.stop()
            if (panel.cachedBrightnessPct < 0)
                panel.refreshBrightnessCache()
            Qt.callLater(() => controlView.focusDefault())
        } else if (panel.mode === "polkit") {
            notifExpireTimer.stop()
            mediaToastTimer.stop()
            osdTimer.stop()
            wallView.cancelPreview()
            resetTimer.stop()
            Qt.callLater(() => polkitView.focusInput())
        } else if (panel.mode === "notification") {
            mediaToastTimer.stop()
            osdTimer.stop()
            wallView.cancelPreview()
            resetTimer.stop()
            panel.restartExpireTimer()
        } else if (panel.mode === "mediaToast") {
            notifExpireTimer.stop()
            osdTimer.stop()
            wallView.cancelPreview()
            resetTimer.stop()
            mediaToastTimer.restart()
        } else if (panel.mode === "osd") {
            notifExpireTimer.stop()
            mediaToastTimer.stop()
            wallView.cancelPreview()
            resetTimer.stop()
            osdTimer.restart()
        } else {
            notifExpireTimer.stop()
            mediaToastTimer.stop()
            osdTimer.stop()
            wallView.cancelPreview()
            resetTimer.restart()
            if (panel.notifQueue.length > 0 && !polkitAgent.isActive)
                Qt.callLater(() => panel.showNextNotification())
        }
    }

    function restartExpireTimer(): void {
        notifExpireTimer.stop()
        if (!panel.currentNotif)
            return
        if (panel.currentNotif.urgency === NotificationUrgency.Critical)
            return
        if (cardHover.hovered || notifView.replyFocused)
            return
        const t = panel.currentNotif.expireTimeout
        notifExpireTimer.interval = (t > 0) ? Math.min(Math.max(t, 2500), 10000) : 5000
        notifExpireTimer.restart()
    }

    function enqueueNotification(notif): void {
        if (!notif)
            return
        if (panel.dndEnabled && notif.urgency !== NotificationUrgency.Critical) {
            notif.expire()
            return
        }
        notif.closed.connect(() => panel.handleNotifClosed(notif))
        if (panel.mode === "closed" || panel.mode === "mediaToast" || panel.mode === "osd") {
            panel.currentNotif = notif
            notifView.clearReply()
            panel.mode = "notification"
        } else if (panel.mode === "notification" && !cardHover.hovered && !notifView.replyFocused) {
            if (panel.currentNotif && !panel.currentNotif.transient) {
                const q = panel.notifQueue.slice()
                q.unshift(panel.currentNotif)
                panel.notifQueue = q
            } else if (panel.currentNotif) {
                panel.currentNotif.expire()
            }
            panel.currentNotif = notif
            notifView.clearReply()
            panel.restartExpireTimer()
        } else {
            const q = panel.notifQueue.slice()
            q.push(notif)
            panel.notifQueue = q
        }
    }

    function showNextNotification(): void {
        if (panel.notifQueue.length === 0) {
            panel.currentNotif = null
            if (panel.mode === "notification")
                panel.mode = "closed"
            return
        }
        const q = panel.notifQueue.slice()
        const next = q.shift()
        panel.notifQueue = q
        panel.currentNotif = next
        notifView.clearReply()
        if (panel.mode !== "notification")
            panel.mode = "notification"
        else
            panel.restartExpireTimer()
    }

    function dismissCurrentNotif(expired: bool): void {
        notifExpireTimer.stop()
        const n = panel.currentNotif
        panel.currentNotif = null
        if (n) {
            if (expired)
                n.expire()
            else
                n.dismiss()
        }
        panel.showNextNotification()
    }

    function handleNotifClosed(notif): void {
        if (panel.currentNotif === notif) {
            notifExpireTimer.stop()
            panel.currentNotif = null
            panel.showNextNotification()
            return
        }
        const idx = panel.notifQueue.indexOf(notif)
        if (idx >= 0) {
            const q = panel.notifQueue.slice()
            q.splice(idx, 1)
            panel.notifQueue = q
        }
    }

    Timer {
        id: notifExpireTimer
        repeat: false
        onTriggered: panel.dismissCurrentNotif(true)
    }

    NotificationServer {
        id: notifServer
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: true
        inlineReplySupported: true
        onNotification: (notif) => {
            notif.tracked = true
            panel.enqueueNotification(notif)
        }
    }

    Timer {
        id: resetTimer
        interval: 300
        onTriggered: {
            if (panel.mode !== "launcher")
                launcherView.clearQuery()
        }
    }

    mask: Region {
        item: !panel.open
              ? emptyMask
              : (panel.nonBlockingOpen ? card : backdrop)
    }

    Item {
        id: emptyMask
        width: 0
        height: 0
    }

    PolkitAgent {
        id: polkitAgent

        onAuthenticationRequestStarted: {
            polkitView.reset()
            panel.mode = "polkit"
            Qt.callLater(() => polkitView.focusInput())
        }

        onIsActiveChanged: {
            if (!isActive && panel.mode === "polkit")
                panel.mode = "closed"
        }
    }

    Connections {
        target: polkitAgent.flow

        function onAuthenticationSucceeded(): void {
            if (panel.mode === "polkit")
                panel.mode = "closed"
        }

        function onAuthenticationRequestCancelled(): void {
            if (panel.mode === "polkit")
                panel.mode = "closed"
        }

        function onAuthenticationFailed(): void {
            if (panel.mode === "polkit")
                polkitView.handleFlowFailed()
        }

        function onSupplementaryIsErrorChanged(): void {
            if (panel.mode === "polkit" && polkitAgent.flow?.supplementaryIsError)
                polkitView.handleRetryError()
        }

        function onIsResponseRequiredChanged(): void {
            if (panel.mode === "polkit" && polkitAgent.flow?.isResponseRequired && polkitView.submitting) {
                polkitView.submitting = false
                Qt.callLater(() => polkitView.focusInput())
            }
        }
    }

    ShortcutInhibitor {
        window: panel
        enabled: panel.mode === "polkit"
    }

    HyprlandFocusGrab {
        active: panel.modalOpen
        windows: [ panel ]
        onCleared: {
            if (panel.mode === "polkit")
                Qt.callLater(() => polkitView.focusInput())
            else if (panel.modalOpen)
                panel.mode = "closed"
        }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void {
            if (panel.mode === "polkit")
                return
            panel.mode = (panel.mode === "wallpaper" ? "closed" : "wallpaper")
        }
        function close(): void {
            if (panel.mode === "wallpaper")
                panel.mode = "closed"
        }
    }

    IpcHandler {
        target: "theme"
        function toggle(): void {
            if (panel.mode === "polkit")
                return
            panel.mode = (panel.mode === "theme" ? "closed" : "theme")
        }
        function close(): void {
            if (panel.mode === "theme")
                panel.mode = "closed"
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            if (panel.mode === "polkit")
                return
            panel.mode = (panel.mode === "launcher" ? "closed" : "launcher")
        }
        function close(): void {
            if (panel.mode === "launcher")
                panel.mode = "closed"
        }
    }

    IpcHandler {
        target: "control"
        function toggle(): void {
            if (panel.mode === "polkit")
                return
            panel.mode = (panel.mode === "control" ? "closed" : "control")
        }
        function close(): void {
            if (panel.mode === "control")
                panel.mode = "closed"
        }
    }

    // Full-screen backdrop: click outside closes wallpaper/launcher (only Esc cancels polkit)
    MouseArea {
        id: backdrop
        anchors.fill: parent
        onClicked: {
            if (panel.mode === "polkit")
                polkitView.focusInput()
            else
                panel.mode = "closed"
        }
        onWheel: (wheel) => {
            if (panel.mode === "wallpaper")
                wallView.handleWheel(wheel)
            else if (panel.mode === "theme")
                themeView.handleWheel(wheel)
        }
    }

    CardShadow {
        target: card
    }

    Rectangle {
        id: card
        readonly property real wallW: panel.width > 0 ? Math.min(panel.width - 48, 740) : 740
        readonly property real wallH: 228
        readonly property real launchW: 420
        property real launchH: launcherView.preferredHeight
        Behavior on launchH {
            NumberAnimation {
                duration: targetValue < launchH ? 320 : 200
                easing.type: Easing.InOutCubic
            }
        }
        readonly property real polkitHoverW: 460
        readonly property real polkitHoverH: 122
        property bool morphing: false

        HoverHandler {
            id: cardHover
            enabled: panel.mode === "polkit" || panel.nonBlockingOpen
            onHoveredChanged: {
                if (panel.mode === "notification") {
                    if (hovered)
                        notifExpireTimer.stop()
                    else
                        panel.restartExpireTimer()
                } else if (panel.mode === "mediaToast") {
                    if (hovered)
                        mediaToastTimer.stop()
                    else
                        mediaToastTimer.restart()
                } else if (panel.mode === "osd") {
                    if (hovered)
                        osdTimer.stop()
                    else
                        osdTimer.restart()
                }
            }
        }

        anchors.top: parent.top
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter

        width: panel.pillHovered ? 500 : 90
        height: panel.pillHovered ? 100 : 40
        radius: panel.pillHovered ? 24 : 30
        opacity: 0
        clip: true
        color: "#1e2019"
        border.color: {
            if (panel.mode === "polkit" && polkitView.authError)
                return "#f38ba8"
            if (panel.mode === "notification" && panel.currentNotif?.urgency === NotificationUrgency.Critical)
                return "#f38ba8"
            return Colors.border
        }
        border.width: 1

        Behavior on border.color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on width {
            enabled: !card.morphing && ((panel.mode === "polkit" && !cardHover.hovered) || panel.nonBlockingOpen)
            NumberAnimation {
                duration: panel.mode === "osd" ? 280 : (panel.nonBlockingOpen ? 260 : 150)
                easing.type: panel.mode === "osd" ? Easing.OutBack : (panel.nonBlockingOpen ? Easing.InOutCubic : Easing.OutQuint)
                easing.overshoot: 0.75
            }
        }
        Behavior on height {
            enabled: !card.morphing && (panel.nonBlockingOpen || panel.mode === "control")
            NumberAnimation { duration: 240; easing.type: Easing.InOutCubic }
        }

        state: {
            if (panel.mode === "closed")
                return ""
            if (panel.mode === "polkit")
                return cardHover.hovered ? "polkitHover" : "polkit"
            return panel.mode
        }

        states: [
            State {
                name: "wallpaper"
                PropertyChanges {
                    card.width: card.wallW
                    card.height: card.wallH
                    card.radius: 24
                    card.opacity: 1
                    wallView.opacity: 1
                    wallView.scale: 1.0
                    wallSlide.y: 0
                }
            },
            State {
                name: "theme"
                PropertyChanges {
                    card.width: card.wallW
                    card.height: card.wallH
                    card.radius: 24
                    card.opacity: 1
                    themeView.opacity: 1
                    themeView.scale: 1.0
                    themeSlide.y: 0
                }
            },
            State {
                name: "launcher"
                PropertyChanges {
                    card.width: card.launchW
                    card.height: card.launchH
                    card.radius: 24
                    card.opacity: 1
                    launcherView.opacity: 1
                    launcherView.scale: 1.0
                    launchSlide.y: 0
                }
            },
            State {
                name: "control"
                PropertyChanges {
                    card.width: controlView.cardW
                    card.height: controlView.cardH
                    card.radius: 24
                    card.opacity: 1
                    controlView.opacity: 1
                    controlView.scale: 1.0
                    controlSlide.y: 0
                }
            },
            State {
                name: "polkit"
                PropertyChanges {
                    card.width: polkitView.promptWidth
                    card.height: 40
                    card.radius: 20
                    card.opacity: 1
                    polkitView.opacity: 1
                    polkitView.scale: 1.0
                    polkitSlide.y: 0
                }
            },
            State {
                name: "polkitHover"
                PropertyChanges {
                    card.width: card.polkitHoverW
                    card.height: card.polkitHoverH
                    card.radius: 24
                    card.opacity: 1
                    polkitView.opacity: 1
                    polkitView.scale: 1.0
                    polkitSlide.y: 0
                }
            },
            State {
                name: "notification"
                PropertyChanges {
                    card.width: notifView.cardW
                    card.height: notifView.cardH
                    card.radius: 24
                    card.opacity: 1
                    notifView.opacity: 1
                    notifView.scale: 1.0
                    notifSlide.y: 0
                }
            },
            State {
                name: "mediaToast"
                PropertyChanges {
                    card.width: mediaToastView.cardW
                    card.height: mediaToastView.cardH
                    card.radius: 23
                    card.opacity: 1
                    mediaToastView.opacity: 1
                    mediaToastView.scale: 1.0
                    mediaToastSlide.y: 0
                }
            },
            State {
                name: "osd"
                PropertyChanges {
                    card.width: osdView.cardW
                    card.height: osdView.cardH
                    card.radius: 23
                    card.opacity: 1
                    osdView.opacity: 1
                    osdView.scale: 1.0
                    osdSlide.y: 0
                }
            }
        ]

        transitions: [
            // Closed -> Polkit pill (instant seamless handoff from Pill.qml)
            Transition {
                from: ""
                to: "polkit"
                SequentialAnimation {
                    ScriptAction { script: card.morphing = true }
                    ParallelAnimation {
                        NumberAnimation {
                            target: card
                            properties: "width,height,radius"
                            duration: panel.pillHovered ? 260 : 120
                            easing.type: Easing.InOutCubic
                        }
                        NumberAnimation {
                            target: card
                            property: "opacity"
                            duration: 45
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: polkitView
                            property: "opacity"
                            duration: 160
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: polkitView
                            property: "scale"
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: polkitSlide
                            property: "y"
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                    ScriptAction { script: card.morphing = false }
                }
            },
            // Polkit pill <-> Polkit hovered card
            Transition {
                from: "polkit"
                to: "polkitHover"
                SequentialAnimation {
                    ScriptAction { script: card.morphing = true }
                    NumberAnimation {
                        target: card
                        properties: "width,height,radius"
                        duration: 340
                        easing.type: Easing.InOutCubic
                    }
                    ScriptAction { script: card.morphing = false }
                }
            },
            Transition {
                from: "polkitHover"
                to: "polkit"
                SequentialAnimation {
                    ScriptAction { script: card.morphing = true }
                    NumberAnimation {
                        target: card
                        properties: "width,height,radius"
                        duration: 280
                        easing.type: Easing.InOutCubic
                    }
                    ScriptAction { script: card.morphing = false }
                }
            },
            // Closed -> OSD (zero delay, instant slider + smooth springy pill pop)
            Transition {
                from: ""
                to: "osd"
                SequentialAnimation {
                    ScriptAction { script: card.morphing = true }
                    ParallelAnimation {
                        NumberAnimation {
                            target: card
                            properties: "width,height,radius"
                            duration: 210
                            easing.type: Easing.OutBack
                            easing.overshoot: 0.65
                        }
                        NumberAnimation {
                            target: card
                            property: "opacity"
                            duration: 35
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: osdView
                            property: "opacity"
                            duration: 70
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: osdView
                            property: "scale"
                            duration: 210
                            easing.type: Easing.OutBack
                            easing.overshoot: 0.65
                        }
                        NumberAnimation {
                            target: osdSlide
                            property: "y"
                            duration: 160
                            easing.type: Easing.OutCubic
                        }
                    }
                    ScriptAction { script: card.morphing = false }
                }
            },
            // Closed -> Wallpaper / Launcher / PolkitHover / Notification / MediaToast
            Transition {
                from: ""
                SequentialAnimation {
                    ScriptAction { script: card.morphing = true }
                    ParallelAnimation {
                        NumberAnimation {
                            target: card
                            properties: "width,height,radius"
                            duration: 360
                            easing.type: Easing.InOutCubic
                        }
                        NumberAnimation {
                            target: card
                            property: "opacity"
                            duration: 45
                            easing.type: Easing.OutCubic
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 55 }
                            ParallelAnimation {
                                NumberAnimation {
                                    targets: [wallView, themeView, launcherView, controlView, polkitView, notifView, mediaToastView, osdView]
                                    property: "opacity"
                                    duration: 230
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    targets: [wallView, themeView, launcherView, controlView, polkitView, notifView, mediaToastView, osdView]
                                    property: "scale"
                                    duration: 290
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    targets: [wallSlide, themeSlide, launchSlide, controlSlide, polkitSlide, notifSlide, mediaToastSlide, osdSlide]
                                    property: "y"
                                    duration: 290
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                    ScriptAction { script: card.morphing = false }
                }
            },
            // Wallpaper <-> Theme <-> Launcher direct card morphs
            Transition {
                from: "wallpaper"
                to: "theme"
                ParallelAnimation {
                    NumberAnimation { target: wallView; property: "opacity"; duration: 80; easing.type: Easing.OutCubic }
                    NumberAnimation { target: wallView; property: "scale"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: wallSlide; property: "y"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; properties: "width,height,radius"; duration: 360; easing.type: Easing.InOutCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation { target: themeView; property: "opacity"; duration: 220; easing.type: Easing.OutCubic }
                            NumberAnimation { target: themeView; property: "scale"; duration: 280; easing.type: Easing.OutCubic }
                            NumberAnimation { target: themeSlide; property: "y"; duration: 280; easing.type: Easing.OutCubic }
                        }
                    }
                }
            },
            Transition {
                from: "theme"
                to: "wallpaper"
                ParallelAnimation {
                    NumberAnimation { target: themeView; property: "opacity"; duration: 80; easing.type: Easing.OutCubic }
                    NumberAnimation { target: themeView; property: "scale"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: themeSlide; property: "y"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; properties: "width,height,radius"; duration: 360; easing.type: Easing.InOutCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation { target: wallView; property: "opacity"; duration: 220; easing.type: Easing.OutCubic }
                            NumberAnimation { target: wallView; property: "scale"; duration: 280; easing.type: Easing.OutCubic }
                            NumberAnimation { target: wallSlide; property: "y"; duration: 280; easing.type: Easing.OutCubic }
                        }
                    }
                }
            },
            Transition {
                from: "theme"
                to: "launcher"
                ParallelAnimation {
                    NumberAnimation { target: themeView; property: "opacity"; duration: 80; easing.type: Easing.OutCubic }
                    NumberAnimation { target: themeView; property: "scale"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: themeSlide; property: "y"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; properties: "width,height,radius"; duration: 360; easing.type: Easing.InOutCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation { target: launcherView; property: "opacity"; duration: 220; easing.type: Easing.OutCubic }
                            NumberAnimation { target: launcherView; property: "scale"; duration: 280; easing.type: Easing.OutCubic }
                            NumberAnimation { target: launchSlide; property: "y"; duration: 280; easing.type: Easing.OutCubic }
                        }
                    }
                }
            },
            Transition {
                from: "launcher"
                to: "theme"
                ParallelAnimation {
                    NumberAnimation { target: launcherView; property: "opacity"; duration: 80; easing.type: Easing.OutCubic }
                    NumberAnimation { target: launcherView; property: "scale"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: launchSlide; property: "y"; duration: 100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; properties: "width,height,radius"; duration: 360; easing.type: Easing.InOutCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation { target: themeView; property: "opacity"; duration: 220; easing.type: Easing.OutCubic }
                            NumberAnimation { target: themeView; property: "scale"; duration: 280; easing.type: Easing.OutCubic }
                            NumberAnimation { target: themeSlide; property: "y"; duration: 280; easing.type: Easing.OutCubic }
                        }
                    }
                }
            },
            // Wallpaper -> Launcher (direct card morph)
            Transition {
                from: "wallpaper"
                to: "launcher"
                ParallelAnimation {
                    NumberAnimation {
                        target: wallView
                        property: "opacity"
                        duration: 80
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: wallView
                        property: "scale"
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: wallSlide
                        property: "y"
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: card
                        properties: "width,height,radius"
                        duration: 360
                        easing.type: Easing.InOutCubic
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation {
                                target: launcherView
                                property: "opacity"
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: launcherView
                                property: "scale"
                                duration: 280
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: launchSlide
                                property: "y"
                                duration: 280
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            },
            // Launcher -> Wallpaper (direct card morph)
            Transition {
                from: "launcher"
                to: "wallpaper"
                ParallelAnimation {
                    NumberAnimation {
                        target: launcherView
                        property: "opacity"
                        duration: 80
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: launcherView
                        property: "scale"
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: launchSlide
                        property: "y"
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: card
                        properties: "width,height,radius"
                        duration: 360
                        easing.type: Easing.InOutCubic
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation {
                                target: wallView
                                property: "opacity"
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: wallView
                                property: "scale"
                                duration: 280
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: wallSlide
                                property: "y"
                                duration: 280
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            },
            // Any open mode -> Polkit (direct card morph)
            Transition {
                to: "polkit"
                ParallelAnimation {
                    NumberAnimation {
                        targets: [wallView, themeView, launcherView, controlView]
                        property: "opacity"
                        duration: 80
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        targets: [wallView, themeView, launcherView, controlView]
                        property: "scale"
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        targets: [wallSlide, themeSlide, launchSlide, controlSlide]
                        property: "y"
                        duration: 100
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: card
                        properties: "width,height,radius"
                        duration: 360
                        easing.type: Easing.InOutCubic
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 75 }
                        ParallelAnimation {
                            NumberAnimation {
                                target: polkitView
                                property: "opacity"
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: polkitView
                                property: "scale"
                                duration: 280
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: polkitSlide
                                property: "y"
                                duration: 280
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            },
            // Open -> Closed
            Transition {
                to: ""
                SequentialAnimation {
                    ScriptAction { script: card.morphing = true }
                    ParallelAnimation {
                        NumberAnimation {
                            targets: [wallView, themeView, launcherView, controlView, polkitView, notifView, mediaToastView, osdView]
                            property: "opacity"
                            duration: 70
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            targets: [wallView, themeView, launcherView, controlView, polkitView, notifView, mediaToastView, osdView]
                            property: "scale"
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            targets: [wallSlide, themeSlide, launchSlide, controlSlide, polkitSlide, notifSlide, mediaToastSlide, osdSlide]
                            property: "y"
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 25 }
                            NumberAnimation {
                                target: card
                                properties: "width,height,radius"
                                duration: 260
                                easing.type: Easing.InOutCubic
                            }
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 225 }
                            NumberAnimation {
                                target: card
                                property: "opacity"
                                duration: 60
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                    ScriptAction { script: card.morphing = false }
                }
            }
        ]

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        WallpaperView {
            id: wallView
            active: panel.mode === "wallpaper"
            width: card.wallW
            height: card.wallH
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: wallSlide; y: 10 }
            onRequestClose: panel.mode = "closed"
        }

        ThemeView {
            id: themeView
            active: panel.mode === "theme"
            width: card.wallW
            height: card.wallH
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: themeSlide; y: 10 }
            onRequestClose: panel.mode = "closed"
        }

        LauncherView {
            id: launcherView
            active: panel.mode === "launcher"
            width: card.launchW
            height: card.launchH
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: launchSlide; y: 10 }
            onRequestClose: panel.mode = "closed"
        }

        ControlCenterView {
            id: controlView
            active: panel.mode === "control"
            volumeValue: panel.sinkVol
            volumeMuted: panel.sinkMuted
            micMuted: panel.sourceMuted
            brightnessValue: panel.cachedBrightnessPct > 0 ? (panel.cachedBrightnessPct / 100.0) : 1.0
            dndEnabled: panel.dndEnabled
            width: controlView.cardW
            height: card.height
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: controlSlide; y: 10 }
            onRequestClose: panel.mode = "closed"
            onRequestLock: {
                panel.mode = "closed"
                panel.requestLock()
            }
            onToggleDnd: panel.dndEnabled = !panel.dndEnabled
            onToggleVolumeMute: {
                if (panel.sink?.audio)
                    panel.sink.audio.muted = !panel.sink.audio.muted
            }
            onToggleMicMute: {
                if (panel.source?.audio)
                    panel.source.audio.muted = !panel.source.audio.muted
            }
            onVolumeScrubbed: (v) => {
                if (panel.sink?.audio) {
                    panel.sink.audio.muted = false
                    panel.sink.audio.volume = v
                }
            }
            onBrightnessScrubbed: (v) => {
                const pct = Math.max(5, Math.min(100, Math.round(v * 20) * 5))
                panel.cachedBrightnessPct = pct
                const maxVal = parseInt(maxBrightnessFile.text().trim()) || 19200
                const raw = Math.max(2, Math.min(maxVal, Math.round(Math.pow(pct / 100.0, 4) * maxVal)))
                if (brightnessSetProc.running) {
                    panel.pendingBrightnessRaw = raw
                } else {
                    brightnessSetProc.rawTarget = raw
                    brightnessSetProc.running = true
                }
            }
        }

        PolkitView {
            id: polkitView
            active: panel.mode === "polkit"
            hovered: cardHover.hovered
            flow: polkitAgent.flow
            width: card.width
            height: card.height
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: polkitSlide; y: 0 }
            onRequestClose: panel.mode = "closed"
        }

        NotificationView {
            id: notifView
            active: panel.mode === "notification"
            hovered: cardHover.hovered
            notification: panel.currentNotif
            queueCount: panel.notifQueue.length
            width: card.width
            height: card.height
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: notifSlide; y: 10 }
            onDismissCurrent: panel.dismissCurrentNotif(false)
            onInvokeAction: (action) => {
                if (action)
                    action.invoke()
                panel.dismissCurrentNotif(false)
            }
        }

        MediaToastView {
            id: mediaToastView
            width: card.width
            height: card.height
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: mediaToastSlide; y: 8 }
            onDismissToast: {
                if (panel.mode === "mediaToast")
                    panel.mode = "closed"
            }
        }

        OsdView {
            id: osdView
            width: osdView.cardW
            height: osdView.cardH
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: 0
            visible: opacity > 0
            scale: 0.94
            transform: Translate { id: osdSlide; y: 8 }
            onIconClicked: {
                if (osdView.kind === "volume" && panel.sink?.audio)
                    panel.sink.audio.muted = !panel.sink.audio.muted
                else if (osdView.kind === "mic" && panel.source?.audio)
                    panel.source.audio.muted = !panel.source.audio.muted
            }
            onValueScrubbed: (v) => {
                const stepped = Math.round(v * 20) / 20
                if (osdView.kind === "volume" && panel.sink?.audio) {
                    panel.sink.audio.muted = false
                    panel.sink.audio.volume = stepped
                } else if (osdView.kind === "brightness") {
                    const pct = Math.max(5, Math.min(100, Math.round(stepped * 100)))
                    panel.applyBrightnessPct(pct)
                }
            }
        }
    }
}
