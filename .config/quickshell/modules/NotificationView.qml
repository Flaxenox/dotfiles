pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import ".."

Item {
    id: view

    property bool active: false
    property bool hovered: false
    property var notification: null
    property int queueCount: 0
    readonly property bool replyFocused: replyInput.activeFocus

    signal dismissCurrent()
    signal invokeAction(var action)

    readonly property var rawActions: view.notification?.actions ?? []
    readonly property var defaultAction: {
        for (let i = 0; i < rawActions.length; i++) {
            if (rawActions[i]?.identifier === "default")
                return rawActions[i]
        }
        return null
    }
    readonly property var actionsList: {
        const out = []
        for (let i = 0; i < rawActions.length; i++) {
            const a = rawActions[i]
            if (a && String(a.text ?? "").trim().length > 0)
                out.push(a)
        }
        return out
    }
    // Frozen plain-value snapshot so the notification keeps its text, icon, and
    // geometry intact while fading out and morphing back into the pill.
    property string snapSummary: ""
    property string snapAppName: ""
    property string snapBody: ""
    property string snapImgSource: ""
    property string snapAppIconName: ""
    property bool snapCritical: false
    property bool snapHasActions: false
    property var snapActionTexts: []
    property bool snapHasReply: false
    property string snapReplyPlaceholder: ""
    property real snapCardW: 410
    property real snapCardH: 62

    onNotificationChanged: {
        const n = view.notification
        if (!n)
            return
        const raw = n.actions ?? []
        const acts = []
        for (let i = 0; i < raw.length; i++) {
            const t = String(raw[i]?.text ?? "").trim()
            if (t.length > 0)
                acts.push(t)
        }
        view.snapSummary = view.cleanText(n.summary)
        view.snapAppName = String(n.appName ?? "")
        view.snapBody = view.cleanText(n.body)
        view.snapImgSource = String(n.image ?? "")
        view.snapAppIconName = String(n.appIcon ?? "")
        view.snapCritical = n.urgency === NotificationUrgency.Critical
        view.snapHasActions = acts.length > 0
        view.snapActionTexts = acts
        view.snapHasReply = n.hasInlineReply ?? false
        view.snapReplyPlaceholder = String(n.inlineReplyPlaceholder ?? "")
        Qt.callLater(() => {
            if (view.notification) {
                view.snapCardW = view.liveCardW
                view.snapCardH = view.liveCardH
            }
        })
    }

    readonly property bool liveHasActions: actionsList.length > 0
    readonly property bool liveHasReply: view.notification?.hasInlineReply ?? false
    readonly property real liveCardW: (view.liveHasActions || view.liveHasReply) ? 450 : 410
    readonly property real liveCardH: Math.min(Math.max(62, contentCol.implicitHeight + 24), 290)
    onLiveCardWChanged: { if (view.notification) view.snapCardW = view.liveCardW }
    onLiveCardHChanged: { if (view.notification) view.snapCardH = view.liveCardH }

    readonly property bool hasActions: view.notification ? view.liveHasActions : view.snapHasActions
    readonly property bool hasReply: view.notification ? view.liveHasReply : view.snapHasReply
    readonly property bool isCritical: view.notification ? (view.notification.urgency === NotificationUrgency.Critical) : view.snapCritical
    readonly property string displaySummary: view.notification ? view.cleanText(view.notification.summary) : view.snapSummary
    readonly property string displayAppName: view.notification ? String(view.notification.appName ?? "") : view.snapAppName
    readonly property string displayBody: view.notification ? view.cleanText(view.notification.body) : view.snapBody
    readonly property string displayImgSource: view.notification ? String(view.notification.image ?? "") : view.snapImgSource
    readonly property string displayAppIconName: view.notification ? String(view.notification.appIcon ?? "") : view.snapAppIconName
    readonly property string displayReplyPlaceholder: view.notification ? String(view.notification.inlineReplyPlaceholder ?? "") : view.snapReplyPlaceholder
    readonly property var displayActionsModel: view.notification ? view.actionsList : view.snapActionTexts
    readonly property real cardW: view.notification ? view.liveCardW : view.snapCardW
    readonly property real cardH: view.notification ? view.liveCardH : view.snapCardH

    // Declarative category table for monochrome Material Symbols Rounded icons.
    // To add an app, drop its name or icon hint into the matching category's `match` regex.
    readonly property var iconCategories: [
        // Media capture & failure states
        { name: "recording",  glyph: "\ue04b", match: /\b(screen\s*record|gpu-screen-recorder|wf-recorder|obs|kooha|record|video-x-generic)\b/ },
        { name: "screenshot", glyph: "\uf056", match: /\b(screenshot|grim|slurp|flameshot|hyprshot|spectacle|satty|swappy)\b/ },

        // Communication
        { name: "chat",       glyph: "\ue0bf", match: /\b(discord|vesktop|armcord|webcord|telegram|signal|slack|element|matrix|whatsapp|teams|revolt|guilded|chat|message|forum|im)\b/ },
        { name: "email",      glyph: "\ue158", match: /\b(thunderbird|geary|mailspring|outlook|gmail|protonmail|betterbird|kmail|mail|email)\b/ },

        // Browser
        { name: "browser",    glyph: "\ue80b", match: /\b(helium|chromium|chrome|firefox|librewolf|floorp|waterfox|zen|brave|vivaldi|opera|edge|epiphany|arc|browser)\b/ },

        // Terminal & development
        { name: "terminal",   glyph: "\ueb8e", match: /\b(kitty|alacritty|foot|ghostty|wezterm|konsole|xterm|gnome-terminal|tilix|terminal|shell|bash|zsh|fish)\b/ },
        { name: "code",       glyph: "\ue86f", match: /\b(vscode|code|vscodium|codium|neovim|nvim|vim|emacs|cursor|zed|jetbrains|idea|pycharm|clion|rustrover|git|github|gitlab|compile|build)\b/ },

        // Audio & media
        { name: "mic",        glyph: "\ue029", match: /\b(mic|microphone|input)\b/ },
        { name: "audioMuted", glyph: "\ue04f", match: /\b(muted|volume-off|audio-volume-muted)\b/ },
        { name: "audio",      glyph: "\ue050", match: /\b(volume|audio|pipewire|pulseaudio|wpctl|sound|speaker)\b/ },
        { name: "headphones", glyph: "\uf01f", match: /\b(headset|headphone|earbud|airpod)\b/ },
        { name: "music",      glyph: "\ue405", match: /\b(spotify|rhythmbox|mpd|cantata|cmus|audacious|clementine|strawberry|tidal|deezer|music)\b/ },
        { name: "video",      glyph: "\ue02c", match: /\b(mpv|vlc|celluloid|jellyfin|kodi|haruna|totem|video|movie)\b/ },

        // Connectivity
        { name: "bluetooth",  glyph: "\ue1a7", match: /\b(bluetooth|bluez|blueman)\b/ },
        { name: "network",    glyph: "\ue63e", match: /\b(network|networkmanager|nmcli|wifi|wi-fi|wireguard|tailscale|vpn|ethernet|hotspot)\b/ },

        // Files, downloads & imagery
        { name: "downloads",  glyph: "\uf090", match: /\b(qbittorrent|transmission|deluge|aria2|curl|wget|download|transfer)\b/ },
        { name: "files",      glyph: "\ue2c7", match: /\b(kura|nautilus|dolphin|thunar|nemo|pcmanfm|ranger|yazi|files|folder|archive|zip|tar)\b/ },
        { name: "images",     glyph: "\ue3f4", match: /\b(gimp|inkscape|krita|blender|loupe|feh|imv|sxiv|photo|image)\b/ },

        // Power, battery & display
        { name: "batteryLow", glyph: "\ue19c", match: /\b(battery-low|battery-caution|battery-empty|low battery|critical battery)\b/ },
        { name: "charging",   glyph: "\ue1a3", match: /\b(charging|plugged in|battery-full-charging)\b/ },
        { name: "battery",    glyph: "\ue1a4", match: /\b(battery|upower)\b/ },
        { name: "power",      glyph: "\ue8ac", match: /\b(power|suspend|sleep|shutdown|reboot|poweroff)\b/ },
        { name: "display",    glyph: "\ue1ad", match: /\b(brightness|backlight|night light|hyprsunset)\b/ },

        // Security & updates
        { name: "auth",       glyph: "\ue897", match: /\b(bitwarden|keepass|1password|keyring|polkit|sudo|ssh|gpg|lock)\b/ },
        { name: "security",   glyph: "\ue9e0", match: /\b(firewall|ufw|security|shield|antivirus)\b/ },
        { name: "updates",    glyph: "\ue923", match: /\b(pacman|yay|paru|flatpak|discover|update|upgrade)\b/ },

        // Time & productivity
        { name: "calendar",   glyph: "\ue935", match: /\b(calendar|event)\b/ },
        { name: "alarm",      glyph: "\ue855", match: /\b(alarm|reminder|pomodoro|timer|todo)\b/ },
        { name: "clock",      glyph: "\ue8b5", match: /\b(clock|schedule)\b/ },

        // Appearance, gaming, cloud, docs & devices
        { name: "theme",      glyph: "\ue40a", match: /\b(theme|matugen|palette)\b/ },
        { name: "wallpaper",  glyph: "\ue1bc", match: /\b(wallpaper|awww|swww|hyprpaper)\b/ },
        { name: "games",      glyph: "\ue021", match: /\b(steam|lutris|heroic|prism|minecraft|game|games)\b/ },
        { name: "cloud",      glyph: "\ue2bd", match: /\b(nextcloud|dropbox|syncthing|rclone|onedrive|drive|cloud)\b/ },
        { name: "docs",       glyph: "\ue873", match: /\b(obsidian|libreoffice|okular|zathura|evince|pdf|note|notes|document)\b/ },
        { name: "printer",    glyph: "\ue8ad", match: /\b(cups|print|printer)\b/ },
        { name: "storage",    glyph: "\ue1e0", match: /\b(usb|udiskie|mount|drive|disk|device)\b/ },
        { name: "system",     glyph: "\ue8b8", match: /\b(settings|hyprland|quickshell|system|config)\b/ },

        // Status fallbacks
        { name: "error",      glyph: "\ue000", match: /\b(error|failed|failure|dialog-error|critical)\b/ },
        { name: "warning",    glyph: "\ue002", match: /\b(warn|warning|dialog-warning|alert)\b/ },
        { name: "success",    glyph: "\ue86c", match: /\b(success|complete|completed|done|saved|connected)\b/ },
        { name: "info",       glyph: "\ue88e", match: /\b(info|dialog-information)\b/ }
    ]

    function resolveMaterialIcon(appName: string, appIcon: string, summary: string, img: string): string {
        const a = appName.trim().toLowerCase()
        const s = summary.trim().toLowerCase()
        const key = a + " " + appIcon.trim().toLowerCase() + " " + s
        const all = key + " " + img.trim().toLowerCase()

        // Explicit failure states take priority over category matches
        if (all.includes("qs-record-failed") || (a === "screen record" && s.includes("failed")))
            return "\ue04c" // videocam_off
        if (all.includes("qs-screenshot-failed") || (a === "screenshot" && s.includes("failed")))
            return "\uf1a8" // no_photography

        const cats = view.iconCategories
        for (let i = 0; i < cats.length; i++) {
            if (cats[i].match.test(key))
                return cats[i].glyph
        }

        return "\ue7f4" // notifications
    }

    function cleanText(raw): string {
        return String(raw ?? "")
            .replace(/<[^>]*>/g, "")
            .replace(/&amp;/g, "&")
            .replace(/&lt;/g, "<")
            .replace(/&gt;/g, ">")
            .replace(/&quot;/g, "\"")
            .replace(/&#39;|&apos;/g, "'")
            .trim()
    }

    function clearReply(): void {
        replyInput.text = ""
    }

    function submitReply(): void {
        if (replyInput.text.trim().length > 0 && view.notification) {
            view.notification.sendInlineReply(replyInput.text)
            replyInput.text = ""
            view.dismissCurrent()
        }
    }

    property string pendingFocusAddress: ""

    Timer {
        id: focusWindowTimer
        interval: 40
        repeat: false
        onTriggered: {
            const addr = view.pendingFocusAddress
            view.pendingFocusAddress = ""
            if (addr.length > 0) {
                Quickshell.execDetached([
                    "hyprctl", "dispatch",
                    'hl.dsp.focus({ window = "address:' + addr + '" })'
                ])
            }
        }
    }

    function findMatchingWindowAddress(notif): string {
        if (!notif)
            return ""
        const list = Hyprland.toplevels.values ?? []
        if (list.length === 0)
            return ""

        const norm = (s) => String(s ?? "").toLowerCase().replace(/[^a-z0-9]/g, "")
        const hints = notif.hints ?? ({})
        const hintPid = Number(hints["sender-pid"] ?? hints["pid"] ?? 0)
        const rawEntry = String(notif.desktopEntry ?? hints["desktop-entry"] ?? "").trim().toLowerCase()
        const bareEntry = rawEntry.replace(/^.*\./, "")
        const appName = String(notif.appName ?? "").trim().toLowerCase()
        const appIcon = String(notif.appIcon ?? "").trim().toLowerCase()
        const cleanIcon = (appIcon.includes("/") || appIcon.includes("://")) ? "" : appIcon
        const summary = view.cleanText(notif.summary).toLowerCase()
        const body = view.cleanText(notif.body).toLowerCase()

        const tokens = [rawEntry, bareEntry, appName, cleanIcon]
            .map(norm)
            .filter(t => t.length >= 3)
        const uniqueTokens = tokens.filter((t, i) => tokens.indexOf(t) === i)

        const browserRe = /(brave|chromium|chrome|helium|firefox|librewolf|floorp|waterfox|zen|vivaldi|opera|edge|epiphany|arc)/
        const isBrowserNotif = uniqueTokens.some(t => browserRe.test(t))

        let bestAddr = ""
        let bestScore = 0
        let bestHistory = 999999

        for (let i = 0; i < list.length; i++) {
            const top = list[i]
            if (!top)
                continue
            const ipc = top.lastIpcObject ?? ({})
            const addr = String(ipc["address"] ?? (top.address ? ("0x" + top.address) : "")).trim()
            if (addr.length === 0)
                continue

            const winPid = Number(ipc["pid"] ?? 0)
            const winClasses = [
                String(ipc["class"] ?? ""),
                String(ipc["initialClass"] ?? ""),
                String(top.wayland?.appId ?? "")
            ].map(norm).filter(s => s.length >= 2)
            const winTitle = String(ipc["title"] ?? top.title ?? "").trim().toLowerCase()
            const hist = Number(ipc["focusHistoryID"] ?? 9999)

            let score = 0

            // 1. Exact sender PID match
            if (hintPid > 0 && winPid === hintPid)
                score += 1000

            // 2. Class / appId match
            let classMatched = false
            for (let c = 0; c < winClasses.length && !classMatched; c++) {
                const wc = winClasses[c]
                for (let t = 0; t < uniqueTokens.length; t++) {
                    const tok = uniqueTokens[t]
                    if (wc === tok) {
                        score += 100
                        classMatched = true
                        break
                    } else if (wc.length >= 3 && (wc.includes(tok) || tok.includes(wc))) {
                        score = Math.max(score, 60)
                        classMatched = true
                    }
                }
            }

            // 3. Browser fallback when DesktopEntry says e.g. "chromium-browser" on brave-origin
            if (!classMatched && isBrowserNotif && winClasses.some(wc => browserRe.test(wc)))
                score += 45

            // 4. Title match (great for terminal apps like agy inside kitty, or web tabs)
            if (winTitle.length > 0) {
                if (summary.length >= 3 && winTitle.includes(summary))
                    score += 40
                else if (body.length >= 4 && winTitle.includes(body.slice(0, 24)))
                    score += 20
                if (appName.length >= 3 && winTitle.includes(appName))
                    score += 30
                // Also match short active terminal titles (e.g. "agy") mentioned in summary/body
                const normTitle = winTitle.trim()
                if (normTitle.length >= 3 && (summary.includes(normTitle) || body.includes(normTitle)))
                    score += 25
            }

            if (score > bestScore || (score > 0 && score === bestScore && hist < bestHistory)) {
                bestScore = score
                bestHistory = hist
                bestAddr = addr
            }
        }

        return bestScore >= 25 ? bestAddr : ""
    }

    function handleBodyClick(): void {
        const notif = view.notification
        const hints = notif?.hints ?? ({})
        const viewer = String(hints["qs-media-viewer"] ?? "").trim()
        const mediaPath = String(hints["qs-media-path"] ?? "").trim()
        if ((viewer === "mpv" || viewer === "imv") && mediaPath.length > 0) {
            const cmd = viewer === "imv"
                ? ["imv", "-s", "shrink", mediaPath]
                : ["mpv", mediaPath]
            Quickshell.execDetached(cmd)
            view.dismissCurrent()
            return
        }

        const addr = view.findMatchingWindowAddress(notif)
        if (view.defaultAction) {
            // Invoke default action first so browsers/chat apps switch to the exact tab/channel,
            // then focus the matching Hyprland window (moving to its workspace if needed).
            view.pendingFocusAddress = addr
            if (addr.length > 0)
                focusWindowTimer.restart()
            view.invokeAction(view.defaultAction)
        } else if (addr.length > 0) {
            Quickshell.execDetached([
                "hyprctl", "dispatch",
                'hl.dsp.focus({ window = "address:' + addr + '" })'
            ])
            view.dismissCurrent()
        } else {
            view.dismissCurrent()
        }
    }

    // Left-click opens saved media, focuses source app/window/tab (invoking default action), or dismisses;
    // right-click always dismisses.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton)
                view.dismissCurrent()
            else if (mouse.button === Qt.LeftButton)
                view.handleBodyClick()
        }
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        Row {
            id: topRow
            width: parent.width
            spacing: 10

            // App / notification icon
            Rectangle {
                id: iconBox
                width: 34
                height: 34
                radius: 17
                anchors.top: parent.top
                function isThemeIconPath(p: string): bool {
                    const l = p.toLowerCase()
                    return l.startsWith("image://icon/")
                        || l.includes("/share/icons/")
                        || l.includes("/.icons/")
                        || l.includes("/share/pixmaps/")
                }
                // Terminal notifications (like kitty's OSC 99 / agy) attach the terminal's
                // logo as raw image-data (image://qsimage/...); always show the terminal glyph.
                readonly property bool isTerminalApp: /\b(kitty|alacritty|foot|ghostty|wezterm|konsole|xterm|gnome-terminal|tilix|terminal)\b/.test(
                    (view.displayAppName + " " + view.displayAppIconName).toLowerCase()
                )
                readonly property string imgSource: {
                    if (iconBox.isTerminalApp)
                        return ""
                    const s = view.displayImgSource.trim()
                    if (s === "" || iconBox.isThemeIconPath(s))
                        return ""
                    if (s.startsWith("/"))
                        return "file://" + s
                    return s
                }
                readonly property string appIconName: view.displayAppIconName
                readonly property bool isRecordFailure: iconBox.appIconName.includes("qs-record-failed")
                    || view.displayImgSource.includes("qs-record-failed")
                    || (view.displayAppName.trim().toLowerCase() === "screen record" && view.displaySummary.trim().toLowerCase().includes("failed"))
                readonly property bool isScreenshotFailure: iconBox.appIconName.includes("qs-screenshot-failed")
                    || view.displayImgSource.includes("qs-screenshot-failed")
                    || (view.displayAppName.trim().toLowerCase() === "screenshot" && view.displaySummary.trim().toLowerCase().includes("failed"))
                readonly property bool isMediaFailure: iconBox.isRecordFailure || iconBox.isScreenshotFailure
                readonly property string fileAppIcon: {
                    if (iconBox.isMediaFailure || iconBox.isTerminalApp)
                        return ""
                    const ic = iconBox.appIconName.trim()
                    if (ic === "" || iconBox.isThemeIconPath(ic))
                        return ""
                    if (ic.startsWith("/"))
                        return "file://" + ic
                    if (ic.startsWith("file://"))
                        return ic
                    return ""
                }

                color: (view.isCritical || iconBox.isMediaFailure)
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.16)
                       : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                clip: true

                Image {
                    id: notifImg
                    anchors.fill: parent
                    readonly property string src: iconBox.isMediaFailure
                        ? ""
                        : (iconBox.imgSource !== "" ? iconBox.imgSource : iconBox.fileAppIcon)
                    visible: notifImg.src !== "" && notifImg.status !== Image.Error
                    source: notifImg.src
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    asynchronous: true
                    sourceSize.width: 96
                    sourceSize.height: 96
                }

                Text {
                    anchors.centerIn: parent
                    visible: !notifImg.visible
                    text: view.resolveMaterialIcon(
                        view.displayAppName,
                        iconBox.appIconName,
                        view.displaySummary,
                        view.displayImgSource
                    )
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 20
                    font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                    color: (view.isCritical || iconBox.isMediaFailure)
                           ? "#f38ba8"
                           : Colors.primary
                }
            }

            // Summary + app name + body
            Column {
                id: textCol
                width: parent.width - iconBox.width - 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Row {
                    width: parent.width
                    spacing: 6

                    Text {
                        id: summaryText
                        width: Math.min(implicitWidth, parent.width - metaRow.width - 6)
                        text: {
                            const s = view.displaySummary
                            if (s.length > 0)
                                return s
                            const a = view.cleanText(view.displayAppName)
                            return a.length > 0 ? a : "Notification"
                        }
                        color: Colors.text
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 16
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Row {
                        id: metaRow
                        anchors.verticalCenter: summaryText.verticalCenter
                        spacing: 5

                        Text {
                            visible: view.displayAppName.trim().length > 0
                                     && view.displaySummary.trim().length > 0
                            text: view.displayAppName
                            color: Colors.textMuted
                            font.family: "Rubik"
                            font.weight: Font.Normal
                            font.pixelSize: 12
                            opacity: 0.75
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            visible: view.queueCount > 0
                            width: qText.implicitWidth + 10
                            height: 18
                            radius: 9
                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)

                            Text {
                                id: qText
                                anchors.centerIn: parent
                                text: "+" + view.queueCount
                                color: Colors.primary
                                font.family: "Rubik"
                                font.weight: Font.Medium
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    visible: view.displayBody.length > 0
                    text: view.displayBody
                    color: Colors.textMuted
                    font.family: "Rubik"
                    font.weight: Font.Normal
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                    maximumLineCount: view.hovered ? 5 : 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // Action buttons (e.g. Restart, Yes, No, Open)
        Flow {
            id: actionsFlow
            width: parent.width
            visible: view.hasActions
            spacing: 6

            Repeater {
                model: view.displayActionsModel
                delegate: Rectangle {
                    id: actionBtn
                    required property var modelData
                    height: 32
                    width: Math.min(actionLabel.implicitWidth + 24, actionsFlow.width)
                    radius: 16
                    color: actionHover.hovered
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                           : Colors.surfaceAlt
                    border.width: 1
                    border.color: actionHover.hovered ? Colors.primary : Colors.border

                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    HoverHandler { id: actionHover }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (view.notification && typeof actionBtn.modelData === "object")
                                view.invokeAction(actionBtn.modelData)
                        }
                    }

                    Text {
                        id: actionLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, actionBtn.width - 16)
                        text: typeof actionBtn.modelData === "string"
                              ? actionBtn.modelData
                              : String(actionBtn.modelData?.text ?? "Action")
                        color: actionHover.hovered ? Colors.primary : Colors.text
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // Inline reply bar if supported by the notification
        Rectangle {
            width: parent.width
            height: 34
            radius: 17
            visible: view.hasReply
            color: Colors.background
            border.width: 1
            border.color: replyInput.activeFocus ? Colors.primary : Colors.border

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 12
                text: view.displayReplyPlaceholder || "Reply..."
                color: Colors.textMuted
                font.family: "Rubik"
                font.pixelSize: 13
                visible: replyInput.text.length === 0
            }

            TextInput {
                id: replyInput
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: Colors.text
                font.family: "Rubik"
                font.pixelSize: 14
                rightPadding: 10
                clip: true
                cursorVisible: false
                cursorDelegate: Item {}

                BlockCursor {
                    target: replyInput
                    active: view.active && replyInput.activeFocus
                    baseWidth: 7
                    baseHeight: 17
                    popWidthBoost: 2
                    popHeightBoost: 2
                    maxRadius: 3.5
                    cursorColor: Colors.primary
                    cursorOpacity: 0.90
                }

                Keys.onReturnPressed: view.submitReply()
                Keys.onEnterPressed: view.submitReply()
                Keys.onEscapePressed: focus = false
            }
        }
    }
}
