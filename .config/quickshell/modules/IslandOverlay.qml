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

  // "closed" | "wallpaper" | "theme" | "launcher" | "control" | "power" | "powerprofile" | "calendar" | "resources" | "tailscale" | "clipboard" | "keybinds" | "settings" | "notifs" | "switcher" | "todo" | "polkit" | "askpass" | "wifipass" | "notification" | "mediaToast" | "launchToast" | "osd"
  property string mode: "closed"
  property string lastMode: "closed"
  property bool pillHovered: false
  property real pillIdleWidth: 90
  // Live geometry of the pill card (bound from Pill.qml) so the panel morphs
  // from/into exactly the pill state currently on screen.
  property real pillWidth: 90
  property real pillHeight: 40
  property real pillRadius: 30
  // Pointer tracking over the pill area while the overlay is covering it.
  property bool pillZoneHovered: false
  property bool pillCloseHover: false
  property bool pillClosingHold: false
  property bool openedFromHover: false
  readonly property bool pillHoverOverride: panel.open ? panel.pillZoneHovered : panel.pillCloseHover
  readonly property bool pillHidden: panel.open || panel.pillClosingHold
  readonly property real targetPillWidth: (panel.pillHovered || panel.pillCloseHover) ? panel.pillWidth : panel.pillIdleWidth
  readonly property real targetPillHeight: (panel.pillHovered || panel.pillCloseHover) ? panel.pillHeight : 40
  readonly property real targetPillRadius: (panel.pillHovered || panel.pillCloseHover) ? panel.pillRadius : 30
  property bool dndEnabled: false
  property bool caffeineEnabled: false
  property var appIconMap: ({})
  property var appsList: []
  signal requestLock()
  signal requestLogout()
  readonly property bool open: panel.mode !== "closed"
  readonly property bool authOpen: panel.mode === "polkit" || panel.mode === "askpass" || panel.mode === "wifipass"
  readonly property bool modalOpen: panel.mode === "wallpaper" || panel.mode === "theme" || panel.mode === "launcher" || panel.mode === "control" || panel.mode === "power" || panel.mode === "powerprofile" || panel.mode === "calendar" || panel.mode === "resources" || panel.mode === "tailscale" || panel.mode === "clipboard" || panel.mode === "emoji" || panel.mode === "terminal" || panel.mode === "agy" || panel.mode === "keybinds" || panel.mode === "settings" || panel.mode === "notifs" || panel.mode === "switcher" || panel.mode === "todo" || panel.authOpen
  readonly property bool nonBlockingOpen: panel.mode === "notification" || panel.mode === "mediaToast" || panel.mode === "launchToast" || panel.mode === "osd"

  property var currentNotif: null
  property var notifQueue: []
  property var notifHistory: []
  property int notifHistorySeq: 0

  readonly property MprisPlayer activePlayer: {
    const list = Mpris.players.values ?? []
    let fallback = null
    for (let i = 0; i < list.length; i++) {
      const p = list[i]
      if (!p || !p.isPlaying)
        continue
      const db = String(p.dbusName ?? "").toLowerCase()
      if (db.includes("playerctld")) {
        if (!fallback) fallback = p
        continue
      }
      return p
    }
    return fallback
  }
  readonly property MprisPlayer controlPlayer: {
    if (panel.activePlayer)
      return panel.activePlayer
    const list = Mpris.players.values ?? []
    let fallback = null
    for (let i = 0; i < list.length; i++) {
      const p = list[i]
      if (!p || !(p.trackTitle || p.identity))
        continue
      const db = String(p.dbusName ?? "").toLowerCase()
      if (db.includes("playerctld")) {
        if (!fallback) fallback = p
        continue
      }
      return p
    }
    return fallback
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
    if (!panel.visible || !player)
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

  function isBrowserPlayer(player): bool {
    if (!player)
      return false
    const key = [
      String(player.desktopEntry ?? ""),
      String(player.identity ?? ""),
      String(player.dbusName ?? "")
    ].join(" ").toLowerCase()
    return /\b(helium|chromium|chrome|firefox|librewolf|floorp|waterfox|zen|brave|vivaldi|opera|edge|epiphany|arc)\b/.test(key)
  }

  function isPlayerInForeground(player): bool {
    if (!player)
      return false
    const top = Hyprland.activeToplevel
    if (!top)
      return false
    const ipc = top.lastIpcObject ?? ({})

    // 1. Exact PID match when MPRIS bus name carries an instance PID
    //    (e.g. org.mpris.MediaPlayer2.brave.instance42680 or ...instance_1_42680)
    const dbus = String(player.dbusName ?? "").trim().toLowerCase()
    const winPid = Number(ipc["pid"] ?? 0)
    if (winPid > 0 && dbus.length > 0) {
      const pidMatch = dbus.match(/\.instance(\d+)$|\.instance_\d+_(\d+)$/)
      const dbusPid = pidMatch ? Number(pidMatch[1] ?? pidMatch[2] ?? 0) : 0
      if (dbusPid > 0 && dbusPid === winPid)
        return true
    }

    // 2. Normalized app class/id match (handles spaces/hyphens/dots, e.g.
    //    "brave-origin" vs "Brave Origin", "spotify" vs "Spotify", etc.)
    const norm = (s) => String(s ?? "").toLowerCase().replace(/[^a-z0-9]/g, "")
    const winClasses = [
      String(ipc["class"] ?? ""),
      String(ipc["initialClass"] ?? ""),
      String(top.wayland?.appId ?? "")
    ].map(s => s.trim().toLowerCase()).filter(s => s.length > 0)
    const winNorms = winClasses.map(norm).filter(s => s.length >= 3)

    const entry = String(player.desktopEntry ?? "").trim().toLowerCase()
    const bareEntry = entry.replace(/^.*\./, "")
    const ident = String(player.identity ?? "").trim().toLowerCase()
    const dbusSeg = dbus
      .replace(/^org\.mpris\.mediaplayer2\./, "")
      .replace(/\.instance.*$/, "")
    const dbusBare = dbusSeg.replace(/^.*\./, "")

    const appTokens = [entry, bareEntry, ident, dbusSeg, dbusBare]
      .filter(s => s.length > 0 && s !== "playerctld")
    const appNorms = appTokens.map(norm).filter(s => s.length >= 3)

    for (let i = 0; i < winNorms.length; i++) {
      const wn = winNorms[i]
      for (let j = 0; j < appNorms.length; j++) {
        const an = appNorms[j]
        if (wn === an || wn.includes(an) || an.includes(wn))
          return true
      }
    }

    // 3. Fallback: active window title matches the playing track title
    //    (covers PWAs, playerctld proxies, and mismatched DesktopEntry names)
    const winTitle = String(ipc["title"] ?? top.title ?? "").trim().toLowerCase()
    const trackTitle = String(player.trackTitle ?? "").trim().toLowerCase()
    if (trackTitle.length >= 4 && winTitle.length > 0 && winTitle.includes(trackTitle))
      return true

    return false
  }

  function triggerMediaToast(): void {
    if (!panel.activePlayer || panel.liveTrackTitle.length === 0)
    return
    if (panel.liveTrackKey === panel.lastAnnouncedTrackKey)
    return
    panel.lastAnnouncedTrackKey = panel.liveTrackKey
    if (panel.pillHovered || panel.dndEnabled)
    return
    if (panel.isPlayerInForeground(panel.activePlayer))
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

  Process {
    id: iconMapProc
    command: [
      "/bin/sh", "-c",
      "s=\"$HOME/.config/quickshell/scripts/resolve-icons.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/resolve-icons.py\"; python3 \"$s\""
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const parsed = JSON.parse(text)
          if (parsed && typeof parsed === "object")
          panel.appIconMap = parsed
        } catch (e) {}
      }
    }
  }

  function refreshApps(): void {
    if (!appListProc.running)
      appListProc.running = true
    if (!iconMapProc.running)
      iconMapProc.running = true
  }

  Timer {
    id: appsRefreshTimer
    interval: 350
    repeat: false
    onTriggered: panel.refreshApps()
  }

  Process {
    id: appListProc
    command: [
      "/bin/sh", "-c",
      "s=\"$HOME/.config/quickshell/scripts/list-apps.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/list-apps.py\"; python3 \"$s\""
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const parsed = JSON.parse(text)
          if (Array.isArray(parsed))
            panel.appsList = parsed
        } catch (e) {}
      }
    }
  }

  // Watch XDG application directories so newly installed or removed .desktop
  // files refresh the launcher and icon map live without restarting Quickshell.
  Process {
    id: appsWatchProc
    command: [
      "/bin/sh", "-c",
      "dirs=''; for d in \"${XDG_DATA_HOME:-$HOME/.local/share}/applications\" \"$HOME/.local/share/flatpak/exports/share/applications\" /var/lib/flatpak/exports/share/applications /usr/local/share/applications /usr/share/applications; do [ -d \"$d\" ] && dirs=\"$dirs $d\"; done; [ -n \"$dirs\" ] && exec gio monitor $dirs"
    ]
    stdout: SplitParser {
      onRead: () => appsRefreshTimer.restart()
    }
  }

  Process {
    id: clipboardWatchProc
    command: [
      "/bin/sh", "-c",
      "s=\"$HOME/.config/quickshell/scripts/clipboard-capture.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/clipboard-capture.py\"; exec wl-paste --watch python3 \"$s\""
    ]
    stdout: SplitParser {
      onRead: () => {
        if (panel.mode === "clipboard")
          clipboardView.refresh()
      }
    }
  }

  Component.onCompleted: {
    panel.lastAnnouncedTrackKey = panel.liveTrackKey
    panel.refreshApps()
    appsWatchProc.running = true
    clipboardWatchProc.running = true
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
    if (!panel.visible || panel.modalOpen || panel.mode === "notification")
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
    interval: 300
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

  Timer {
    id: launchToastTimer
    interval: 2200
    repeat: false
    onTriggered: {
      if (panel.mode === "launchToast")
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
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: (panel.authOpen || panel.mode === "switcher")
  ? WlrKeyboardFocus.Exclusive
  : ((panel.modalOpen || (panel.mode === "notification" && notifView.replyFocused))
  ? WlrKeyboardFocus.OnDemand
  : WlrKeyboardFocus.None)
  visible: true
  color: "transparent"

  property bool terminalClosingHold: false
  readonly property bool terminalSurfaceActive: panel.mode === "terminal" || panel.mode === "agy" || panel.terminalClosingHold

  Timer {
    id: terminalCloseTimer
    interval: 320
    repeat: false
    onTriggered: panel.terminalClosingHold = false
  }

  BackgroundEffect.blurRegion: Region {
    item: panel.terminalSurfaceActive ? card : emptyBlurMask
  }

  Item {
    id: emptyBlurMask
    width: 0
    height: 0
  }

  onModeChanged: {
    // Keep the hidden pill expanded across the close animation when the cursor
    // is still over its hover area, so the panel collapses back into the big
    // hovered pill instead of shrinking to idle first.
    if (panel.mode === "closed") {
      // Seed from last known hover state while cursorCheckProc confirms the
      // live cursor position within a few ms (no z:10 overlay needed on card).
      if (panel.lastMode === "terminal" || panel.lastMode === "agy") {
        panel.terminalClosingHold = true
        terminalCloseTimer.restart()
      }
      panel.pillCloseHover = panel.pillZoneHovered
      panel.pillClosingHold = true
      pillRevealTimer.restart()
      pillCloseHoverTimer.interval = 120
      pillCloseHoverTimer.restart()
      if (!cursorCheckProc.running)
        cursorCheckProc.running = true
    } else {
      terminalCloseTimer.stop()
      panel.terminalClosingHold = false
      if (panel.lastMode === "closed") {
        panel.openedFromHover = panel.pillHovered || panel.pillCloseHover
        panel.pillZoneHovered = panel.openedFromHover
      }
      pillCloseHoverTimer.stop()
      pillRevealTimer.stop()
      panel.pillClosingHold = false
      // Keep pillCloseHover until the open transition captures the expanded
      // pill geometry; while open, pillHoverOverride reads pillZoneHovered,
      // and closing re-verifies cursor position via cursorCheckProc.
    }

    if (panel.lastMode === "polkit" && panel.mode !== "polkit"
    && polkitAgent.flow && !polkitAgent.flow.isCompleted) {
      polkitAgent.flow.cancelAuthenticationRequest()
    } else if (panel.lastMode === "askpass" && panel.mode !== "askpass") {
      polkitView.cancelAskpass()
    } else if (panel.lastMode === "wifipass" && panel.mode !== "wifipass") {
      polkitView.cancelWifi()
    }
    panel.lastMode = panel.mode

    if (panel.mode === "wallpaper") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      resetTimer.stop()
      wallView.schedulePreview()
      Qt.callLater(() => wallView.focusList())
    } else if (panel.mode === "theme") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => themeView.focusList())
    } else if (panel.mode === "launcher") {
      launchToastTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      panel.refreshApps()
      launcherView.resetIndex()
      Qt.callLater(() => launcherView.focusSearch())
    } else if (panel.mode === "control") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      if (panel.cachedBrightnessPct < 0)
      panel.refreshBrightnessCache()
      Qt.callLater(() => controlView.focusDefault())
    } else if (panel.mode === "power") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      powerView.resetSelection()
      Qt.callLater(() => powerView.focusDefault())
    } else if (panel.mode === "powerprofile") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      powerProfileView.syncToCurrent()
      Qt.callLater(() => powerProfileView.focusDefault())
    } else if (panel.mode === "calendar") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      calendarView.resetToToday()
      Qt.callLater(() => calendarView.focusDefault())
    } else if (panel.mode === "resources") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => resourceView.focusDefault())
    } else if (panel.mode === "tailscale") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => tailscaleView.focusDefault())
    } else if (panel.mode === "clipboard") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => clipboardView.focusDefault())
    } else if (panel.mode === "emoji") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => emojiView.focusDefault())
    } else if (panel.mode === "terminal") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => terminalView.focusDefault())
    } else if (panel.mode === "agy") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => agyView.focusDefault())
    } else if (panel.mode === "keybinds") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => keybindsView.focusDefault())
    } else if (panel.mode === "settings") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => settingsView.focusDefault())
    } else if (panel.mode === "switcher") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => switcherView.focusDefault())
    } else if (panel.mode === "notifs") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => notifsPanelView.focusDefault())
    } else if (panel.mode === "todo") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => todoView.focusDefault())
    } else if (panel.authOpen) {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      Qt.callLater(() => polkitView.focusInput())
    } else if (panel.mode === "notification") {
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      panel.restartExpireTimer()
    } else if (panel.mode === "mediaToast") {
      notifExpireTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      mediaToastTimer.restart()
    } else if (panel.mode === "launchToast") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.restart()
      launchToastTimer.restart()
    } else if (panel.mode === "osd") {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      wallView.cancelPreview()
      resetTimer.stop()
      osdTimer.restart()
    } else {
      notifExpireTimer.stop()
      mediaToastTimer.stop()
      launchToastTimer.stop()
      osdTimer.stop()
      wallView.cancelPreview()
      resetTimer.restart()
      if (panel.notifQueue.length > 0 && !polkitAgent.isActive && !panel.authOpen)
      Qt.callLater(() => panel.showNextNotification())
    }
  }

  function restartExpireTimer(): void {
    notifExpireTimer.stop()
    if (!panel.currentNotif)
    return
    if (panel.currentNotif.urgency === NotificationUrgency.Critical)
    return
    if (notifView.replyFocused)
    return
    const t = panel.currentNotif.expireTimeout
    notifExpireTimer.interval = (t > 0) ? Math.min(Math.max(t, 2500), 10000) : 4500
    notifExpireTimer.restart()
  }

  property double lastNotifPingMs: 0
  readonly property string notifPingSound: "/usr/share/sounds/freedesktop/stereo/message.oga"

  function isNotificationFromFocusedWindow(notif, entry): bool {
    const hints = notif?.hints ?? ({})
    // Built-in Quickshell terminal pill focus check
    const isBuiltinTerm = (String(entry.desktopEntry ?? "").toLowerCase() === "qs-terminal")
      || Number(hints["qs-builtin-term"] ?? 0) === 1
    if (isBuiltinTerm)
      return panel.mode === "terminal"

    const top = Hyprland.activeToplevel
    if (!top)
      return false
    const ipc = top.lastIpcObject ?? ({})

    // 1. Exact PID match when provided (authoritative so two windows of the
    //    same app — e.g. two Kitty instances — don't suppress each other)
    const winPid = Number(ipc["pid"] ?? 0)
    const senderPid = Number(entry.senderPid ?? 0)
    if (winPid > 0 && senderPid > 0)
      return senderPid === winPid

    // 2. Normalized class / desktop-entry / app-name match
    const norm = (s) => String(s ?? "").toLowerCase().replace(/[^a-z0-9]/g, "")
    const ignored = new Set(["notifysend", "system", "notification", "test", "shell", "quickshell"])
    const winNorms = [
      String(ipc["class"] ?? ""),
      String(ipc["initialClass"] ?? ""),
      String(top.wayland?.appId ?? "")
    ].map(norm).filter(s => s.length >= 3)
    if (winNorms.length === 0)
      return false

    const de = String(entry.desktopEntry ?? "")
    const appNorms = [
      de,
      de.replace(/^.*\./, ""),
      String(entry.appName ?? "")
    ].map(norm).filter(s => s.length >= 3 && !ignored.has(s))

    for (let i = 0; i < winNorms.length; i++) {
      const wn = winNorms[i]
      for (let j = 0; j < appNorms.length; j++) {
        const an = appNorms[j]
        if (wn === an || wn.includes(an) || an.includes(wn))
          return true
      }
    }
    return false
  }

  function isAudioMediaNotification(notif, entry): bool {
    const hints = notif?.hints ?? ({})
    const cat = String(hints["category"] ?? "").toLowerCase()
    if (/(^|[.,\s])(x-)?(media|playback|music|audio)(\b|$)/.test(cat))
      return true

    const app = (String(entry.appName ?? "") + " " + String(entry.desktopEntry ?? "")).toLowerCase()
    if (/\b(spotify|mpv|vlc|playerctl|playerctld|rhythmbox|audacious|clementine|strawberry|amberol|elisa|celluloid|mpris|cmus|ncmpcpp|gapless)\b/.test(app))
      return true

    const sum = String(entry.summary ?? "").trim().toLowerCase()
    const body = String(entry.body ?? "").trim().toLowerCase()
    if (/^(now playing|playing|paused|resumed|stopped)\b/.test(sum) || /\bnow playing\b/.test(body))
      return true

    const curTitle = panel.liveTrackTitle.toLowerCase()
    if (curTitle.length >= 3 && (sum === curTitle || sum.includes(curTitle) || body.includes(curTitle)))
      return true

    return false
  }

  function playNotifPing(notif, entry): void {
    const hints = notif?.hints ?? ({})
    const sup = hints["suppress-sound"]
    if (sup === true || sup === 1 || String(sup).toLowerCase() === "true")
      return
    if (panel.isAudioMediaNotification(notif, entry))
      return
    if (panel.sinkMuted || panel.sinkVol <= 0.01)
      return
    const now = Date.now()
    if (now - panel.lastNotifPingMs < 600)
      return
    panel.lastNotifPingMs = now

    // Target an effective 0.35 linear amplitude (compensating PipeWire's cubic
    // sink scaling: actual gain = sinkVol^3) using unclipped float32 PCM so it
    // stays the same loudness regardless of system volume without changing it.
    const targetAmp = 0.35
    const sinkAmp = Math.max(0.002, Math.pow(panel.sinkVol, 3))
    const gain = Math.min(40.0, targetAmp / sinkAmp)
    Quickshell.execDetached([
      "/bin/sh", "-c",
      "ffmpeg -v error -i \"$1\" -af \"volume=$2\" -c:a pcm_f32le -f wav - | pw-play --volume 1.0 -",
      "qs-notif-ping", panel.notifPingSound, gain.toFixed(3)
    ])
  }

  function enqueueNotification(notif): void {
    if (!notif)
    return
    // Record plain snapshot in history (even if DND suppresses the toast)
    const hints = notif.hints ?? ({})
    panel.notifHistorySeq++
    const entry = {
      id: panel.notifHistorySeq,
      appName: String(notif.appName ?? ""),
      appIcon: String(notif.appIcon ?? ""),
      summary: notifView.cleanText(notif.summary),
      body: notifView.cleanText(notif.body),
      imgSource: String(notif.image ?? ""),
      critical: notif.urgency === NotificationUrgency.Critical,
      ts: Date.now(),
      mediaViewer: String(hints["qs-media-viewer"] ?? "").trim(),
      mediaPath: String(hints["qs-media-path"] ?? "").trim(),
      desktopEntry: String(notif.desktopEntry ?? hints["desktop-entry"] ?? ""),
      senderPid: Number(hints["sender-pid"] ?? hints["pid"] ?? 0)
    }

    // Never notify (toast, ping, or clutter history) when the sending app is currently focused
    if (panel.isNotificationFromFocusedWindow(notif, entry)) {
      notif.expire()
      return
    }

    const hist = [entry].concat(panel.notifHistory)
    if (hist.length > 80) hist.length = 80
    panel.notifHistory = hist

    if (panel.dndEnabled && notif.urgency !== NotificationUrgency.Critical) {
      notif.expire()
      return
    }
    panel.playNotifPing(notif, entry)
    notif.closed.connect(() => panel.handleNotifClosed(notif))
    if (panel.mode === "closed" || panel.mode === "mediaToast" || panel.mode === "launchToast" || panel.mode === "osd") {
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
    interval: 340
    onTriggered: {
      if (panel.mode !== "launcher")
      launcherView.clearQuery()
      if (panel.mode !== "control")
      controlView.reset()
      if (panel.mode !== "tailscale")
      tailscaleView.reset()
      if (panel.mode !== "clipboard")
      clipboardView.reset()
      if (panel.mode !== "emoji")
      emojiView.reset()
      if (panel.mode !== "keybinds")
      keybindsView.reset()
      if (panel.mode !== "settings")
      settingsView.reset()
      if (panel.mode !== "notifs")
      notifsPanelView.reset()
      if (panel.mode !== "switcher")
      switcherView.reset()
    }
  }

  onPillHoveredChanged: {
    if (panel.pillHovered && panel.pillCloseHover) {
      pillCloseHoverTimer.stop()
      panel.pillCloseHover = false
    }
  }

  Process {
    id: cursorCheckProc
    command: ["hyprctl", "cursorpos", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (panel.mode !== "closed")
          return
        if (panel.pillHovered) {
          pillCloseHoverTimer.stop()
          panel.pillCloseHover = false
          return
        }
        try {
          const pos = JSON.parse(text)
          const mon = Hyprland.monitorFor(panel.screen)
          const monX = mon?.x ?? 0
          const monY = mon?.y ?? 0
          const monW = panel.width > 0 ? panel.width : (panel.screen?.width ?? 1920)
          const left = monX + (monW - 500) / 2
          const right = left + 500
          const top = monY
          const bottom = top + 112
          if (pos.x >= left && pos.x <= right && pos.y >= top && pos.y <= bottom) {
            panel.pillCloseHover = true
            pillCloseHoverTimer.interval = 90
            pillCloseHoverTimer.restart()
          } else {
            panel.pillCloseHover = false
            panel.pillZoneHovered = false
          }
        } catch (e) {
          panel.pillCloseHover = false
        }
      }
    }
  }

  Timer {
    id: pillCloseHoverTimer
    interval: 320
    repeat: false
    onTriggered: {
      if (!panel.pillCloseHover || panel.mode !== "closed")
        return
      if (panel.pillHovered) {
        panel.pillCloseHover = false
        return
      }
      if (!cursorCheckProc.running)
        cursorCheckProc.running = true
    }
  }

  Timer {
    id: pillRevealTimer
    interval: 225
    repeat: false
    onTriggered: panel.pillClosingHold = false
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
      polkitView.cancelAskpass()
      polkitView.reset()
      panel.mode = "polkit"
      Qt.callLater(() => polkitView.focusInput())
    }

    onIsActiveChanged: {
      if (!isActive && panel.mode === "polkit")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "askpass"
    function prompt(promptText: string, fifoPath: string, retry: string): void {
      if (panel.mode === "polkit") {
        Quickshell.execDetached([
          "/bin/sh", "-c",
          "printf 'CANCEL\\n' > \"$1\" 2>/dev/null || true",
          "qs-askpass-cancel", fifoPath
        ])
        return
      }
      polkitView.startAskpass(promptText, fifoPath, retry === "1")
      panel.mode = "askpass"
      Qt.callLater(() => polkitView.focusInput())
    }
    function cancel(fifoPath: string): void {
      if (panel.mode === "askpass" && polkitView.askpassFifo === fifoPath) {
        polkitView.askpassFifo = ""
        polkitView.askpassMode = false
        panel.mode = "closed"
      }
    }
  }

  IpcHandler {
    target: "sudofp"
    function start(fifoPath: string): void {
      if (panel.mode === "polkit")
        return
      polkitView.startFpWait(fifoPath)
      panel.mode = "askpass"
      Qt.callLater(() => polkitView.focusInput())
    }
    function error(): void {
      if (panel.mode === "askpass" && polkitView.fpWaitMode)
        polkitView.handleFpError()
    }
    function stop(): void {
      if (panel.mode === "askpass" && polkitView.fpWaitMode) {
        polkitView.stopFpWait()
        panel.mode = "closed"
      }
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
    enabled: panel.authOpen
  }

  IdleInhibitor {
    window: panel
    enabled: panel.caffeineEnabled
  }

  HyprlandFocusGrab {
    active: panel.modalOpen && panel.mode !== "switcher"
    windows: [ panel ]
    onCleared: {
      if (panel.authOpen)
      Qt.callLater(() => polkitView.focusInput())
      else if (panel.modalOpen && panel.mode !== "switcher")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "wallpaper"
    function toggle(): void {
      if (panel.authOpen)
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
      if (panel.authOpen)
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
      if (panel.authOpen)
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
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "control" ? "closed" : "control")
    }
    function close(): void {
      if (panel.mode === "control")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "power"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "power" ? "closed" : "power")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "power"
    }
    function close(): void {
      if (panel.mode === "power")
      panel.mode = "closed"
    }
  }

  function toggleControl(): void {
    if (panel.authOpen)
    return
    panel.mode = (panel.mode === "control" ? "closed" : "control")
  }

  function toggleCalendar(): void {
    if (panel.authOpen)
    return
    panel.mode = (panel.mode === "calendar" ? "closed" : "calendar")
  }

  property bool nightLightEnabled: false
  property bool recordingActive: gsrProc.running
  property int recordElapsedSec: 0
  property bool recordDesktopAudio: true
  property bool recordMicAudio: false

  Timer {
    id: recordElapsedTimer
    interval: 1000
    repeat: true
    running: panel.recordingActive
    onTriggered: panel.recordElapsedSec += 1
  }

  Process {
    id: nightLightProc
  }

  Process {
    id: gsrProc
    onExited: (exitCode, exitStatus) => {
      panel.recordElapsedSec = 0
      if (exitCode !== 0 && exitCode !== 130 && exitCode !== 143) {
        gsrErrNotifyProc.running = false
        gsrErrNotifyProc.running = true
      }
    }
  }

  Process {
    id: gsrErrNotifyProc
    command: [
      "/bin/sh", "-c",
      "log=\"${XDG_RUNTIME_DIR:-/tmp}/qs-gsr.log\"; msg=$(tail -n 1 \"$log\" 2>/dev/null || echo 'Recording stopped unexpectedly'); command -v notify-send >/dev/null && notify-send -a 'Screen Record' -t 5000 'Recording failed' \"$msg\" || true"
    ]
  }

  Process {
    id: gsrStopProc
  }

  function toggleNightLight(): void {
    panel.nightLightEnabled = !panel.nightLightEnabled
    const targetCmd = panel.nightLightEnabled
    ? "hyprctl hyprsunset temperature 4000"
    : "hyprctl hyprsunset identity"
    nightLightProc.command = [
      "/bin/sh", "-c",
      "pgrep -x hyprsunset >/dev/null || { hyprsunset >/dev/null 2>&1 & sleep 0.3; }; " + targetCmd
    ]
    nightLightProc.running = false
    nightLightProc.running = true
  }

  property string pendingRecMode: "full"
  property string pendingRecWinAddr: ""

  Timer {
    id: recordDelay
    interval: 340
    repeat: false
    onTriggered: panel.runRecording(panel.recordDesktopAudio, panel.recordMicAudio, panel.pendingRecMode, panel.pendingRecWinAddr)
  }

  function startRecording(desktopAudio: bool, micAudio: bool, recMode: string, windowAddr: string): void {
    panel.recordDesktopAudio = desktopAudio
    panel.recordMicAudio = micAudio
    if (gsrProc.running)
    return
    panel.pendingRecMode = (recMode === "region" || recMode === "window") ? recMode : "full"
    panel.pendingRecWinAddr = windowAddr || ""
    panel.recordElapsedSec = 0
    if (panel.mode !== "closed") {
      panel.mode = "closed"
      recordDelay.restart()
    } else {
      panel.runRecording(desktopAudio, micAudio, panel.pendingRecMode, panel.pendingRecWinAddr)
    }
  }

  function runRecording(desktopAudio: bool, micAudio: bool, recMode: string, windowAddr: string): void {
    if (gsrProc.running)
    return
    panel.recordElapsedSec = 0
    gsrProc.command = [
      "/bin/sh", "-c",
      "s=\"$HOME/.config/quickshell/scripts/record.sh\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/record.sh\"; exec \"$s\" start \"$1\" \"$2\" \"$3\" \"$4\"",
      "qs-rec-start",
      desktopAudio ? "1" : "0",
      micAudio ? "1" : "0",
      recMode,
      windowAddr
    ]
    gsrProc.running = true
  }

  function stopRecording(): void {
    if (panel.mode === "control")
    panel.mode = "closed"
    gsrStopProc.command = [
      "/bin/sh", "-c",
      "s=\"$HOME/.config/quickshell/scripts/record.sh\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/record.sh\"; exec \"$s\" stop"
    ]
    gsrStopProc.running = false
    gsrStopProc.running = true
  }

  property string pendingScreenshotMode: "region"
  property bool screenshotSelecting: false
  property bool pendingFullAfterCancel: false

  Process {
    id: screenshotProc
    onExited: {
      shotPickerTimer.stop()
      panel.screenshotSelecting = false
      if (panel.pendingFullAfterCancel) {
        panel.pendingFullAfterCancel = false
        fullShotDelay.restart()
      }
    }
  }

  Process {
    id: shotCancelProc
    command: ["pkill", "-x", "slurp"]
  }

  Timer {
    id: shotPickerTimer
    interval: 100
    repeat: false
    onTriggered: {
      if (screenshotProc.running && !panel.pendingFullAfterCancel)
        panel.screenshotSelecting = true
    }
  }

  Timer {
    id: fullShotDelay
    interval: 180
    repeat: false
    onTriggered: panel.runScreenshot("full")
  }

  Timer {
    id: screenshotDelay
    interval: 340
    repeat: false
    onTriggered: panel.runScreenshot(panel.pendingScreenshotMode)
  }

  function takeScreenshot(mode: string): void {
    panel.pendingScreenshotMode = (mode === "full") ? "full" : "region"
    if (panel.mode !== "closed") {
      panel.mode = "closed"
      screenshotDelay.restart()
    } else {
      panel.runScreenshot(panel.pendingScreenshotMode)
    }
  }

  function takeFullFromPicker(): void {
    panel.pendingFullAfterCancel = true
    panel.screenshotSelecting = false
    shotPickerTimer.stop()
    if (screenshotProc.running) {
      shotCancelProc.running = false
      shotCancelProc.running = true
    } else {
      panel.pendingFullAfterCancel = false
      fullShotDelay.restart()
    }
  }

  function runScreenshot(mode: string): void {
    shotPickerTimer.stop()
    panel.screenshotSelecting = false
    if (mode !== "region")
      panel.pendingFullAfterCancel = false
    screenshotProc.command = [
      "/bin/sh", "-c",
      "s=\"$HOME/.config/quickshell/scripts/screenshot.sh\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/screenshot.sh\"; exec \"$s\" \"$1\"",
      "qs-screenshot",
      mode
    ]
    screenshotProc.running = false
    screenshotProc.running = true
    if (mode === "region")
      shotPickerTimer.restart()
  }

  IpcHandler {
    target: "screenshot"
    function region(): void {
      panel.takeScreenshot("region")
    }
    function full(): void {
      panel.takeScreenshot("full")
    }
  }

  IpcHandler {
    target: "powerprofile"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "powerprofile" ? "closed" : "powerprofile")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "powerprofile"
    }
    function close(): void {
      if (panel.mode === "powerprofile")
      panel.mode = "closed"
    }
    function cycle(): void {
      powerProfileView.cycleNext()
    }
  }

  IpcHandler {
    target: "notifications"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "notifs" ? "closed" : "notifs")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "notifs"
    }
    function close(): void {
      if (panel.mode === "notifs")
      panel.mode = "closed"
    }
    function clear(): void {
      panel.notifHistory = []
    }
  }

  IpcHandler {
    target: "switcher"
    function next(): void {
      if (panel.authOpen)
      return
      switcherView.openAndStep(1, "workspace")
    }
    function prev(): void {
      if (panel.authOpen)
      return
      switcherView.openAndStep(-1, "workspace")
    }
    function nextAll(): void {
      if (panel.authOpen)
      return
      switcherView.openAndStep(1, "all")
    }
    function prevAll(): void {
      if (panel.authOpen)
      return
      switcherView.openAndStep(-1, "all")
    }
    function commit(): void {
      switcherView.commit()
    }
    function cancel(): void {
      switcherView.cancel()
    }
  }

  IpcHandler {
    target: "settings"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "settings" ? "closed" : "settings")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "settings"
    }
    function close(): void {
      if (panel.mode === "settings")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "keybinds"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "keybinds" ? "closed" : "keybinds")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "keybinds"
    }
    function close(): void {
      if (panel.mode === "keybinds")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "todo"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "todo" ? "closed" : "todo")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "todo"
    }
    function close(): void {
      if (panel.mode === "todo")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "clipboard"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "clipboard" ? "closed" : "clipboard")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "clipboard"
    }
    function close(): void {
      if (panel.mode === "clipboard")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "emoji"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "emoji" ? "closed" : "emoji")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "emoji"
    }
    function close(): void {
      if (panel.mode === "emoji")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "terminal"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "terminal" ? "closed" : "terminal")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "terminal"
    }
    function close(): void {
      if (panel.mode === "terminal")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "agy"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "agy" ? "closed" : "agy")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "agy"
    }
    function close(): void {
      if (panel.mode === "agy")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "tailscale"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "tailscale" ? "closed" : "tailscale")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "tailscale"
    }
    function close(): void {
      if (panel.mode === "tailscale")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "resources"
    function toggle(): void {
      if (panel.authOpen)
      return
      panel.mode = (panel.mode === "resources" ? "closed" : "resources")
    }
    function open(): void {
      if (panel.authOpen)
      return
      panel.mode = "resources"
    }
    function close(): void {
      if (panel.mode === "resources")
      panel.mode = "closed"
    }
  }

  IpcHandler {
    target: "calendar"
    function toggle(): void {
      panel.toggleCalendar()
    }
    function open(): void {
      if (!panel.authOpen)
      panel.mode = "calendar"
    }
    function close(): void {
      if (panel.mode === "calendar")
      panel.mode = "closed"
    }
  }

  // Full-screen backdrop: click outside closes wallpaper/launcher (only Esc cancels auth)
  MouseArea {
    id: backdrop
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: panel.open
    onPositionChanged: (mouse) => {
      const left = (backdrop.width - 500) / 2
      const right = left + 500
      panel.pillZoneHovered = mouse.x >= left && mouse.x <= right && mouse.y >= 0 && mouse.y <= 112
    }
    onClicked: (mouse) => {
      if (panel.authOpen) {
        polkitView.focusInput()
        return
      }
      const left = (backdrop.width - 500) / 2
      const right = left + 500
      const inPillZone = mouse.x >= left && mouse.x <= right && mouse.y >= 0 && mouse.y <= 112
      panel.pillZoneHovered = inPillZone
      panel.pillCloseHover = inPillZone
      panel.mode = "closed"
    }
    onWheel: (wheel) => {
      if (panel.mode === "wallpaper")
      wallView.handleWheel(wheel)
      else if (panel.mode === "theme")
      themeView.handleWheel(wheel)
      else if (panel.mode === "calendar")
      calendarView.handleWheel(wheel)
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
      id: launchHBehavior
      NumberAnimation {
        duration: launchHBehavior.targetValue < card.launchH ? 320 : 200
        easing.type: Easing.InOutCubic
      }
    }
    // Animate dynamic per-view dimensions on proxy properties instead of
    // placing Behavior directly on card.width/height, which breaks Qt 6
    // State/PropertyChanges restoration of the pill bindings after the first open.
    property real controlW: controlView.cardW
    Behavior on controlW {
      enabled: !card.morphing && panel.mode === "control"
      NumberAnimation { duration: 260; easing.type: Easing.InOutCubic }
    }
    property real controlH: controlView.cardH
    Behavior on controlH {
      enabled: !card.morphing && panel.mode === "control"
      NumberAnimation { duration: 240; easing.type: Easing.InOutCubic }
    }
    property real tailscaleH: tailscaleView.cardH
    Behavior on tailscaleH {
      enabled: !card.morphing && panel.mode === "tailscale"
      NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    property real clipboardH: clipboardView.cardH
    Behavior on clipboardH {
      enabled: !card.morphing && panel.mode === "clipboard"
      NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    property real keybindsH: keybindsView.cardH
    Behavior on keybindsH {
      enabled: !card.morphing && panel.mode === "keybinds"
      NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    property real settingsH: settingsView.cardH
    Behavior on settingsH {
      enabled: !card.morphing && panel.mode === "settings"
      NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    property real switcherW: switcherView.cardW
    Behavior on switcherW {
      enabled: !card.morphing && panel.mode === "switcher"
      NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }
    property real notifsH: notifsPanelView.cardH
    Behavior on notifsH {
      enabled: !card.morphing && panel.mode === "notifs"
      NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    property real todoH: todoView.cardH
    Behavior on todoH {
      enabled: !card.morphing && panel.mode === "todo"
      NumberAnimation { duration: 240; easing.type: Easing.InOutCubic }
    }
    property real polkitW: polkitView.promptWidth
    Behavior on polkitW {
      enabled: !card.morphing && panel.authOpen
      NumberAnimation {
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.25, 0.80, 0.30, 1.0, 1.0, 1.0]
      }
    }
    property real notifW: notifView.cardW
    Behavior on notifW {
      enabled: !card.morphing && panel.mode === "notification"
      NumberAnimation { duration: 260; easing.type: Easing.InOutCubic }
    }
    property real notifH: notifView.cardH
    Behavior on notifH {
      enabled: !card.morphing && panel.mode === "notification"
      NumberAnimation { duration: 240; easing.type: Easing.InOutCubic }
    }
    property real mediaToastW: mediaToastView.cardW
    Behavior on mediaToastW {
      enabled: !card.morphing && panel.mode === "mediaToast"
      NumberAnimation { duration: 260; easing.type: Easing.InOutCubic }
    }
    property real launchToastW: launchToastView.cardW
    Behavior on launchToastW {
      enabled: !card.morphing && panel.mode === "launchToast"
      NumberAnimation { duration: 260; easing.type: Easing.InOutCubic }
    }
    property real osdW: osdView.cardW
    Behavior on osdW {
      enabled: !card.morphing && panel.mode === "osd"
      NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.75 }
    }
    property bool morphing: false

    HoverHandler {
      id: cardHover
      enabled: panel.nonBlockingOpen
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
        } else if (panel.mode === "launchToast") {
          if (hovered)
          launchToastTimer.stop()
          else
          launchToastTimer.restart()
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

    width: panel.targetPillWidth
    height: panel.authOpen ? 40 : panel.targetPillHeight
    radius: panel.targetPillRadius
    opacity: 0
    clip: true
    color: panel.terminalSurfaceActive
      ? Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.35)
      : "#1e2019"
    Behavior on color { ColorAnimation { duration: 220; easing.type: Easing.InOutCubic } }
    border.color: {
      if (panel.authOpen && polkitView.authError)
      return "#f38ba8"
      if (panel.mode === "notification" && panel.currentNotif?.urgency === NotificationUrgency.Critical)
      return "#f38ba8"
      return Colors.border
    }
    border.width: 1

    Behavior on border.color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

    state: {
    if (panel.mode === "closed")
        return ""
    if (panel.mode === "wifipass")
        return "wifipass"
    if (panel.authOpen)
        return "polkit"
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
          card.width: themeView.implicitWidth
          card.height: themeView.implicitHeight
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
          card.width: card.controlW
          card.height: card.controlH
          card.radius: 24
          card.opacity: 1
          controlView.opacity: 1
          controlView.scale: 1.0
          controlSlide.y: 0
        }
      },
      State {
        name: "power"
        PropertyChanges {
          card.width: powerView.cardW
          card.height: powerView.cardH
          card.radius: 24
          card.opacity: 1
          powerView.opacity: 1
          powerView.scale: 1.0
          powerSlide.y: 0
        }
      },
      State {
        name: "powerprofile"
        PropertyChanges {
          card.width: powerProfileView.cardW
          card.height: powerProfileView.cardH
          card.radius: 24
          card.opacity: 1
          powerProfileView.opacity: 1
          powerProfileView.scale: 1.0
          powerProfileSlide.y: 0
        }
      },
      State {
        name: "calendar"
        PropertyChanges {
          card.width: calendarView.cardW
          card.height: calendarView.cardH
          card.radius: 24
          card.opacity: 1
          calendarView.opacity: 1
          calendarView.scale: 1.0
          calendarSlide.y: 0
        }
      },
      State {
        name: "resources"
        PropertyChanges {
          card.width: resourceView.cardW
          card.height: resourceView.cardH
          card.radius: 24
          card.opacity: 1
          resourceView.opacity: 1
          resourceView.scale: 1.0
          resourceSlide.y: 0
        }
      },
      State {
        name: "tailscale"
        PropertyChanges {
          card.width: tailscaleView.cardW
          card.height: card.tailscaleH
          card.radius: 24
          card.opacity: 1
          tailscaleView.opacity: 1
          tailscaleView.scale: 1.0
          tailscaleSlide.y: 0
        }
      },
      State {
        name: "clipboard"
        PropertyChanges {
          card.width: clipboardView.cardW
          card.height: card.clipboardH
          card.radius: 24
          card.opacity: 1
          clipboardView.opacity: 1
          clipboardView.scale: 1.0
          clipboardSlide.y: 0
        }
      },
      State {
        name: "emoji"
        PropertyChanges {
          card.width: emojiView.cardW
          card.height: emojiView.cardH
          card.radius: 24
          card.opacity: 1
          emojiView.opacity: 1
          emojiView.scale: 1.0
          emojiSlide.y: 0
        }
      },
      State {
        name: "terminal"
        PropertyChanges {
          card.width: terminalView.cardW
          card.height: terminalView.cardH
          card.radius: 24
          card.opacity: 1
          terminalView.opacity: 1
          terminalView.scale: 1.0
          terminalSlide.y: 0
        }
      },
      State {
        name: "agy"
        PropertyChanges {
          card.width: agyView.cardW
          card.height: agyView.cardH
          card.radius: 24
          card.opacity: 1
          agyView.opacity: 1
          agyView.scale: 1.0
          agySlide.y: 0
        }
      },
      State {
        name: "keybinds"
        PropertyChanges {
          card.width: keybindsView.cardW
          card.height: card.keybindsH
          card.radius: 24
          card.opacity: 1
          keybindsView.opacity: 1
          keybindsView.scale: 1.0
          keybindsSlide.y: 0
        }
      },
      State {
        name: "settings"
        PropertyChanges {
          card.width: settingsView.cardW
          card.height: card.settingsH
          card.radius: 24
          card.opacity: 1
          settingsView.opacity: 1
          settingsView.scale: 1.0
          settingsSlide.y: 0
        }
      },
      State {
        name: "switcher"
        PropertyChanges {
          card.width: card.switcherW
          card.height: switcherView.cardH
          card.radius: 24
          card.opacity: 1
          switcherView.opacity: 1
          switcherView.scale: 1.0
          switcherSlide.y: 0
        }
      },
      State {
        name: "notifs"
        PropertyChanges {
          card.width: notifsPanelView.cardW
          card.height: card.notifsH
          card.radius: 24
          card.opacity: 1
          notifsPanelView.opacity: 1
          notifsPanelView.scale: 1.0
          notifsSlide.y: 0
        }
      },
      State {
        name: "todo"
        PropertyChanges {
          card.width: todoView.cardW
          card.height: card.todoH
          card.radius: 24
          card.opacity: 1
          todoView.opacity: 1
          todoView.scale: 1.0
          todoSlide.y: 0
        }
      },
      State {
        name: "polkit"
        PropertyChanges {
          card.width: card.polkitW
          card.height: 40
          card.radius: 20
          card.opacity: 1
          polkitView.opacity: 1
          polkitView.scale: 1.0
          polkitSlide.y: 0
        }
      },
      State {
        name: "wifipass"
        PropertyChanges {
          card.width: card.polkitW
          card.height: 40
          card.radius: 20
          card.opacity: 1
          polkitView.opacity: 1
          polkitView.scale: 1.0
          polkitSlide.y: 0
        }
      },
      State {
        name: "notification"
        PropertyChanges {
          card.width: card.notifW
          card.height: card.notifH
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
          card.width: card.mediaToastW
          card.height: mediaToastView.cardH
          card.radius: 23
          card.opacity: 1
          mediaToastView.opacity: 1
          mediaToastView.scale: 1.0
          mediaToastSlide.y: 0
        }
      },
      State {
        name: "launchToast"
        PropertyChanges {
          card.width: card.launchToastW
          card.height: launchToastView.cardH
          card.radius: 23
          card.opacity: 1
          launchToastView.opacity: 1
          launchToastView.scale: 1.0
          launchToastSlide.y: 0
        }
      },
      State {
        name: "osd"
        PropertyChanges {
          card.width: card.osdW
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
              duration: panel.openedFromHover ? 220 : 120
              easing.type: Easing.InOutCubic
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
              duration: panel.openedFromHover ? 240 : 210
              easing.type: panel.openedFromHover ? Easing.InOutCubic : Easing.OutBack
              easing.overshoot: 0.65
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
              easing.type: panel.openedFromHover ? Easing.OutCubic : Easing.OutBack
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
      // Launcher -> Launch Toast (snappy immediate shrink, zero empty delay)
      Transition {
        from: "launcher"
        to: "launchToast"
        SequentialAnimation {
          ScriptAction { script: card.morphing = true }
          ParallelAnimation {
            NumberAnimation {
              target: launcherView
              property: "opacity"
              duration: 50
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: launcherView
              property: "scale"
              duration: 70
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: launchSlide
              property: "y"
              duration: 70
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: card
              properties: "width,height,radius"
              duration: 210
              easing.type: Easing.OutCubic
            }
            SequentialAnimation {
              PauseAnimation { duration: 15 }
              ParallelAnimation {
                NumberAnimation {
                  target: launchToastView
                  property: "opacity"
                  duration: 140
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: launchToastView
                  property: "scale"
                  duration: 190
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: launchToastSlide
                  property: "y"
                  duration: 190
                  easing.type: Easing.OutCubic
                }
              }
            }
          }
          ScriptAction { script: card.morphing = false }
        }
      },
      // Control Center -> Wi-Fi password pill (instant clean shrink into compact 40px pill)
      Transition {
        from: "control"
        to: "polkit"
        SequentialAnimation {
          ScriptAction { script: card.morphing = true }
          ParallelAnimation {
            NumberAnimation {
              target: controlView
              property: "opacity"
              duration: 45
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: controlView
              property: "scale"
              duration: 60
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: controlSlide
              property: "y"
              duration: 60
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: card
              properties: "width,height,radius"
              duration: 220
              easing.type: Easing.OutCubic
            }
            SequentialAnimation {
              PauseAnimation { duration: 110 }
              ParallelAnimation {
                NumberAnimation {
                  target: polkitView
                  property: "opacity"
                  duration: 110
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: polkitView
                  property: "scale"
                  duration: 120
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: polkitSlide
                  property: "y"
                  duration: 120
                  easing.type: Easing.OutCubic
                }
              }
            }
          }
          ScriptAction { script: card.morphing = false }
        }
      },
      // Control Center -> Wi-Fi password pill (instant clean shrink into compact 40px pill)
      Transition {
        from: "control"
        to: "wifipass"
        SequentialAnimation {
          ScriptAction { script: card.morphing = true }
          ParallelAnimation {
            NumberAnimation {
              target: controlView
              property: "opacity"
              duration: 45
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: controlView
              property: "scale"
              duration: 60
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: controlSlide
              property: "y"
              duration: 60
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: card
              properties: "width,height,radius"
              duration: 220
              easing.type: Easing.OutCubic
            }
            SequentialAnimation {
              PauseAnimation { duration: 110 }
              ParallelAnimation {
                NumberAnimation {
                  target: polkitView
                  property: "opacity"
                  duration: 110
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: polkitView
                  property: "scale"
                  duration: 120
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: polkitSlide
                  property: "y"
                  duration: 120
                  easing.type: Easing.OutCubic
                }
              }
            }
          }
          ScriptAction { script: card.morphing = false }
        }
      },
      // Closed -> Any other open view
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
            SequentialAnimation {
              PauseAnimation { duration: 55 }
              ParallelAnimation {
                NumberAnimation {
                  targets: [wallView, themeView, launcherView, controlView, powerView, powerProfileView, calendarView, resourceView, tailscaleView, clipboardView, emojiView, terminalView, agyView, keybindsView, settingsView, notifsPanelView, switcherView, todoView, polkitView, notifView, mediaToastView, launchToastView, osdView]
                  property: "opacity"
                  duration: 230
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  targets: [wallView, themeView, launcherView, controlView, powerView, powerProfileView, calendarView, resourceView, tailscaleView, clipboardView, emojiView, terminalView, agyView, keybindsView, settingsView, notifsPanelView, switcherView, todoView, polkitView, notifView, mediaToastView, launchToastView, osdView]
                  property: "scale"
                  duration: 290
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  targets: [wallSlide, themeSlide, launchSlide, controlSlide, powerSlide, powerProfileSlide, calendarSlide, resourceSlide, tailscaleSlide, clipboardSlide, emojiSlide, terminalSlide, agySlide, keybindsSlide, settingsSlide, notifsSlide, switcherSlide, todoSlide, polkitSlide, notifSlide, mediaToastSlide, launchToastSlide, osdSlide]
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
      // Open -> Closed
      Transition {
        to: ""
        SequentialAnimation {
          ScriptAction { script: card.morphing = true }
          ParallelAnimation {
            NumberAnimation {
              targets: [wallView, themeView, launcherView, controlView, powerView, powerProfileView, calendarView, resourceView, tailscaleView, clipboardView, emojiView, terminalView, agyView, keybindsView, settingsView, notifsPanelView, switcherView, todoView, polkitView, notifView, mediaToastView, launchToastView, osdView]
              property: "opacity"
              duration: 70
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              targets: [wallView, themeView, launcherView, controlView, powerView, powerProfileView, calendarView, resourceView, tailscaleView, clipboardView, emojiView, terminalView, agyView, keybindsView, settingsView, notifsPanelView, switcherView, todoView, polkitView, notifView, mediaToastView, launchToastView, osdView]
              property: "scale"
              duration: 90
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              targets: [wallSlide, themeSlide, launchSlide, controlSlide, powerSlide, powerProfileSlide, calendarSlide, resourceSlide, tailscaleSlide, clipboardSlide, emojiSlide, terminalSlide, agySlide, keybindsSlide, settingsSlide, notifsSlide, switcherSlide, todoSlide, polkitSlide, notifSlide, mediaToastSlide, launchToastSlide, osdSlide]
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
      },
      // Any open view -> any other open view (fallback direct card morph)
      Transition {
        from: "*"
        to: "*"
        SequentialAnimation {
          ScriptAction { script: card.morphing = true }
          ParallelAnimation {
            NumberAnimation {
              targets: [wallView, themeView, launcherView, controlView, powerView, powerProfileView, calendarView, resourceView, tailscaleView, clipboardView, emojiView, terminalView, agyView, keybindsView, settingsView, notifsPanelView, switcherView, todoView, polkitView, notifView, mediaToastView, launchToastView, osdView]
              property: "opacity"
              duration: 180
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              targets: [wallView, themeView, launcherView, controlView, powerView, powerProfileView, calendarView, resourceView, tailscaleView, clipboardView, emojiView, terminalView, agyView, keybindsView, settingsView, notifsPanelView, switcherView, todoView, polkitView, notifView, mediaToastView, launchToastView, osdView]
              property: "scale"
              duration: 240
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              targets: [wallSlide, themeSlide, launchSlide, controlSlide, powerSlide, powerProfileSlide, calendarSlide, resourceSlide, tailscaleSlide, clipboardSlide, emojiSlide, terminalSlide, agySlide, keybindsSlide, settingsSlide, notifsSlide, switcherSlide, todoSlide, polkitSlide, notifSlide, mediaToastSlide, launchToastSlide, osdSlide]
              property: "y"
              duration: 240
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: card
              properties: "width,height,radius"
              duration: 340
              easing.type: Easing.InOutCubic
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
      width: themeView.implicitWidth
      height: themeView.implicitHeight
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
      appIconMap: panel.appIconMap
      appsList: panel.appsList
      width: card.launchW
      height: card.launchH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: launchSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
      onAppLaunched: (appName, appIcon, appId) => {
        launchToastView.appName = appName
        launchToastView.appIcon = appIcon
        launchToastView.appId = appId
        panel.mode = "launchToast"
      }
    }

    ControlCenterView {
      id: controlView
      active: panel.mode === "control"
      caffeineEnabled: panel.caffeineEnabled
      nightLightEnabled: panel.nightLightEnabled
      recordingActive: panel.recordingActive
      recordElapsedSec: panel.recordElapsedSec
      recordDesktopAudio: panel.recordDesktopAudio
      recordMicAudio: panel.recordMicAudio
      appIconMap: panel.appIconMap
      width: card.width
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
      onRequestPowerMenu: panel.mode = "power"
      onRequestWifiPassword: (net) => {
        polkitView.startWifi(net)
        panel.mode = "wifipass"
        Qt.callLater(() => polkitView.focusInput())
      }
      onToggleCaffeine: {
        panel.caffeineEnabled = !panel.caffeineEnabled
        panel.mode = "closed"
      }
      onToggleNightLight: panel.toggleNightLight()
      onSetRecordAudio: (desktopAudio, micAudio) => {
        panel.recordDesktopAudio = desktopAudio
        panel.recordMicAudio = micAudio
      }
      onStartRecording: (desktopAudio, micAudio, recMode, windowAddr) => panel.startRecording(desktopAudio, micAudio, recMode, windowAddr)
      onStopRecording: panel.stopRecording()
      onRequestScreenshot: (mode) => panel.takeScreenshot(mode)
    }

    PowerView {
      id: powerView
      active: panel.mode === "power"
      caffeineEnabled: panel.caffeineEnabled
      width: powerView.cardW
      height: powerView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: powerSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
      onRequestLock: panel.requestLock()
      onRequestLogout: panel.requestLogout()
      onToggleCaffeine: {
        panel.caffeineEnabled = !panel.caffeineEnabled
        panel.mode = "closed"
      }
    }

    PowerProfileView {
      id: powerProfileView
      active: panel.mode === "powerprofile"
      width: powerProfileView.cardW
      height: powerProfileView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: powerProfileSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    CalendarView {
      id: calendarView
      active: panel.mode === "calendar"
      width: calendarView.cardW
      height: calendarView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: calendarSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    ResourceView {
      id: resourceView
      active: panel.mode === "resources"
      width: resourceView.cardW
      height: resourceView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: resourceSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    TailscaleView {
      id: tailscaleView
      active: panel.mode === "tailscale"
      width: tailscaleView.cardW
      height: panel.mode === "tailscale" ? Math.max(card.height, tailscaleView.cardH) : tailscaleView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: tailscaleSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    ClipboardView {
      id: clipboardView
      active: panel.mode === "clipboard"
      width: clipboardView.cardW
      height: panel.mode === "clipboard" ? Math.max(card.height, clipboardView.cardH) : clipboardView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: clipboardSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    EmojiView {
      id: emojiView
      active: panel.mode === "emoji"
      width: emojiView.cardW
      height: emojiView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: emojiSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    TerminalView {
      id: terminalView
      active: panel.mode === "terminal"
      width: terminalView.cardW
      height: terminalView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: terminalSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    AgyView {
      id: agyView
      active: panel.mode === "agy"
      width: agyView.cardW
      height: agyView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: agySlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    KeybindsView {
      id: keybindsView
      active: panel.mode === "keybinds"
      width: keybindsView.cardW
      height: panel.mode === "keybinds" ? Math.max(card.height, keybindsView.cardH) : keybindsView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: keybindsSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    SettingsView {
      id: settingsView
      active: panel.mode === "settings"
      dndEnabled: panel.dndEnabled
      caffeineEnabled: panel.caffeineEnabled
      nightLightEnabled: panel.nightLightEnabled
      width: settingsView.cardW
      height: panel.mode === "settings" ? Math.max(card.height, settingsView.cardH) : settingsView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: settingsSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
      onToggleDnd: panel.dndEnabled = !panel.dndEnabled
      onToggleCaffeine: panel.caffeineEnabled = !panel.caffeineEnabled
      onToggleNightLight: panel.toggleNightLight()
      onOpenPanel: (panelMode) => { panel.mode = panelMode }
    }

    WindowSwitcherView {
      id: switcherView
      active: panel.mode === "switcher"
      appIconMap: panel.appIconMap
      width: switcherView.cardW
      height: switcherView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: switcherSlide; y: 10 }
      onRequestOpen: {
        if (!panel.authOpen)
          panel.mode = "switcher"
      }
      onRequestClose: {
        if (panel.mode === "switcher")
          panel.mode = "closed"
      }
    }

    NotificationsPanelView {
      id: notifsPanelView
      active: panel.mode === "notifs"
      dndEnabled: panel.dndEnabled
      history: panel.notifHistory
      width: notifsPanelView.cardW
      height: panel.mode === "notifs" ? Math.max(card.height, notifsPanelView.cardH) : notifsPanelView.cardH
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: notifsSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
      onToggleDnd: panel.dndEnabled = !panel.dndEnabled
      onRemoveItem: (itemId) => {
        panel.notifHistory = panel.notifHistory.filter(x => x.id !== itemId)
      }
      onClearHistory: panel.notifHistory = []
    }

    TodoView {
      id: todoView
      active: panel.mode === "todo"
      width: todoView.cardW
      height: card.height
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: todoSlide; y: 10 }
      onRequestClose: panel.mode = "closed"
    }

    PolkitView {
      id: polkitView
      active: panel.authOpen
      flow: polkitAgent.flow
      width: card.width
      height: 40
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

    LaunchToastView {
      id: launchToastView
      active: panel.mode === "launchToast"
      width: card.width
      height: card.height
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: 0
      visible: opacity > 0
      scale: 0.94
      transform: Translate { id: launchToastSlide; y: 8 }
      onDismissToast: {
        if (panel.mode === "launchToast")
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

  CalendarEventsPopout {
    id: calendarEventsPopout
    calView: calendarView
    anchorCard: card
    calendarActive: panel.mode === "calendar"
  }
}
