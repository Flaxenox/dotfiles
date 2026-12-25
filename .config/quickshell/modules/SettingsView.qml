pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.UPower
import ".."
import "settings"

Item {
    id: view

    required property bool active
    required property bool dndEnabled
    required property bool caffeineEnabled
    required property bool nightLightEnabled

    signal requestClose()
    signal toggleDnd()
    signal toggleCaffeine()
    signal toggleNightLight()
    signal openPanel(string panelMode)

    property string section: "appearance"
    property string searchQuery: ""
    property var categories: []
    property string expandedCat: ""
    property string activeWallPath: ""
    property string statusMsg: ""
    property int cursorSize: 16

    property var look: ({
        gaps_in: 5,
        gaps_out: 10,
        border_size: 2,
        layout: "dwindle",
        resize_on_border: false,
        allow_tearing: false,
        rounding: 10,
        rounding_power: 2.0,
        active_opacity: 1.0,
        inactive_opacity: 0.9,
        dim_inactive: false,
        dim_strength: 0.5,
        shadow: true,
        shadow_range: 4,
        shadow_render_power: 3,
        blur: true,
        blur_size: 6,
        blur_passes: 2,
        blur_vibrancy: 0.25,
        blur_xray: false,
        motion_blur: true,
        motion_blur_samples: 20,
        animations: true,
        preserve_split: true,
        master_new_status: "master",
        disable_hyprland_logo: false,
        mouse_move_enables_dpms: false,
        key_press_enables_dpms: false,
        focus_on_activate: false,
        cursor_inactive_timeout: 0.0,
        cursor_no_warps: false,
        cursor_zoom_factor: 1.0
    })

    property var inputCfg: ({
        kb_layout: "us",
        follow_mouse: 1,
        sensitivity: 0.0,
        accel_profile: "",
        natural_scroll: false,
        repeat_rate: 25,
        repeat_delay: 600,
        touchpad_natural_scroll: true,
        touchpad_tap_to_click: true,
        touchpad_dwt: true,
        touchpad_clickfinger: false,
        touchpad_middle_emulation: false,
        touchpad_scroll_factor: 1.0
    })

    property var autoLock: ({
        lock_enabled: true,
        lock_timeout: 180,
        dpms_enabled: true,
        dpms_timeout: 210,
        suspend_enabled: true,
        suspend_timeout: 900,
        respect_inhibitors: true
    })

    property var monitors: []
    property var audio: ({ sinkVolume: 0, sinkMuted: false, sourceVolume: 0, sourceMuted: false })
    property var brightness: ({ available: false, percent: 100, device: "" })
    property var radios: ({ wifi: true, wifiSsid: "", bluetooth: true })
    property var gsettings: ({
        colorScheme: "prefer-dark",
        gtkTheme: "Adwaita",
        iconTheme: "Adwaita",
        cursorTheme: "BreezeX-Light",
        fontName: "",
        cursorThemes: ["BreezeX-Light"],
        iconThemes: ["Adwaita"],
        gtkThemes: ["Adwaita"]
    })
    property var sysInfo: ({
        hostname: "Arch",
        os: "Arch Linux",
        kernel: "",
        hyprVersion: "",
        uptime: "",
        cpu: "",
        gpu: "",
        memUsedGb: 0,
        memTotalGb: 0,
        memPct: 0,
        diskUsedGb: 0,
        diskTotalGb: 0,
        diskPct: 0,
        batteryPct: -1,
        batteryStatus: ""
    })

    readonly property real cardW: 1060
    readonly property real cardH: 680

    readonly property string wallStatePath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "")
        + "/.cache/quickshell_wall"

    readonly property string ctlScript:
        "s=\"$HOME/.config/quickshell/scripts/settings-ctl.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/settings-ctl.py\"; exec python3 \"$s\" "

    readonly property var navItems: [
        { key: "appearance", group: "Personalize", icon: "\ue40a", label: "Appearance",   sub: "Gaps, borders, opacity & blur" },
        { key: "theme",      group: "Personalize", icon: "\ue1bc", label: "Theme",        sub: "Wallpaper, palette & GTK" },
        { key: "windows",    group: "Personalize", icon: "\ue8f1", label: "Windows",      sub: "Layout, behavior & cursor" },
        { key: "display",    group: "Hardware",    icon: "\ue30a", label: "Display",      sub: "Scale, rotation & brightness" },
        { key: "input",      group: "Hardware",    icon: "\ue324", label: "Input",        sub: "Mouse, touchpad & keyboard" },
        { key: "audio",      group: "Hardware",    icon: "\ue050", label: "Audio & Net",  sub: "Volume, Wi-Fi & Bluetooth" },
        { key: "system",     group: "System",      icon: "\ue429", label: "System",       sub: "Toggles, auto-lock & power" },
        { key: "defaults",   group: "System",      icon: "\ue5c3", label: "Default Apps", sub: "Preferred MIME handlers" },
        { key: "tools",      group: "System",      icon: "\ue312", label: "Tools",        sub: "Panels & quick actions" },
        { key: "about",      group: "System",      icon: "\ue88e", label: "About",        sub: "Specs & system info" }
    ]

    readonly property var searchCatalog: [
        { section: "appearance", icon: "\ue8f0", title: "Gaps In",                  tags: "spacing inner window margin tile" },
        { section: "appearance", icon: "\ue5d0", title: "Gaps Out",                 tags: "spacing outer screen edge margin" },
        { section: "appearance", icon: "\ue920", title: "Corner Radius",            tags: "rounding curved border power" },
        { section: "appearance", icon: "\ue228", title: "Border Size",              tags: "outline width frame" },
        { section: "appearance", icon: "\ue91c", title: "Active & Inactive Opacity",tags: "transparency alpha dim strength" },
        { section: "appearance", icon: "\ue3ab", title: "Drop Shadows",             tags: "shadow range falloff render power" },
        { section: "appearance", icon: "\ue3a5", title: "Background Blur",          tags: "frosted glass size passes vibrancy xray" },
        { section: "appearance", icon: "\ue9e4", title: "Motion Blur",              tags: "window animation samples trail" },
        { section: "appearance", icon: "\ue8f0", title: "Disable Hyprland Logo",    tags: "mascot wallpaper background misc" },
        { section: "theme",      icon: "\ue1bc", title: "Active Wallpaper",         tags: "background image picker awww" },
        { section: "theme",      icon: "\ue40a", title: "Matugen Color Palette",    tags: "hex swatches primary secondary copy" },
        { section: "theme",      icon: "\ue51c", title: "GTK Color Scheme",         tags: "dark light mode gsettings" },
        { section: "theme",      icon: "\ue87e", title: "Cursor Theme",             tags: "pointer breezex adwaita" },
        { section: "theme",      icon: "\ue87b", title: "Icon & GTK Theme",         tags: "icons style adwaita breeze" },
        { section: "windows",    icon: "\ue8f1", title: "Layout Engine",            tags: "dwindle master scrolling tiling" },
        { section: "windows",    icon: "\ue53b", title: "Preserve Split & Master",  tags: "dwindle slave inherit new status" },
        { section: "windows",    icon: "\ue89e", title: "Resize on Border",         tags: "drag edge mouse resize" },
        { section: "windows",    icon: "\uea0b", title: "Allow Tearing",            tags: "gaming latency fps" },
        { section: "windows",    icon: "\ue038", title: "Window Animations",        tags: "enable disable speed spring" },
        { section: "windows",    icon: "\ue87e", title: "Cursor Size & Idle Hide",  tags: "pointer xcursor hyprcursor zoom warp" },
        { section: "display",    icon: "\ue30a", title: "Monitor Scale & Rotation", tags: "hidpi dpi transform portrait landscape" },
        { section: "display",    icon: "\ue518", title: "Screen Brightness",        tags: "backlight dim light level" },
        { section: "display",    icon: "\ue51c", title: "Night Light",              tags: "warm color temperature hyprsunset blue" },
        { section: "display",    icon: "\ue3a7", title: "DPMS Wake Settings",       tags: "mouse key press wake monitor sleep" },
        { section: "input",      icon: "\ue323", title: "Mouse Sensitivity",        tags: "speed pointer accel flat adaptive" },
        { section: "input",      icon: "\ue323", title: "Focus Follows Mouse",      tags: "hover click focus window" },
        { section: "input",      icon: "\ue324", title: "Touchpad Natural Scroll",  tags: "invert reverse scroll trackpad" },
        { section: "input",      icon: "\ue324", title: "Tap to Click & DWT",       tags: "touchpad disable while typing clickfinger" },
        { section: "input",      icon: "\ue312", title: "Keyboard Layout & Repeat", tags: "us uk de fr rate delay xkb" },
        { section: "audio",      icon: "\ue050", title: "Output Volume & Mute",     tags: "speaker sound pipewire wpctl" },
        { section: "audio",      icon: "\ue029", title: "Microphone Volume & Mute", tags: "input mic capture" },
        { section: "audio",      icon: "\ue63e", title: "Wi-Fi Radio",              tags: "network wireless ssid nmcli" },
        { section: "audio",      icon: "\ue1a7", title: "Bluetooth Radio",          tags: "bt wireless devices" },
        { section: "audio",      icon: "\ue62f", title: "Tailscale Network",        tags: "vpn mesh tailnet" },
        { section: "system",     icon: "\ue7f6", title: "Do Not Disturb",           tags: "dnd mute notifications" },
        { section: "system",     icon: "\uefef", title: "Caffeine",                 tags: "keep awake prevent sleep lock" },
        { section: "system",     icon: "\ue897", title: "Auto-Lock & Idle Timeouts",tags: "autolock lock screen dpms off suspend sleep timeout inhibitor" },
        { section: "system",     icon: "\uea0b", title: "Power Profile",            tags: "performance balanced eco battery saver" },
        { section: "defaults",   icon: "\ue80b", title: "Default Apps",             tags: "browser files image video audio editor pdf" },
        { section: "tools",      icon: "\ue312", title: "Shortcuts & Quick Actions",tags: "keybinds clipboard reload sync" },
        { section: "about",      icon: "\ue88e", title: "System Information",       tags: "cpu gpu ram disk battery kernel uptime os" }
    ]

    readonly property var navGroups: ["Personalize", "Hardware", "System"]

    readonly property var currentNav: {
        for (let i = 0; i < view.navItems.length; i++) {
            if (view.navItems[i].key === view.section)
                return view.navItems[i]
        }
        return view.navItems[0]
    }

    readonly property var searchResults: {
        const q = view.searchQuery.trim().toLowerCase()
        if (q.length === 0)
            return []
        const out = []
        for (let i = 0; i < view.searchCatalog.length; i++) {
            const item = view.searchCatalog[i]
            if (item.title.toLowerCase().indexOf(q) !== -1
                || item.tags.toLowerCase().indexOf(q) !== -1
                || item.section.toLowerCase().indexOf(q) !== -1) {
                out.push(item)
            }
        }
        return out
    }

    onActiveChanged: {
        if (active)
            view.refresh()
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function reset(): void {
        view.expandedCat = ""
        view.searchQuery = ""
        view.statusMsg = ""
        contentScroll.contentY = 0
    }

    function flashStatus(msg: string): void {
        view.statusMsg = msg
        statusTimer.restart()
    }

    function sectionLabel(key: string): string {
        for (let i = 0; i < view.navItems.length; i++) {
            if (view.navItems[i].key === key)
                return view.navItems[i].label
        }
        return key
    }

    function jumpTo(key: string): void {
        view.section = key
        view.searchQuery = ""
        view.expandedCat = ""
        contentScroll.contentY = 0
    }

    function refresh(): void {
        stateProc.running = false
        stateProc.running = true
        defaultsProc.running = false
        defaultsProc.running = true
        wallFile.reload()
    }

    function runCtl(args: var): void {
        const cmd = ["python3"]
        const sh = "/bin/sh"
        const parts = ["s=\"$HOME/.config/quickshell/scripts/settings-ctl.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/settings-ctl.py\"; exec python3 \"$s\" \"$@\"", "qs-settings"]
        for (let i = 0; i < args.length; i++)
            parts.push(String(args[i]))
        Quickshell.execDetached([sh, "-c"].concat(parts))
        void cmd
    }

    function setLook(key: string, val: var): void {
        const next = Object.assign({}, view.look)
        next[key] = val
        view.look = next
        view.flashStatus("Saved " + key.replace(/_/g, " "))
        view.runCtl(["look-set", key, String(val)])
    }

    function setInput(key: string, val: var): void {
        const next = Object.assign({}, view.inputCfg)
        next[key] = val
        view.inputCfg = next
        view.flashStatus("Saved " + key.replace(/_/g, " "))
        view.runCtl(["input-set", key, String(val)])
    }

    function setAutoLock(key: string, val: var): void {
        const next = Object.assign({}, view.autoLock)
        next[key] = val
        view.autoLock = next
        view.flashStatus("Saved " + key.replace(/_/g, " "))
        view.runCtl(["autolock-set", key, String(val)])
    }

    function setMonitor(name: string, scale: real, transform: int): void {
        const next = view.monitors.slice()
        for (let i = 0; i < next.length; i++) {
            if (next[i].name === name)
                next[i] = Object.assign({}, next[i], { scale: scale, transform: transform })
        }
        view.monitors = next
        view.flashStatus("Updated " + name)
        view.runCtl(["monitor-set", name, String(scale), String(transform)])
    }

    function setCursorSize(sz: int): void {
        view.cursorSize = sz
        view.flashStatus("Cursor size → " + sz)
        view.runCtl(["cursor-set", String(sz)])
    }

    function setGsetting(key: string, val: string, propName: string): void {
        const next = Object.assign({}, view.gsettings)
        next[propName] = val
        view.gsettings = next
        view.flashStatus("Set " + key + " → " + val)
        view.runCtl(["gsettings-set", key, val])
    }

    function setAudioVol(kind: string, pct: int): void {
        const clamped = Math.max(0, Math.min(150, Math.round(pct)))
        const next = Object.assign({}, view.audio)
        if (kind === "sink") next.sinkVolume = clamped
        else next.sourceVolume = clamped
        view.audio = next
        view.runCtl(["audio-set", kind, "vol", String(clamped)])
    }

    function setAudioMute(kind: string, muted: bool): void {
        const next = Object.assign({}, view.audio)
        if (kind === "sink") next.sinkMuted = muted
        else next.sourceMuted = muted
        view.audio = next
        view.flashStatus((kind === "sink" ? "Output " : "Mic ") + (muted ? "muted" : "unmuted"))
        view.runCtl(["audio-set", kind, "mute", muted ? "1" : "0"])
    }

    function setBrightness(pct: int): void {
        const clamped = Math.max(1, Math.min(100, Math.round(pct)))
        view.brightness = Object.assign({}, view.brightness, { percent: clamped })
        view.runCtl(["brightness-set", String(clamped)])
    }

    function setRadio(kind: string, on: bool): void {
        const next = Object.assign({}, view.radios)
        if (kind === "wifi") next.wifi = on
        else next.bluetooth = on
        view.radios = next
        view.flashStatus((kind === "wifi" ? "Wi-Fi " : "Bluetooth ") + (on ? "enabled" : "disabled"))
        view.runCtl(["radio-set", kind, on ? "on" : "off"])
        radioRefreshTimer.restart()
    }

    function setDefaultApp(catKey: string, desktop: string, labelName: string): void {
        const next = view.categories.slice()
        for (let i = 0; i < next.length; i++) {
            if (next[i].key === catKey) {
                next[i] = Object.assign({}, next[i], { current: desktop, currentName: labelName })
                break
            }
        }
        view.categories = next
        view.expandedCat = ""
        view.flashStatus("Saved " + catKey + " → " + labelName)
        view.runCtl(["defaults-set", catKey, desktop])
    }

    function colorHex(c: color): string {
        return String(c).toUpperCase()
    }

    function copyText(txt: string, msg: string): void {
        Quickshell.execDetached(["/bin/sh", "-c", "printf '%s' \"$1\" | wl-copy", "qs-copy", txt])
        view.flashStatus(msg)
    }

    function copySysInfo(): void {
        const si = view.sysInfo
        const mon = view.monitors.length > 0 ? view.monitors[0] : null
        const lines = [
            "OS: " + si.os,
            "Host: " + si.hostname,
            "Kernel: " + si.kernel,
            "WM: Hyprland " + si.hyprVersion,
            "Shell: Quickshell",
            "Uptime: " + si.uptime,
            "CPU: " + si.cpu,
            "GPU: " + si.gpu,
            "Memory: " + si.memUsedGb + " / " + si.memTotalGb + " GiB (" + si.memPct + "%)",
            "Disk (/): " + si.diskUsedGb + " / " + si.diskTotalGb + " GiB (" + si.diskPct + "%)"
        ]
        if (mon)
            lines.push("Display: " + mon.name + " " + mon.width + "x" + mon.height + "@" + mon.refreshRate + "Hz (scale " + mon.scale + ")")
        if (si.batteryPct >= 0)
            lines.push("Battery: " + si.batteryPct + "% (" + si.batteryStatus + ")")
        view.copyText(lines.join("\n"), "System info copied")
    }

    function formatTransform(t: int): string {
        if (t === 1) return "90°"
        if (t === 2) return "180°"
        if (t === 3) return "270°"
        return "0°"
    }

    function powerProfileKey(): string {
        if (PowerProfiles.profile === PowerProfile.Performance) return "performance"
        if (PowerProfiles.profile === PowerProfile.PowerSaver) return "battery"
        return "balanced"
    }

    FileView {
        id: wallFile
        path: view.wallStatePath
        printErrors: false
        onLoaded: view.activeWallPath = (text() || "").trim()
    }

    Timer {
        id: statusTimer
        interval: 2200
        repeat: false
        onTriggered: view.statusMsg = ""
    }

    Timer {
        id: radioRefreshTimer
        interval: 900
        repeat: false
        onTriggered: {
            stateProc.running = false
            stateProc.running = true
        }
    }

    Process {
        id: stateProc
        command: ["/bin/sh", "-c", view.ctlScript + "state-get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const p = JSON.parse(text)
                    if (p && typeof p === "object") {
                        if (p.look) view.look = Object.assign({}, view.look, p.look)
                        if (p.input) view.inputCfg = Object.assign({}, view.inputCfg, p.input)
                        if (p.autolock) view.autoLock = Object.assign({}, view.autoLock, p.autolock)
                        if (Array.isArray(p.monitors)) view.monitors = p.monitors
                        if (p.audio) view.audio = Object.assign({}, view.audio, p.audio)
                        if (p.brightness) view.brightness = Object.assign({}, view.brightness, p.brightness)
                        if (p.radios) view.radios = Object.assign({}, view.radios, p.radios)
                        if (p.gsettings) view.gsettings = Object.assign({}, view.gsettings, p.gsettings)
                        if (typeof p.cursorSize === "number") view.cursorSize = p.cursorSize
                        if (p.info) view.sysInfo = Object.assign({}, view.sysInfo, p.info)
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: defaultsProc
        command: ["/bin/sh", "-c", view.ctlScript + "defaults-get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    if (Array.isArray(parsed))
                        view.categories = parsed
                } catch (e) {}
            }
        }
    }

    Keys.onEscapePressed: {
        if (view.searchQuery.length > 0)
            view.searchQuery = ""
        else if (view.expandedCat.length > 0)
            view.expandedCat = ""
        else
            view.requestClose()
    }

    // LEFT SIDEBAR
    Rectangle {
        id: sidebar
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: 242
        color: Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.78)
        radius: 24

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: 24
            color: parent.color
        }

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: 1
            color: Colors.border
            opacity: 0.75
        }

        // Brand header
        Row {
            id: brandRow
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 20
            anchors.leftMargin: 18
            anchors.rightMargin: 16
            spacing: 11

            Rectangle {
                width: 38; height: 38; radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                border.width: 1
                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.36)

                Text {
                    anchors.centerIn: parent
                    text: "\ue8b8"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 20
                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                    color: Colors.primary
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    text: "Settings"
                    font.family: "Gabarito"
                    font.weight: Font.ExtraBold
                    font.pixelSize: 18
                    color: Colors.text
                }
                Text {
                    text: (view.sysInfo.os || "Arch Linux") + (view.sysInfo.hyprVersion ? (" · " + view.sysInfo.hyprVersion) : "")
                    font.family: "Rubik"
                    font.pixelSize: 10
                    color: Colors.textMuted
                    opacity: 0.75
                }
            }
        }

        // Search input
        Rectangle {
            id: searchBox
            anchors.top: brandRow.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 36
            radius: 11
            color: Colors.surfaceAlt
            border.width: 1
            border.color: searchInput.activeFocus ? Colors.primary : Colors.border
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Text {
                id: sIcon
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "\ue8b6"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 16
                color: Colors.textMuted
            }

            TextInput {
                id: searchInput
                anchors.left: sIcon.right
                anchors.right: clearSearch.left
                anchors.leftMargin: 7
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                font.family: "Rubik"
                font.pixelSize: 12
                color: Colors.text
                clip: true
                text: view.searchQuery
                onTextChanged: {
                    view.searchQuery = text
                    contentScroll.contentY = 0
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: searchInput.text.length === 0
                    text: "Search settings..."
                    font.family: "Rubik"
                    font.pixelSize: 12
                    color: Colors.textMuted
                    opacity: 0.6
                }
            }

            Text {
                id: clearSearch
                anchors.right: parent.right
                anchors.rightMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                visible: view.searchQuery.length > 0
                text: "\ue5cd"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 15
                color: Colors.textMuted
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        searchInput.text = ""
                        view.forceActiveFocus()
                    }
                }
            }
        }

        // Grouped navigation
        Flickable {
            anchors.top: searchBox.bottom
            anchors.bottom: statusPill.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 12
            anchors.bottomMargin: 8
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            contentHeight: navCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: navCol
                width: parent.width
                spacing: 4

                Repeater {
                    model: view.navGroups
                    delegate: Column {
                        id: grpCol
                        required property string modelData
                        width: navCol.width
                        spacing: 3
                        bottomPadding: 8

                        Text {
                            leftPadding: 10
                            bottomPadding: 2
                            text: grpCol.modelData.toUpperCase()
                            font.family: "Rubik"
                            font.weight: Font.Bold
                            font.pixelSize: 10
                            font.letterSpacing: 0.8
                            color: Colors.textMuted
                            opacity: 0.62
                        }

                        Repeater {
                            model: view.navItems.filter(it => it.group === grpCol.modelData)
                            delegate: Rectangle {
                                id: navBtn
                                required property var modelData
                                readonly property bool isSel: view.searchQuery.length === 0 && view.section === navBtn.modelData.key

                                width: grpCol.width
                                height: 36
                                radius: 10
                                color: isSel
                                    ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                                    : (navHover.hovered ? Colors.surfaceAlt : "transparent")
                                border.width: isSel ? 1 : 0
                                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.42)
                                Behavior on color { ColorAnimation { duration: 110 } }

                                HoverHandler { id: navHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = ""
                                        view.jumpTo(navBtn.modelData.key)
                                        view.forceActiveFocus()
                                    }
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: navBtn.isSel ? 18 : 0
                                    radius: 2
                                    color: Colors.primary
                                    Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: navBtn.modelData.icon
                                        font.family: "Material Symbols Rounded"
                                        font.pixelSize: 17
                                        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                        color: navBtn.isSel ? Colors.primary : Colors.textMuted
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: navBtn.modelData.label
                                        font.family: "Rubik"
                                        font.weight: navBtn.isSel ? Font.Bold : Font.Medium
                                        font.pixelSize: 13
                                        color: navBtn.isSel ? Colors.text : Colors.textMuted
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom live status feedback pill
        Rectangle {
            id: statusPill
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 12
            height: 30
            radius: 10
            opacity: view.statusMsg.length > 0 ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
            border.width: 1
            border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.42)

            Text {
                anchors.centerIn: parent
                width: parent.width - 14
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: "✓  " + view.statusMsg
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 11
                color: Colors.primary
            }
        }
    }

    // RIGHT CONTENT PANE
    Item {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: sidebar.right
        anchors.right: parent.right

        // Page header
        Item {
            id: pageHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 20
            anchors.leftMargin: 26
            anchors.rightMargin: 22
            height: 48

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 13

                IconBadge {
                    badgeSize: 40
                    anchors.verticalCenter: parent.verticalCenter
                    icon: view.searchQuery.length > 0 ? "\ue8b6" : view.currentNav.icon
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        text: view.searchQuery.length > 0 ? ("Search: \"" + view.searchQuery.trim() + "\"") : view.currentNav.label
                        font.family: "Gabarito"
                        font.weight: Font.ExtraBold
                        font.pixelSize: 22
                        color: Colors.text
                    }
                    Text {
                        text: view.searchQuery.length > 0
                            ? (view.searchResults.length + " matching setting" + (view.searchResults.length === 1 ? "" : "s"))
                            : view.currentNav.sub
                        font.family: "Rubik"
                        font.pixelSize: 12
                        color: Colors.textMuted
                        opacity: 0.82
                    }
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    width: 32; height: 32; radius: 16
                    color: refHover.hovered ? Colors.border : Colors.surfaceAlt
                    border.width: 1; border.color: Colors.border
                    HoverHandler { id: refHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.refresh()
                            view.flashStatus("Refreshed")
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5d5"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 17
                        color: Colors.textMuted
                    }
                }

                Rectangle {
                    width: 32; height: 32; radius: 16
                    color: closeHover.hovered ? Colors.border : Colors.surfaceAlt
                    border.width: 1; border.color: Colors.border
                    HoverHandler { id: closeHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.requestClose()
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5cd"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 17
                        color: Colors.textMuted
                    }
                }
            }
        }

        // Scrollable section body
        Flickable {
            id: contentScroll
            anchors.top: pageHeader.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.leftMargin: 26
            anchors.rightMargin: 24
            anchors.bottomMargin: 20
            clip: true
            contentWidth: width
            contentHeight: {
                if (view.searchQuery.length > 0) return searchCol.implicitHeight
                if (view.section === "appearance") return lookCol.implicitHeight
                if (view.section === "theme") return themeCol.implicitHeight
                if (view.section === "windows") return winCol.implicitHeight
                if (view.section === "display") return dispCol.implicitHeight
                if (view.section === "input") return inputCol.implicitHeight
                if (view.section === "audio") return audioCol.implicitHeight
                if (view.section === "system") return sysCol.implicitHeight
                if (view.section === "defaults") return defCol.implicitHeight
                if (view.section === "tools") return toolsCol.implicitHeight
                return aboutCol.implicitHeight
            }
            boundsBehavior: Flickable.StopAtBounds

            // SEARCH RESULTS
            Column {
                id: searchCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length > 0

                Repeater {
                    model: view.searchResults
                    delegate: Rectangle {
                        id: srCard
                        required property var modelData
                        width: searchCol.width
                        height: 54
                        radius: 14
                        color: srHover.hovered
                            ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                            : Colors.surfaceAlt
                        border.width: 1
                        border.color: srHover.hovered ? Colors.primary : Colors.border
                        HoverHandler { id: srHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchInput.text = ""
                                view.jumpTo(srCard.modelData.section)
                                view.forceActiveFocus()
                            }
                        }

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12
                            IconBadge { anchors.verticalCenter: parent.verticalCenter; icon: srCard.modelData.icon }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text { text: srCard.modelData.title; font.family: "Rubik"; font.weight: Font.Medium; font.pixelSize: 13; color: Colors.text }
                                Text { text: view.sectionLabel(srCard.modelData.section); font.family: "Rubik"; font.pixelSize: 11; color: Colors.secondary }
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\ue89e"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 16
                            color: Colors.textMuted
                        }
                    }
                }

                Text {
                    visible: view.searchResults.length === 0
                    width: searchCol.width
                    topPadding: 36
                    horizontalAlignment: Text.AlignHCenter
                    text: "No settings matched \"" + view.searchQuery.trim() + "\""
                    font.family: "Rubik"
                    font.pixelSize: 13
                    color: Colors.textMuted
                }
            }

            // 1. APPEARANCE
            Column {
                id: lookCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "appearance"

                GroupLabel { text: "WINDOW GEOMETRY" }
                StepperCard { icon: "\ue8f0"; label: "Gaps In"; desc: ""; value: Number(view.look.gaps_in ?? 5); minVal: 0; maxVal: 28; stepSize: 1; suffix: "px"; onUpdated: (v) => view.setLook("gaps_in", v) }
                StepperCard { icon: "\ue5d0"; label: "Gaps Out"; desc: ""; value: Number(view.look.gaps_out ?? 10); minVal: 0; maxVal: 40; stepSize: 1; suffix: "px"; onUpdated: (v) => view.setLook("gaps_out", v) }
                StepperCard { icon: "\ue228"; label: "Border Size"; desc: ""; value: Number(view.look.border_size ?? 2); minVal: 0; maxVal: 8; stepSize: 1; suffix: "px"; onUpdated: (v) => view.setLook("border_size", v) }
                StepperCard { icon: "\ue920"; label: "Corner Radius"; desc: ""; value: Number(view.look.rounding ?? 10); minVal: 0; maxVal: 28; stepSize: 1; suffix: "px"; onUpdated: (v) => view.setLook("rounding", v) }
                SliderCard { icon: "\ue920"; label: "Rounding Power"; desc: "Squircle curve"; value: Number(view.look.rounding_power ?? 2.0); minVal: 1.0; maxVal: 4.0; stepSize: 0.1; isFloat: true; onMoved: (v) => view.look = Object.assign({}, view.look, { rounding_power: v }); onCommitted: (v) => view.setLook("rounding_power", v) }

                GroupLabel { text: "OPACITY & DIMMING" }
                SliderCard { icon: "\ue91c"; label: "Active Opacity"; desc: ""; value: Number(view.look.active_opacity ?? 1.0); minVal: 0.5; maxVal: 1.0; stepSize: 0.05; isFloat: true; onMoved: (v) => view.look = Object.assign({}, view.look, { active_opacity: v }); onCommitted: (v) => view.setLook("active_opacity", v) }
                SliderCard { icon: "\ue91c"; label: "Inactive Opacity"; desc: ""; value: Number(view.look.inactive_opacity ?? 0.9); minVal: 0.4; maxVal: 1.0; stepSize: 0.05; isFloat: true; onMoved: (v) => view.look = Object.assign({}, view.look, { inactive_opacity: v }); onCommitted: (v) => view.setLook("inactive_opacity", v) }
                ToggleCard { icon: "\ueb37"; label: "Dim Inactive"; desc: ""; checked: !!view.look.dim_inactive; onToggled: view.setLook("dim_inactive", !view.look.dim_inactive) }
                SliderCard { icon: "\ueb37"; label: "Dim Strength"; desc: ""; value: Number(view.look.dim_strength ?? 0.5); minVal: 0.0; maxVal: 0.85; stepSize: 0.05; isFloat: true; onMoved: (v) => view.look = Object.assign({}, view.look, { dim_strength: v }); onCommitted: (v) => view.setLook("dim_strength", v) }

                GroupLabel { text: "SHADOWS" }
                ToggleCard { icon: "\ue3ab"; label: "Drop Shadows"; desc: ""; checked: !!view.look.shadow; onToggled: view.setLook("shadow", !view.look.shadow) }
                StepperCard { icon: "\ue3ab"; label: "Shadow Range"; desc: ""; value: Number(view.look.shadow_range ?? 4); minVal: 0; maxVal: 28; stepSize: 1; suffix: "px"; onUpdated: (v) => view.setLook("shadow_range", v) }
                StepperCard { icon: "\ue3ab"; label: "Shadow Falloff"; desc: "Softness (1–4)"; value: Number(view.look.shadow_render_power ?? 3); minVal: 1; maxVal: 4; stepSize: 1; onUpdated: (v) => view.setLook("shadow_render_power", v) }

                GroupLabel { text: "BLUR & EFFECTS" }
                ToggleCard { icon: "\ue3a5"; label: "Background Blur"; desc: ""; checked: !!view.look.blur; onToggled: view.setLook("blur", !view.look.blur) }
                StepperCard { icon: "\ue3a5"; label: "Blur Size"; desc: ""; value: Number(view.look.blur_size ?? 6); minVal: 1; maxVal: 16; stepSize: 1; onUpdated: (v) => view.setLook("blur_size", v) }
                StepperCard { icon: "\ue3a5"; label: "Blur Passes"; desc: "Higher = smoother, more GPU"; value: Number(view.look.blur_passes ?? 2); minVal: 1; maxVal: 4; stepSize: 1; onUpdated: (v) => view.setLook("blur_passes", v) }
                SliderCard { icon: "\ue3a5"; label: "Blur Vibrancy"; desc: ""; value: Number(view.look.blur_vibrancy ?? 0.25); minVal: 0.0; maxVal: 1.0; stepSize: 0.05; isFloat: true; onMoved: (v) => view.look = Object.assign({}, view.look, { blur_vibrancy: v }); onCommitted: (v) => view.setLook("blur_vibrancy", v) }
                ToggleCard { icon: "\ue53b"; label: "Blur X-Ray"; desc: "Show wallpaper behind floating blur"; checked: !!view.look.blur_xray; onToggled: view.setLook("blur_xray", !view.look.blur_xray) }
                ToggleCard { icon: "\ue9e4"; label: "Motion Blur"; desc: "Global toggle (drag uses temporary blur)"; checked: !!view.look.motion_blur; onToggled: view.setLook("motion_blur", !view.look.motion_blur) }
                StepperCard { icon: "\ue9e4"; label: "Motion Blur Samples"; desc: ""; value: Number(view.look.motion_blur_samples ?? 20); minVal: 4; maxVal: 40; stepSize: 2; onUpdated: (v) => view.setLook("motion_blur_samples", v) }

                GroupLabel { text: "MISC" }
                ToggleCard { icon: "\ue65f"; label: "Disable Hyprland Logo"; desc: ""; checked: !!view.look.disable_hyprland_logo; onToggled: view.setLook("disable_hyprland_logo", !view.look.disable_hyprland_logo) }
            }

            // 2. THEME & WALLPAPER
            Column {
                id: themeCol
                width: contentScroll.width
                spacing: 10
                visible: view.searchQuery.length === 0 && view.section === "theme"

                ClippingRectangle {
                    width: themeCol.width
                    height: 220
                    radius: 18
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Image {
                        anchors.fill: parent
                        source: view.activeWallPath.length > 0 ? ("file://" + view.activeWallPath) : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 76
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.78) }
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 18
                        spacing: 2
                        Text {
                            text: "ACTIVE WALLPAPER"
                            font.family: "Rubik"
                            font.weight: Font.Bold
                            font.pixelSize: 10
                            font.letterSpacing: 0.9
                            color: Qt.rgba(1, 1, 1, 0.72)
                        }
                        Text {
                            text: view.activeWallPath.length > 0 ? view.activeWallPath.split("/").pop().replace(/_\d+x\d+\.[^.]+$/, "") : "None selected"
                            font.family: "Gabarito"
                            font.weight: Font.ExtraBold
                            font.pixelSize: 19
                            color: "#ffffff"
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 16
                        spacing: 8

                        Repeater {
                            model: [
                                { mode: "wallpaper", label: "Change Wallpaper", icon: "\ue1bc" },
                                { mode: "theme",     label: "Switch Theme",     icon: "\ue40a" }
                            ]
                            delegate: Rectangle {
                                id: twBtn
                                required property var modelData
                                height: 36
                                width: twLbl.implicitWidth + 46
                                radius: 11
                                color: twHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.92) : Qt.rgba(0, 0, 0, 0.56)
                                border.width: 1
                                border.color: twHover.hovered ? Colors.primary : Qt.rgba(1, 1, 1, 0.25)
                                HoverHandler { id: twHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.openPanel(twBtn.modelData.mode)
                                }
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: twBtn.modelData.icon
                                        font.family: "Material Symbols Rounded"
                                        font.pixelSize: 16
                                        color: twHover.hovered ? Colors.onprimary : "#ffffff"
                                    }
                                    Text {
                                        id: twLbl
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: twBtn.modelData.label
                                        font.family: "Rubik"
                                        font.weight: Font.Bold
                                        font.pixelSize: 12
                                        color: twHover.hovered ? Colors.onprimary : "#ffffff"
                                    }
                                }
                            }
                        }
                    }
                }

                GroupLabel { text: "MATUGEN PALETTE" }
                Rectangle {
                    width: themeCol.width
                    height: 92
                    radius: 16
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Row {
                        anchors.centerIn: parent
                        spacing: 8

                        Repeater {
                            model: [
                                { name: "Primary",    col: Colors.primary },
                                { name: "OnPrimary",  col: Colors.onprimary },
                                { name: "Secondary",  col: Colors.secondary },
                                { name: "Text",       col: Colors.text },
                                { name: "Muted",      col: Colors.textMuted },
                                { name: "Surface",    col: Colors.surface },
                                { name: "Alt",        col: Colors.surfaceAlt },
                                { name: "Border",     col: Colors.border }
                            ]
                            delegate: Rectangle {
                                id: swatchCard
                                required property var modelData
                                width: 84
                                height: 68
                                radius: 11
                                color: swHover.hovered ? Colors.background : "transparent"
                                border.width: swHover.hovered ? 1 : 0
                                border.color: Colors.primary
                                HoverHandler { id: swHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const hex = view.colorHex(swatchCard.modelData.col)
                                        view.copyText(hex, "Copied " + hex)
                                    }
                                }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 70; height: 28; radius: 8
                                        color: swatchCard.modelData.col
                                        border.width: 1; border.color: Colors.border
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: swatchCard.modelData.name
                                        font.family: "Rubik"
                                        font.weight: Font.Medium
                                        font.pixelSize: 10
                                        color: Colors.text
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: view.colorHex(swatchCard.modelData.col)
                                        font.family: "Comic Mono"
                                        font.pixelSize: 9
                                        color: Colors.textMuted
                                    }
                                }
                            }
                        }
                    }
                }

                GroupLabel { text: "GTK & INTERFACE" }
                ChoiceCard {
                    icon: "\ue51c"
                    label: "Color Scheme"
                    desc: ""
                    selectedValue: String(view.gsettings.colorScheme ?? "prefer-dark")
                    options: [
                        { label: "Prefer Dark", value: "prefer-dark" },
                        { label: "Prefer Light", value: "prefer-light" },
                        { label: "Default", value: "default" }
                    ]
                    onPicked: (v) => view.setGsetting("color-scheme", String(v), "colorScheme")
                }
                ChoiceCard {
                    icon: "\ue87e"
                    label: "Cursor Theme"
                    desc: ""
                    selectedValue: String(view.gsettings.cursorTheme ?? "BreezeX-Light")
                    options: (view.gsettings.cursorThemes || ["BreezeX-Light"]).map(t => ({ label: t, value: t }))
                    onPicked: (v) => view.setGsetting("cursor-theme", String(v), "cursorTheme")
                }
                ChoiceCard {
                    icon: "\ue87b"
                    label: "Icon Theme"
                    desc: ""
                    selectedValue: String(view.gsettings.iconTheme ?? "Adwaita")
                    options: (view.gsettings.iconThemes || ["Adwaita"]).map(t => ({ label: t, value: t }))
                    onPicked: (v) => view.setGsetting("icon-theme", String(v), "iconTheme")
                }
                ChoiceCard {
                    icon: "\ue3b8"
                    label: "GTK Theme"
                    desc: ""
                    selectedValue: String(view.gsettings.gtkTheme ?? "Adwaita")
                    options: (view.gsettings.gtkThemes || ["Adwaita"]).map(t => ({ label: t, value: t }))
                    onPicked: (v) => view.setGsetting("gtk-theme", String(v), "gtkTheme")
                }
            }

            // 3. WINDOWS & LAYOUT
            Column {
                id: winCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "windows"

                GroupLabel { text: "TILING" }
                ChoiceCard {
                    icon: "\ue8f1"
                    label: "Layout"
                    desc: ""
                    selectedValue: String(view.look.layout ?? "dwindle")
                    options: [
                        { label: "Dwindle", value: "dwindle" },
                        { label: "Master", value: "master" },
                        { label: "Scrolling", value: "scrolling" }
                    ]
                    onPicked: (v) => view.setLook("layout", String(v))
                }
                ToggleCard { icon: "\ue53b"; label: "Preserve Split"; desc: "Dwindle"; checked: !!view.look.preserve_split; onToggled: view.setLook("preserve_split", !view.look.preserve_split) }
                ChoiceCard {
                    icon: "\ue8f0"
                    label: "Master New Window"
                    desc: ""
                    selectedValue: String(view.look.master_new_status ?? "master")
                    options: [
                        { label: "Master", value: "master" },
                        { label: "Slave", value: "slave" },
                        { label: "Inherit", value: "inherit" }
                    ]
                    onPicked: (v) => view.setLook("master_new_status", String(v))
                }

                GroupLabel { text: "BEHAVIOR" }
                ToggleCard { icon: "\ue038"; label: "Animations"; desc: ""; checked: !!view.look.animations; onToggled: view.setLook("animations", !view.look.animations) }
                ToggleCard { icon: "\ue89e"; label: "Resize on Border"; desc: ""; checked: !!view.look.resize_on_border; onToggled: view.setLook("resize_on_border", !view.look.resize_on_border) }
                ToggleCard { icon: "\uea0b"; label: "Allow Tearing"; desc: "Lower fullscreen game latency"; checked: !!view.look.allow_tearing; onToggled: view.setLook("allow_tearing", !view.look.allow_tearing) }
                ToggleCard { icon: "\ue8d4"; label: "Focus on Activate"; desc: ""; checked: !!view.look.focus_on_activate; onToggled: view.setLook("focus_on_activate", !view.look.focus_on_activate) }

                GroupLabel { text: "CURSOR" }
                ChoiceCard {
                    icon: "\ue87e"
                    label: "Cursor Size"
                    desc: ""
                    selectedValue: view.cursorSize
                    options: [
                        { label: "16", value: 16 },
                        { label: "20", value: 20 },
                        { label: "24", value: 24 },
                        { label: "28", value: 28 },
                        { label: "32", value: 32 },
                        { label: "40", value: 40 }
                    ]
                    onPicked: (v) => view.setCursorSize(Number(v))
                }
                ChoiceCard {
                    icon: "\ue3a7"
                    label: "Auto-Hide Idle Cursor"
                    desc: ""
                    selectedValue: Math.round(Number(view.look.cursor_inactive_timeout ?? 0))
                    options: [
                        { label: "Never", value: 0 },
                        { label: "3s", value: 3 },
                        { label: "5s", value: 5 },
                        { label: "10s", value: 10 },
                        { label: "30s", value: 30 }
                    ]
                    onPicked: (v) => view.setLook("cursor_inactive_timeout", Number(v))
                }
                SliderCard { icon: "\ue8ff"; label: "Cursor Zoom"; desc: ""; value: Number(view.look.cursor_zoom_factor ?? 1.0); minVal: 1.0; maxVal: 2.5; stepSize: 0.1; isFloat: true; suffix: "x"; onMoved: (v) => view.look = Object.assign({}, view.look, { cursor_zoom_factor: v }); onCommitted: (v) => view.setLook("cursor_zoom_factor", v) }
                ToggleCard { icon: "\ue323"; label: "Disable Cursor Warps"; desc: ""; checked: !!view.look.cursor_no_warps; onToggled: view.setLook("cursor_no_warps", !view.look.cursor_no_warps) }
            }

            // 4. DISPLAY & MONITORS
            Column {
                id: dispCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "display"

                GroupLabel { text: "CONNECTED MONITORS" }
                Repeater {
                    model: view.monitors
                    delegate: Column {
                        id: monWrap
                        required property var modelData
                        width: dispCol.width
                        spacing: 8

                        Rectangle {
                            width: monWrap.width
                            height: 84
                            radius: 16
                            color: Colors.surfaceAlt
                            border.width: 1
                            border.color: monWrap.modelData.focused ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.55) : Colors.border

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14

                                IconBadge { badgeSize: 44; anchors.verticalCenter: parent.verticalCenter; icon: "\ue30a" }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 3
                                    Row {
                                        spacing: 8
                                        Text {
                                            text: String(monWrap.modelData.name)
                                            font.family: "Gabarito"
                                            font.weight: Font.ExtraBold
                                            font.pixelSize: 17
                                            color: Colors.text
                                        }
                                        Rectangle {
                                            visible: !!monWrap.modelData.focused
                                            height: 20
                                            width: focLbl.implicitWidth + 14
                                            radius: 6
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                                            Text {
                                                id: focLbl
                                                anchors.centerIn: parent
                                                text: "PRIMARY"
                                                font.family: "Rubik"
                                                font.weight: Font.Bold
                                                font.pixelSize: 10
                                                color: Colors.primary
                                            }
                                        }
                                    }
                                    Text {
                                        text: String(monWrap.modelData.description || "Display")
                                        font.family: "Rubik"
                                        font.pixelSize: 12
                                        color: Colors.textMuted
                                    }
                                    Text {
                                        text: monWrap.modelData.width + " × " + monWrap.modelData.height
                                            + " @ " + Number(monWrap.modelData.refreshRate).toFixed(2) + " Hz"
                                            + "  ·  Scale " + monWrap.modelData.scale + "×"
                                            + "  ·  " + view.formatTransform(Number(monWrap.modelData.transform))
                                        font.family: "Rubik"
                                        font.weight: Font.Medium
                                        font.pixelSize: 11
                                        color: Colors.secondary
                                    }
                                }
                            }
                        }

                        ChoiceCard {
                            icon: "\ue85b"
                            label: "Scale (" + monWrap.modelData.name + ")"
                            desc: ""
                            selectedValue: Number(monWrap.modelData.scale)
                            options: [
                                { label: "0.75×", value: 0.75 },
                                { label: "1×", value: 1 },
                                { label: "1.25×", value: 1.25 },
                                { label: "1.5×", value: 1.5 },
                                { label: "1.75×", value: 1.75 },
                                { label: "2×", value: 2 }
                            ]
                            onPicked: (v) => view.setMonitor(String(monWrap.modelData.name), Number(v), Number(monWrap.modelData.transform))
                        }

                        ChoiceCard {
                            icon: "\ue41a"
                            label: "Rotation (" + monWrap.modelData.name + ")"
                            desc: ""
                            selectedValue: Number(monWrap.modelData.transform)
                            options: [
                                { label: "0°", value: 0 },
                                { label: "90°", value: 1 },
                                { label: "180°", value: 2 },
                                { label: "270°", value: 3 }
                            ]
                            onPicked: (v) => view.setMonitor(String(monWrap.modelData.name), Number(monWrap.modelData.scale), Number(v))
                        }
                    }
                }

                GroupLabel { text: "BRIGHTNESS & COLOR" }
                SliderCard {
                    visible: !!view.brightness.available
                    icon: "\ue518"
                    label: "Brightness"
                    desc: String(view.brightness.device || "")
                    value: Number(view.brightness.percent ?? 100)
                    minVal: 1
                    maxVal: 100
                    stepSize: 1
                    suffix: "%"
                    onMoved: (v) => view.setBrightness(Math.round(v))
                    onCommitted: (v) => {
                        view.setBrightness(Math.round(v))
                        view.flashStatus("Brightness → " + Math.round(v) + "%")
                    }
                }
                ToggleCard { icon: "\ue51c"; label: "Night Light"; desc: ""; checked: view.nightLightEnabled; onToggled: view.toggleNightLight() }

                GroupLabel { text: "DPMS" }
                ToggleCard { icon: "\ue323"; label: "Mouse Wakes Display"; desc: ""; checked: !!view.look.mouse_move_enables_dpms; onToggled: view.setLook("mouse_move_enables_dpms", !view.look.mouse_move_enables_dpms) }
                ToggleCard { icon: "\ue312"; label: "Key Wakes Display"; desc: ""; checked: !!view.look.key_press_enables_dpms; onToggled: view.setLook("key_press_enables_dpms", !view.look.key_press_enables_dpms) }
            }

            // 5. INPUT & TOUCHPAD
            Column {
                id: inputCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "input"

                GroupLabel { text: "MOUSE" }
                SliderCard {
                    icon: "\ue323"
                    label: "Sensitivity"
                    desc: ""
                    value: Number(view.inputCfg.sensitivity ?? 0)
                    minVal: -1.0
                    maxVal: 1.0
                    stepSize: 0.05
                    isFloat: true
                    onMoved: (v) => view.inputCfg = Object.assign({}, view.inputCfg, { sensitivity: v })
                    onCommitted: (v) => view.setInput("sensitivity", v)
                }
                ChoiceCard {
                    icon: "\ue9e4"
                    label: "Acceleration"
                    desc: ""
                    selectedValue: String(view.inputCfg.accel_profile ?? "")
                    options: [
                        { label: "Default", value: "" },
                        { label: "Flat", value: "flat" },
                        { label: "Adaptive", value: "adaptive" }
                    ]
                    onPicked: (v) => view.setInput("accel_profile", String(v))
                }
                ChoiceCard {
                    icon: "\ue323"
                    label: "Focus Follows Mouse"
                    desc: ""
                    selectedValue: Number(view.inputCfg.follow_mouse ?? 1)
                    options: [
                        { label: "Click", value: 0 },
                        { label: "Follow", value: 1 },
                        { label: "Loose", value: 2 },
                        { label: "Separate", value: 3 }
                    ]
                    onPicked: (v) => view.setInput("follow_mouse", Number(v))
                }
                ToggleCard { icon: "\ue8d4"; label: "Natural Scroll"; desc: "Mouse"; checked: !!view.inputCfg.natural_scroll; onToggled: view.setInput("natural_scroll", !view.inputCfg.natural_scroll) }

                GroupLabel { text: "TOUCHPAD" }
                ToggleCard { icon: "\ue324"; label: "Natural Scroll"; desc: ""; checked: !!view.inputCfg.touchpad_natural_scroll; onToggled: view.setInput("touchpad_natural_scroll", !view.inputCfg.touchpad_natural_scroll) }
                ToggleCard { icon: "\ue324"; label: "Tap to Click"; desc: ""; checked: !!view.inputCfg.touchpad_tap_to_click; onToggled: view.setInput("touchpad_tap_to_click", !view.inputCfg.touchpad_tap_to_click) }
                ToggleCard { icon: "\ue312"; label: "Disable While Typing"; desc: ""; checked: !!view.inputCfg.touchpad_dwt; onToggled: view.setInput("touchpad_dwt", !view.inputCfg.touchpad_dwt) }
                ToggleCard { icon: "\ue324"; label: "Clickfinger"; desc: "2-finger right, 3-finger middle"; checked: !!view.inputCfg.touchpad_clickfinger; onToggled: view.setInput("touchpad_clickfinger", !view.inputCfg.touchpad_clickfinger) }
                ToggleCard { icon: "\ue323"; label: "Middle Emulation"; desc: "Left + right = middle click"; checked: !!view.inputCfg.touchpad_middle_emulation; onToggled: view.setInput("touchpad_middle_emulation", !view.inputCfg.touchpad_middle_emulation) }
                SliderCard {
                    icon: "\ue9e4"
                    label: "Scroll Speed"
                    desc: "Touchpad factor"
                    value: Number(view.inputCfg.touchpad_scroll_factor ?? 1.0)
                    minVal: 0.2
                    maxVal: 2.5
                    stepSize: 0.05
                    isFloat: true
                    suffix: "×"
                    onMoved: (v) => view.inputCfg = Object.assign({}, view.inputCfg, { touchpad_scroll_factor: v })
                    onCommitted: (v) => view.setInput("touchpad_scroll_factor", v)
                }

                GroupLabel { text: "KEYBOARD" }
                ChoiceCard {
                    icon: "\ue312"
                    label: "Layout"
                    desc: ""
                    selectedValue: String(view.inputCfg.kb_layout ?? "us")
                    options: [
                        { label: "US", value: "us" },
                        { label: "UK", value: "gb" },
                        { label: "IN", value: "in" },
                        { label: "DE", value: "de" },
                        { label: "FR", value: "fr" },
                        { label: "ES", value: "es" },
                        { label: "IT", value: "it" },
                        { label: "PT", value: "pt" },
                        { label: "JP", value: "jp" },
                        { label: "RU", value: "ru" }
                    ]
                    onPicked: (v) => view.setInput("kb_layout", String(v))
                }
                StepperCard { icon: "\ue9e4"; label: "Repeat Rate"; desc: ""; value: Number(view.inputCfg.repeat_rate ?? 25); minVal: 10; maxVal: 80; stepSize: 5; suffix: "/s"; onUpdated: (v) => view.setInput("repeat_rate", v) }
                StepperCard { icon: "\ue855"; label: "Repeat Delay"; desc: ""; value: Number(view.inputCfg.repeat_delay ?? 600); minVal: 150; maxVal: 1000; stepSize: 50; suffix: "ms"; onUpdated: (v) => view.setInput("repeat_delay", v) }
            }

            // 6. AUDIO & NETWORK
            Column {
                id: audioCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "audio"

                GroupLabel { text: "AUDIO" }
                SliderCard {
                    icon: view.audio.sinkMuted ? "\ue04f" : "\ue050"
                    label: "Output Volume"
                    desc: ""
                    value: Number(view.audio.sinkVolume ?? 0)
                    minVal: 0
                    maxVal: 150
                    stepSize: 1
                    suffix: "%"
                    onMoved: (v) => view.setAudioVol("sink", Math.round(v))
                    onCommitted: (v) => {
                        view.setAudioVol("sink", Math.round(v))
                        view.flashStatus("Output → " + Math.round(v) + "%")
                    }
                }
                ToggleCard { icon: view.audio.sinkMuted ? "\ue04f" : "\ue050"; label: "Mute Speakers"; desc: ""; checked: !!view.audio.sinkMuted; onToggled: view.setAudioMute("sink", !view.audio.sinkMuted) }
                SliderCard {
                    icon: view.audio.sourceMuted ? "\ue02b" : "\ue029"
                    label: "Microphone Volume"
                    desc: ""
                    value: Number(view.audio.sourceVolume ?? 0)
                    minVal: 0
                    maxVal: 150
                    stepSize: 1
                    suffix: "%"
                    onMoved: (v) => view.setAudioVol("source", Math.round(v))
                    onCommitted: (v) => {
                        view.setAudioVol("source", Math.round(v))
                        view.flashStatus("Mic → " + Math.round(v) + "%")
                    }
                }
                ToggleCard { icon: view.audio.sourceMuted ? "\ue02b" : "\ue029"; label: "Mute Microphone"; desc: ""; checked: !!view.audio.sourceMuted; onToggled: view.setAudioMute("source", !view.audio.sourceMuted) }

                GroupLabel { text: "CONNECTIVITY" }
                ToggleCard {
                    icon: view.radios.wifi ? "\ue63e" : "\ue648"
                    label: "Wi-Fi"
                    desc: view.radios.wifi
                        ? ((view.radios.wifiSsid && view.radios.wifiSsid.length > 0) ? view.radios.wifiSsid : "Disconnected")
                        : "Off"
                    checked: !!view.radios.wifi
                    onToggled: view.setRadio("wifi", !view.radios.wifi)
                }
                ToggleCard {
                    icon: view.radios.bluetooth ? "\ue1a7" : "\ue1a9"
                    label: "Bluetooth"
                    desc: view.radios.bluetooth ? "On" : "Off"
                    checked: !!view.radios.bluetooth
                    onToggled: view.setRadio("bluetooth", !view.radios.bluetooth)
                }

                Rectangle {
                    width: audioCol.width
                    height: 60
                    radius: 14
                    color: tsHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14) : Colors.surfaceAlt
                    border.width: 1
                    border.color: tsHover.hovered ? Colors.primary : Colors.border
                    HoverHandler { id: tsHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.openPanel("tailscale")
                    }
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        IconBadge { anchors.verticalCenter: parent.verticalCenter; icon: "\ue62f" }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text { text: "Tailscale"; font.family: "Rubik"; font.weight: Font.Medium; font.pixelSize: 13; color: Colors.text }
                            Text { text: "Super + Ctrl + I"; font.family: "Rubik"; font.pixelSize: 11; color: Colors.textMuted; opacity: 0.78 }
                        }
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\ue89e"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 17
                        color: Colors.primary
                    }
                }
            }

            // 7. GENERAL & POWER
            Column {
                id: sysCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "system"

                GroupLabel { text: "TOGGLES" }
                ToggleCard { icon: "\ue7f6"; label: "Do Not Disturb"; desc: ""; checked: view.dndEnabled; onToggled: view.toggleDnd() }
                ToggleCard { icon: "\uefef"; label: "Caffeine"; desc: "Keep awake"; checked: view.caffeineEnabled; onToggled: view.toggleCaffeine() }
                ToggleCard { icon: "\ue51c"; label: "Night Light"; desc: ""; checked: view.nightLightEnabled; onToggled: view.toggleNightLight() }
                ToggleCard { icon: "\ue038"; label: "Animations"; desc: ""; checked: !!view.look.animations; onToggled: view.setLook("animations", !view.look.animations) }

                GroupLabel { text: "AUTO-LOCK & IDLE" }
                ToggleCard {
                    icon: "\ue897"
                    label: "Auto-Lock"
                    desc: ""
                    checked: !!view.autoLock.lock_enabled
                    onToggled: view.setAutoLock("lock_enabled", !view.autoLock.lock_enabled)
                }
                ChoiceCard {
                    visible: !!view.autoLock.lock_enabled
                    icon: "\ue8b5"
                    label: "Lock After"
                    desc: ""
                    selectedValue: Number(view.autoLock.lock_timeout ?? 180)
                    options: [
                        { label: "30s", value: 30 },
                        { label: "1m",  value: 60 },
                        { label: "2m",  value: 120 },
                        { label: "3m",  value: 180 },
                        { label: "5m",  value: 300 },
                        { label: "10m", value: 600 },
                        { label: "15m", value: 900 },
                        { label: "30m", value: 1800 }
                    ]
                    onPicked: (v) => view.setAutoLock("lock_timeout", Number(v))
                }
                ToggleCard {
                    icon: "\ue30a"
                    label: "Display Off (DPMS)"
                    desc: ""
                    checked: !!view.autoLock.dpms_enabled
                    onToggled: view.setAutoLock("dpms_enabled", !view.autoLock.dpms_enabled)
                }
                ChoiceCard {
                    visible: !!view.autoLock.dpms_enabled
                    icon: "\ue425"
                    label: "Display Off After"
                    desc: ""
                    selectedValue: Number(view.autoLock.dpms_timeout ?? 210)
                    options: [
                        { label: "30s",  value: 30 },
                        { label: "1m",   value: 60 },
                        { label: "2m",   value: 120 },
                        { label: "3.5m", value: 210 },
                        { label: "5m",   value: 300 },
                        { label: "10m",  value: 600 },
                        { label: "15m",  value: 900 },
                        { label: "30m",  value: 1800 }
                    ]
                    onPicked: (v) => view.setAutoLock("dpms_timeout", Number(v))
                }
                ToggleCard {
                    icon: "\uef44"
                    label: "Auto-Suspend"
                    desc: ""
                    checked: !!view.autoLock.suspend_enabled
                    onToggled: view.setAutoLock("suspend_enabled", !view.autoLock.suspend_enabled)
                }
                ChoiceCard {
                    visible: !!view.autoLock.suspend_enabled
                    icon: "\ue855"
                    label: "Suspend After"
                    desc: ""
                    selectedValue: Number(view.autoLock.suspend_timeout ?? 900)
                    options: [
                        { label: "5m",  value: 300 },
                        { label: "10m", value: 600 },
                        { label: "15m", value: 900 },
                        { label: "30m", value: 1800 },
                        { label: "45m", value: 2700 },
                        { label: "1h",  value: 3600 }
                    ]
                    onPicked: (v) => view.setAutoLock("suspend_timeout", Number(v))
                }
                ToggleCard {
                    icon: "\ue0c8"
                    label: "Respect Inhibitors"
                    desc: "Fullscreen apps pause idle"
                    checked: !!view.autoLock.respect_inhibitors
                    onToggled: view.setAutoLock("respect_inhibitors", !view.autoLock.respect_inhibitors)
                }

                GroupLabel { text: "POWER PROFILE" }
                Row {
                    width: sysCol.width
                    height: 82
                    spacing: 10

                    Repeater {
                        model: [
                            { key: "battery",     label: "Power Saver", sub: "Cool & quiet",  icon: "\uea35", prof: PowerProfile.PowerSaver },
                            { key: "balanced",    label: "Balanced",    sub: "Default",       icon: "\uef4e", prof: PowerProfile.Balanced },
                            { key: "performance", label: "Performance", sub: "Max clocks",    icon: "\uea0b", prof: PowerProfile.Performance }
                        ]
                        delegate: Rectangle {
                            id: ppCard
                            required property var modelData
                            readonly property bool isSel: view.powerProfileKey() === ppCard.modelData.key
                            width: (sysCol.width - 20) / 3
                            height: 82
                            radius: 15
                            color: isSel
                                ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.2)
                                : (ppHover.hovered ? Colors.border : Colors.surfaceAlt)
                            border.width: 1
                            border.color: isSel ? Colors.primary : Colors.border
                            Behavior on color { ColorAnimation { duration: 130 } }
                            HoverHandler { id: ppHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    PowerProfiles.profile = ppCard.modelData.prof
                                    view.flashStatus("Power → " + ppCard.modelData.label)
                                }
                            }
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                Text {
                                    text: ppCard.modelData.icon
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 22
                                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                    color: ppCard.isSel ? Colors.primary : Colors.textMuted
                                }
                                Text {
                                    text: ppCard.modelData.label
                                    font.family: "Rubik"
                                    font.weight: ppCard.isSel ? Font.Bold : Font.Medium
                                    font.pixelSize: 13
                                    color: ppCard.isSel ? Colors.primary : Colors.text
                                }
                                Text {
                                    text: ppCard.modelData.sub
                                    font.family: "Rubik"
                                    font.pixelSize: 10
                                    color: Colors.textMuted
                                    opacity: 0.78
                                }
                            }
                        }
                    }
                }

                GroupLabel { text: "BATTERY STATUS" }
                Rectangle {
                    visible: Number(view.sysInfo.batteryPct) >= 0
                    width: sysCol.width
                    height: 68
                    radius: 14
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        IconBadge { anchors.verticalCenter: parent.verticalCenter; icon: "\ue1a4" }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                text: view.sysInfo.batteryPct + "% · " + (view.sysInfo.batteryStatus || "Battery")
                                font.family: "Rubik"
                                font.weight: Font.Bold
                                font.pixelSize: 14
                                color: Colors.text
                            }
                            Text {
                                text: "Uptime: " + (view.sysInfo.uptime || "—")
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: Colors.textMuted
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 240
                        height: 10
                        radius: 5
                        color: Colors.background
                        Rectangle {
                            width: Math.max(8, parent.width * Math.max(0, Math.min(1, Number(view.sysInfo.batteryPct) / 100)))
                            height: parent.height
                            radius: 5
                            color: Number(view.sysInfo.batteryPct) <= 20 ? "#f38ba8" : Colors.primary
                        }
                    }
                }
            }

            // 8. DEFAULT APPS
            Column {
                id: defCol
                width: contentScroll.width
                spacing: 8
                visible: view.searchQuery.length === 0 && view.section === "defaults"

                GroupLabel { text: "DEFAULT HANDLERS" }
                Repeater {
                    model: view.categories
                    delegate: Rectangle {
                        id: catCard
                        required property var modelData
                        readonly property bool isExp: view.expandedCat === catCard.modelData.key
                        readonly property var cands: catCard.modelData.candidates || []
                        readonly property int gridRows: Math.max(1, Math.ceil(cands.length / 2))
                        visible: cands.length > 0 || (catCard.modelData.current && catCard.modelData.current.length > 0)

                        width: defCol.width
                        height: isExp ? (54 + gridRows * 36 + Math.max(0, gridRows - 1) * 6 + 14) : 54
                        radius: 14
                        clip: true
                        color: Colors.surfaceAlt
                        border.width: 1
                        border.color: isExp ? Colors.primary : (catHover.hovered ? Colors.secondary : Colors.border)
                        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        Item {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 54
                            HoverHandler { id: catHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.expandedCat = catCard.isExp ? "" : catCard.modelData.key
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12
                                IconBadge { anchors.verticalCenter: parent.verticalCenter; icon: String(catCard.modelData.icon ?? "\ue5c3") }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(catCard.modelData.label ?? "")
                                    font.family: "Rubik"
                                    font.weight: Font.Medium
                                    font.pixelSize: 13
                                    color: Colors.text
                                }
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 28
                                    width: Math.min(curLbl.implicitWidth + 20, 280)
                                    radius: 9
                                    color: Colors.background
                                    border.width: 1
                                    border.color: catCard.isExp ? Colors.primary : Colors.border
                                    Text {
                                        id: curLbl
                                        anchors.centerIn: parent
                                        width: Math.min(implicitWidth, 260)
                                        elide: Text.ElideRight
                                        text: String(catCard.modelData.currentName ?? "Not set")
                                        font.family: "Rubik"
                                        font.weight: Font.Medium
                                        font.pixelSize: 12
                                        color: Colors.secondary
                                    }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: catCard.isExp ? "\ue5ce" : "\ue5cf"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 18
                                    color: Colors.textMuted
                                }
                            }
                        }

                        Grid {
                            anchors.top: parent.top
                            anchors.topMargin: 56
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            columns: 2
                            columnSpacing: 6
                            rowSpacing: 6
                            opacity: catCard.isExp ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 140 } }

                            Repeater {
                                model: catCard.cands
                                delegate: Rectangle {
                                    id: candChip
                                    required property var modelData
                                    readonly property bool isCur: catCard.modelData.current === candChip.modelData.desktop
                                    width: (catCard.width - 34) / 2
                                    height: 36
                                    radius: 10
                                    color: isCur
                                        ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                                        : (candHover.hovered ? Colors.border : Colors.background)
                                    border.width: 1
                                    border.color: isCur ? Colors.primary : (candHover.hovered ? Colors.secondary : Colors.border)
                                    HoverHandler { id: candHover }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: view.setDefaultApp(catCard.modelData.key, candChip.modelData.desktop, candChip.modelData.name)
                                    }
                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 12
                                        anchors.right: checkIc.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: String(candChip.modelData.name ?? "")
                                        font.family: "Rubik"
                                        font.weight: candChip.isCur ? Font.Bold : Font.Normal
                                        font.pixelSize: 12
                                        color: candChip.isCur ? Colors.primary : Colors.text
                                    }
                                    Text {
                                        id: checkIc
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: candChip.isCur
                                        text: "\ue5ca"
                                        font.family: "Material Symbols Rounded"
                                        font.pixelSize: 16
                                        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                        color: Colors.primary
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 9. SHORTCUTS & TOOLS
            Column {
                id: toolsCol
                width: contentScroll.width
                spacing: 10
                visible: view.searchQuery.length === 0 && view.section === "tools"

                GroupLabel { text: "PANELS" }
                Grid {
                    width: toolsCol.width
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        model: [
                            { mode: "keybinds",     label: "Keyboard Shortcuts", hint: "Super + Ctrl + K", icon: "\ue312" },
                            { mode: "clipboard",    label: "Clipboard History",  hint: "Super + Ctrl + V", icon: "\ue14f" },
                            { mode: "tailscale",    label: "Tailscale Network",  hint: "Super + Ctrl + I", icon: "\ue62f" },
                            { mode: "notifs",       label: "Notifications",      hint: "Super + Ctrl + N", icon: "\ue7f4" },
                            { mode: "resources",    label: "Resource Monitor",   hint: "Super + Ctrl + R", icon: "\ue8e5" },
                            { mode: "todo",         label: "Todo & Timer",       hint: "Super + Ctrl + L", icon: "\ue855" },
                            { mode: "wallpaper",    label: "Wallpaper Picker",   hint: "Dynamic Island",   icon: "\ue1bc" },
                            { mode: "theme",        label: "Theme Switcher",     hint: "Dynamic Island",   icon: "\ue40a" },
                            { mode: "powerprofile", label: "Power Profiles",     hint: "Dynamic Island",   icon: "\uea0b" },
                            { mode: "calendar",     label: "Calendar",           hint: "Dynamic Island",   icon: "\ue878" }
                        ]
                        delegate: Rectangle {
                            id: tCard
                            required property var modelData
                            width: (toolsCol.width - 10) / 2
                            height: 64
                            radius: 14
                            color: tcHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14) : Colors.surfaceAlt
                            border.width: 1
                            border.color: tcHover.hovered ? Colors.primary : Colors.border
                            HoverHandler { id: tcHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.openPanel(tCard.modelData.mode)
                            }
                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12
                                IconBadge { badgeSize: 36; anchors.verticalCenter: parent.verticalCenter; icon: tCard.modelData.icon }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    Text { text: tCard.modelData.label; font.family: "Rubik"; font.weight: Font.Medium; font.pixelSize: 13; color: Colors.text }
                                    Text { text: tCard.modelData.hint; font.family: "Rubik"; font.pixelSize: 11; color: Colors.secondary; opacity: 0.85 }
                                }
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\ue89e"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 16
                                color: Colors.textMuted
                            }
                        }
                    }
                }

                GroupLabel { text: "QUICK ACTIONS" }
                Grid {
                    width: toolsCol.width
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        model: [
                            { key: "reload",   label: "Reload Hyprland",   icon: "\ue5d5" },
                            { key: "clip",     label: "Clear Clipboard",   icon: "\ue0b8" },
                            { key: "sync",     label: "Sync Themes",       icon: "\ue40a" },
                            { key: "copyinfo", label: "Copy System Info",  icon: "\ue14d" }
                        ]
                        delegate: Rectangle {
                            id: actBtn
                            required property var modelData
                            width: (toolsCol.width - 10) / 2
                            height: 48
                            radius: 13
                            color: actHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16) : Colors.surfaceAlt
                            border.width: 1
                            border.color: actHover.hovered ? Colors.primary : Colors.border
                            HoverHandler { id: actHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (actBtn.modelData.key === "reload") {
                                        Quickshell.execDetached(["hyprctl", "reload"])
                                        view.flashStatus("Hyprland reloaded")
                                    } else if (actBtn.modelData.key === "clip") {
                                        Quickshell.execDetached([
                                            "/bin/sh", "-c",
                                            "s=\"$HOME/.config/quickshell/scripts/clipboard-action.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/clipboard-action.py\"; exec python3 \"$s\" clear"
                                        ])
                                        view.flashStatus("Clipboard cleared")
                                    } else if (actBtn.modelData.key === "sync") {
                                        Quickshell.execDetached([
                                            "/bin/sh", "-c",
                                            "s=\"$HOME/.config/quickshell/scripts/sync-themes.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/sync-themes.py\"; exec python3 \"$s\""
                                        ])
                                        view.flashStatus("Themes synced")
                                    } else {
                                        view.copySysInfo()
                                    }
                                }
                            }
                            Row {
                                anchors.centerIn: parent
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: actBtn.modelData.icon
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 17
                                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                    color: Colors.primary
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: actBtn.modelData.label
                                    font.family: "Rubik"
                                    font.weight: Font.Medium
                                    font.pixelSize: 13
                                    color: Colors.text
                                }
                            }
                        }
                    }
                }
            }

            // 10. ABOUT
            Column {
                id: aboutCol
                width: contentScroll.width
                spacing: 10
                visible: view.searchQuery.length === 0 && view.section === "about"

                Rectangle {
                    width: aboutCol.width
                    height: 112
                    radius: 18
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 18

                        Rectangle {
                            width: 64; height: 64; radius: 18
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                            border.width: 1
                            border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.4)
                            Text {
                                anchors.centerIn: parent
                                text: "\ue31e"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 32
                                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                                color: Colors.primary
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Text {
                                text: view.sysInfo.hostname || "Arch"
                                font.family: "Gabarito"
                                font.weight: Font.ExtraBold
                                font.pixelSize: 22
                                color: Colors.text
                            }
                            Text {
                                text: (view.sysInfo.os || "Arch Linux") + "  ·  Hyprland " + (view.sysInfo.hyprVersion || "")
                                font.family: "Rubik"
                                font.weight: Font.Medium
                                font.pixelSize: 13
                                color: Colors.secondary
                            }
                            Text {
                                text: "Kernel " + (view.sysInfo.kernel || "—") + "  ·  Uptime " + (view.sysInfo.uptime || "—")
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: Colors.textMuted
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        height: 36
                        width: cpLbl.implicitWidth + 42
                        radius: 11
                        color: cpHover.hovered ? Colors.primary : Colors.background
                        border.width: 1
                        border.color: cpHover.hovered ? Colors.primary : Colors.border
                        HoverHandler { id: cpHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.copySysInfo()
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\ue14d"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 15
                                color: cpHover.hovered ? Colors.onprimary : Colors.primary
                            }
                            Text {
                                id: cpLbl
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Copy Info"
                                font.family: "Rubik"
                                font.weight: Font.Bold
                                font.pixelSize: 12
                                color: cpHover.hovered ? Colors.onprimary : Colors.text
                            }
                        }
                    }
                }

                // Memory & Disk visual cards
                Row {
                    width: aboutCol.width
                    spacing: 10

                    Repeater {
                        model: [
                            { icon: "\ue322", title: "Memory (RAM)", detail: view.sysInfo.memUsedGb + " / " + view.sysInfo.memTotalGb + " GiB", pct: Number(view.sysInfo.memPct ?? 0) },
                            { icon: "\ue1db", title: "Storage (/)",  detail: view.sysInfo.diskUsedGb + " / " + view.sysInfo.diskTotalGb + " GiB", pct: Number(view.sysInfo.diskPct ?? 0) }
                        ]
                        delegate: Rectangle {
                            id: statCard
                            required property var modelData
                            width: (aboutCol.width - 10) / 2
                            height: 92
                            radius: 16
                            color: Colors.surfaceAlt
                            border.width: 1
                            border.color: Colors.border

                            Column {
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 10

                                Row {
                                    width: parent.width
                                    spacing: 10
                                    IconBadge { badgeSize: 30; icon: statCard.modelData.icon }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Text { text: statCard.modelData.title; font.family: "Rubik"; font.weight: Font.Bold; font.pixelSize: 13; color: Colors.text }
                                        Text { text: statCard.modelData.detail; font.family: "Rubik"; font.pixelSize: 11; color: Colors.textMuted }
                                    }
                                    Item { width: 1; height: 1 }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 8
                                    radius: 4
                                    color: Colors.background
                                    Rectangle {
                                        width: Math.max(8, parent.width * Math.max(0, Math.min(1, statCard.modelData.pct / 100)))
                                        height: parent.height
                                        radius: 4
                                        color: statCard.modelData.pct > 85 ? "#f38ba8" : Colors.primary
                                    }
                                }
                            }

                            Text {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 18
                                anchors.rightMargin: 18
                                text: statCard.modelData.pct + "%"
                                font.family: "Rubik"
                                font.weight: Font.Bold
                                font.pixelSize: 14
                                color: Colors.primary
                            }
                        }
                    }
                }

                GroupLabel { text: "SYSTEM" }
                Rectangle {
                    width: aboutCol.width
                    height: specCol.implicitHeight + 16
                    radius: 16
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Column {
                        id: specCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 2

                        Repeater {
                            model: [
                                { k: "Processor",      v: view.sysInfo.cpu || "—" },
                                { k: "Graphics",       v: view.sysInfo.gpu || "—" },
                                { k: "Display",        v: view.monitors.length > 0 ? (view.monitors[0].name + " · " + view.monitors[0].width + "×" + view.monitors[0].height + " @ " + Number(view.monitors[0].refreshRate).toFixed(2) + " Hz") : "—" },
                                { k: "Window Manager", v: "Hyprland " + (view.sysInfo.hyprVersion || "") + " (" + (view.look.layout || "dwindle") + ")" },
                                { k: "Shell",          v: "Quickshell (Dynamic Island)" },
                                { k: "Operating Sys",  v: view.sysInfo.os || "Arch Linux" },
                                { k: "Kernel",         v: view.sysInfo.kernel || "—" },
                                { k: "System Font",    v: view.gsettings.fontName || "—" },
                                { k: "Battery",        v: Number(view.sysInfo.batteryPct) >= 0 ? (view.sysInfo.batteryPct + "% (" + view.sysInfo.batteryStatus + ")") : "AC / Desktop" }
                            ]
                            delegate: Rectangle {
                                id: spRow
                                required property var modelData
                                width: specCol.width
                                height: 34
                                radius: 8
                                color: "transparent"

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 150
                                    text: spRow.modelData.k
                                    font.family: "Rubik"
                                    font.weight: Font.Medium
                                    font.pixelSize: 12
                                    color: Colors.textMuted
                                }

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 168
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: String(spRow.modelData.v)
                                    font.family: "Rubik"
                                    font.weight: Font.Medium
                                    font.pixelSize: 12
                                    color: Colors.text
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
