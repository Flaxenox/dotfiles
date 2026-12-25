pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    property string category: "all"
    property string query: ""
    property int selectedIndex: 0

    readonly property var categories: [
        { key: "all",     label: "All" },
        { key: "smileys", label: "Faces" },
        { key: "gestures",label: "Hands" },
        { key: "hearts",  label: "Hearts" },
        { key: "objects", label: "Objects" },
        { key: "symbols", label: "Symbols" }
    ]

    readonly property var allEmojis: [
        // Smileys
        { e: "😀", n: "grinning happy smile", c: "smileys" },
        { e: "😃", n: "smiley happy joy", c: "smileys" },
        { e: "😄", n: "smile grin happy", c: "smileys" },
        { e: "😁", n: "beam grin teeth", c: "smileys" },
        { e: "😆", n: "laughing xd squint", c: "smileys" },
        { e: "😅", n: "sweat smile nervous", c: "smileys" },
        { e: "🤣", n: "rofl laugh cry floor", c: "smileys" },
        { e: "😂", n: "joy laugh tears cry", c: "smileys" },
        { e: "🙂", n: "slight smile ok", c: "smileys" },
        { e: "😉", n: "wink flirt", c: "smileys" },
        { e: "😊", n: "blush warm happy", c: "smileys" },
        { e: "🥰", n: "love hearts smiling", c: "smileys" },
        { e: "😍", n: "heart eyes love", c: "smileys" },
        { e: "😘", n: "kiss heart love", c: "smileys" },
        { e: "😎", n: "cool sunglasses", c: "smileys" },
        { e: "🤩", n: "star struck excited", c: "smileys" },
        { e: "🥳", n: "party celebrate birthday", c: "smileys" },
        { e: "🤔", n: "thinking hmm wonder", c: "smileys" },
        { e: "🤨", n: "raised eyebrow sus", c: "smileys" },
        { e: "😐", n: "neutral meh", c: "smileys" },
        { e: "😑", n: "expressionless blank", c: "smileys" },
        { e: "🙄", n: "eye roll annoyed", c: "smileys" },
        { e: "😏", n: "smirk sly", c: "smileys" },
        { e: "😴", n: "sleep tired zzz", c: "smileys" },
        { e: "😮", n: "open mouth surprised", c: "smileys" },
        { e: "🤯", n: "mind blown shocked", c: "smileys" },
        { e: "😳", n: "flushed embarrassed", c: "smileys" },
        { e: "🥺", n: "pleading puppy eyes", c: "smileys" },
        { e: "😢", n: "sad cry tear", c: "smileys" },
        { e: "😭", n: "sob loud cry", c: "smileys" },
        { e: "😤", n: "triumph hmph angry", c: "smileys" },
        { e: "😡", n: "rage angry mad", c: "smileys" },
        { e: "🤡", n: "clown fool", c: "smileys" },
        { e: "💀", n: "skull dead Rip", c: "smileys" },
        { e: "👻", n: "ghost spooky", c: "smileys" },
        { e: "🤖", n: "robot bot ai", c: "smileys" },
        // Gestures
        { e: "👍", n: "thumbs up ok yes like", c: "gestures" },
        { e: "👎", n: "thumbs down no dislike", c: "gestures" },
        { e: "👏", n: "clap applause", c: "gestures" },
        { e: "🙌", n: "raised hands hooray", c: "gestures" },
        { e: "🙏", n: "pray thanks please", c: "gestures" },
        { e: "🤝", n: "handshake deal agree", c: "gestures" },
        { e: "✌️", n: "peace victory two", c: "gestures" },
        { e: "🤞", n: "crossed fingers luck", c: "gestures" },
        { e: "🤙", n: "call me shaka", c: "gestures" },
        { e: "👌", n: "ok hand perfect", c: "gestures" },
        { e: "🤌", n: "pinched fingers italian", c: "gestures" },
        { e: "🫡", n: "salute respect yes sir", c: "gestures" },
        { e: "💪", n: "muscle strong flex", c: "gestures" },
        { e: "👋", n: "wave hello bye", c: "gestures" },
        { e: "🫶", n: "heart hands love", c: "gestures" },
        { e: "👀", n: "eyes look watch", c: "gestures" },
        { e: "🫵", n: "point you", c: "gestures" },
        { e: "☝️", n: "point up idea", c: "gestures" },
        // Hearts
        { e: "❤️", n: "red heart love", c: "hearts" },
        { e: "🧡", n: "orange heart", c: "hearts" },
        { e: "💛", n: "yellow heart", c: "hearts" },
        { e: "💚", n: "green heart", c: "hearts" },
        { e: "💙", n: "blue heart", c: "hearts" },
        { e: "💜", n: "purple heart", c: "hearts" },
        { e: "🖤", n: "black heart", c: "hearts" },
        { e: "🤍", n: "white heart", c: "hearts" },
        { e: "💖", n: "sparkling heart", c: "hearts" },
        { e: "💔", n: "broken heart sad", c: "hearts" },
        { e: "💕", n: "two hearts", c: "hearts" },
        { e: "💞", n: "revolving hearts", c: "hearts" },
        // Objects
        { e: "🔥", n: "fire hot lit flame", c: "objects" },
        { e: "✨", n: "sparkles magic shine", c: "objects" },
        { e: "⚡", n: "lightning bolt fast zap", c: "objects" },
        { e: "💥", n: "boom collision explode", c: "objects" },
        { e: "🎉", n: "tada party confetti", c: "objects" },
        { e: "🚀", n: "rocket launch ship", c: "objects" },
        { e: "💡", n: "bulb idea light", c: "objects" },
        { e: "💻", n: "laptop computer code", c: "objects" },
        { e: "⌨️", n: "keyboard type", c: "objects" },
        { e: "🖥️", n: "desktop monitor", c: "objects" },
        { e: "📱", n: "phone mobile", c: "objects" },
        { e: "🎧", n: "headphones music audio", c: "objects" },
        { e: "☕", n: "coffee caffeine cup", c: "objects" },
        { e: "🍕", n: "pizza food", c: "objects" },
        { e: "🎮", n: "game controller play", c: "objects" },
        { e: "📦", n: "box package", c: "objects" },
        { e: "🔧", n: "wrench tool fix", c: "objects" },
        { e: "⚙️", n: "gear settings config", c: "objects" },
        { e: "🔒", n: "lock secure", c: "objects" },
        { e: "🔑", n: "key password", c: "objects" },
        { e: "📝", n: "memo note write", c: "objects" },
        { e: "📌", n: "pin pushpin", c: "objects" },
        { e: "🐛", n: "bug insect error", c: "objects" },
        { e: "🐧", n: "penguin linux arch", c: "objects" },
        // Symbols
        { e: "✅", n: "check done yes green", c: "symbols" },
        { e: "❌", n: "cross x no wrong", c: "symbols" },
        { e: "⚠️", n: "warning alert caution", c: "symbols" },
        { e: "ℹ️", n: "info information", c: "symbols" },
        { e: "❓", n: "question mark", c: "symbols" },
        { e: "❗", n: "exclamation mark", c: "symbols" },
        { e: "💯", n: "100 hundred perfect", c: "symbols" },
        { e: "➕", n: "plus add", c: "symbols" },
        { e: "➖", n: "minus remove", c: "symbols" },
        { e: "➡️", n: "right arrow", c: "symbols" },
        { e: "⬅️", n: "left arrow", c: "symbols" },
        { e: "⬆️", n: "up arrow", c: "symbols" },
        { e: "⬇️", n: "down arrow", c: "symbols" },
        { e: "🔄", n: "refresh reload sync", c: "symbols" },
        { e: "⭐", n: "star favorite", c: "symbols" },
        { e: "🌙", n: "moon night sleep", c: "symbols" },
        { e: "☀️", n: "sun bright day", c: "symbols" },
        { e: "🎵", n: "music note song", c: "symbols" }
    ]

    readonly property var filteredEmojis: {
        const q = view.query.trim().toLowerCase()
        const cat = view.category
        const out = []
        for (let i = 0; i < view.allEmojis.length; i++) {
            const it = view.allEmojis[i]
            if (cat !== "all" && it.c !== cat)
                continue
            if (q.length > 0 && !it.n.includes(q) && it.e !== q)
                continue
            out.push(it)
        }
        return out
    }

    readonly property int cols: 8
    readonly property real cardW: 430
    readonly property real cardH: 372

    onFilteredEmojisChanged: {
        if (view.selectedIndex >= view.filteredEmojis.length)
            view.selectedIndex = Math.max(0, view.filteredEmojis.length - 1)
    }

    function focusDefault(): void {
        searchInput.forceActiveFocus()
    }

    function reset(): void {
        view.query = ""
        view.category = "all"
        view.selectedIndex = 0
        searchInput.text = ""
        grid.contentY = 0
    }

    function pickEmoji(item): void {
        if (!item || !item.e)
            return
        Quickshell.execDetached([
            "/bin/sh", "-c",
            "printf '%s' \"$1\" | wl-copy && sleep 0.18 && cls=$(hyprctl activewindow -j 2>/dev/null | python3 -c 'import json,sys; print((json.load(sys.stdin) or {}).get(\"class\",\"\").lower())' 2>/dev/null); case \"$cls\" in kitty|foot|alacritty|wezterm|com.mitchellh.ghostty|org.kde.konsole|org.gnome.terminal) mods='CTRL+SHIFT';; *) mods='CTRL';; esac; hyprctl dispatch \"hl.dsp.send_shortcut({ mods = '$mods', key = 'v' })\" >/dev/null 2>&1",
            "qs-emoji",
            String(item.e)
        ])
        view.requestClose()
    }

    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        Row {
            width: parent.width
            height: 26
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\ue24e"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                color: Colors.primary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Emoji"
                font.family: "Rubik"
                font.weight: Font.Bold
                font.pixelSize: 14
                color: Colors.text
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "· click or Enter to paste"
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
                opacity: 0.72
            }
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: 12
            color: Colors.surfaceAlt
            border.width: 1
            border.color: searchInput.activeFocus ? Colors.primary : Colors.border

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "\ue8b6"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 16
                color: Colors.textMuted
            }

            TextInput {
                id: searchInput
                anchors.fill: parent
                anchors.leftMargin: 36
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                font.family: "Rubik"
                font.pixelSize: 13
                color: Colors.text
                selectionColor: Colors.primary
                selectedTextColor: Colors.onprimary
                clip: true

                onTextChanged: {
                    view.query = text
                    view.selectedIndex = 0
                    grid.contentY = 0
                }

                Keys.onEscapePressed: view.requestClose()
                Keys.onReturnPressed: {
                    if (view.filteredEmojis.length > 0)
                        view.pickEmoji(view.filteredEmojis[view.selectedIndex])
                }
                Keys.onEnterPressed: {
                    if (view.filteredEmojis.length > 0)
                        view.pickEmoji(view.filteredEmojis[view.selectedIndex])
                }
                Keys.onLeftPressed: {
                    if (view.selectedIndex > 0) view.selectedIndex--
                    grid.positionViewAtIndex(view.selectedIndex, GridView.Contain)
                }
                Keys.onRightPressed: {
                    if (view.selectedIndex < view.filteredEmojis.length - 1) view.selectedIndex++
                    grid.positionViewAtIndex(view.selectedIndex, GridView.Contain)
                }
                Keys.onUpPressed: {
                    if (view.selectedIndex >= view.cols) view.selectedIndex -= view.cols
                    grid.positionViewAtIndex(view.selectedIndex, GridView.Contain)
                }
                Keys.onDownPressed: {
                    if (view.selectedIndex + view.cols < view.filteredEmojis.length) view.selectedIndex += view.cols
                    grid.positionViewAtIndex(view.selectedIndex, GridView.Contain)
                }
            }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 36
                anchors.verticalCenter: parent.verticalCenter
                visible: searchInput.text.length === 0
                text: "Search emojis..."
                font.family: "Rubik"
                font.pixelSize: 13
                color: Colors.textMuted
                opacity: 0.65
            }
        }

        Row {
            width: parent.width
            height: 26
            spacing: 6

            Repeater {
                model: view.categories
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool sel: view.category === chip.modelData.key
                    height: 26
                    width: chipLbl.implicitWidth + 18
                    radius: 13
                    color: sel ? Colors.primary : (chipHover.hovered ? Colors.border : Colors.surfaceAlt)
                    border.width: 1
                    border.color: sel ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 100 } }

                    HoverHandler { id: chipHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.category = chip.modelData.key
                            view.selectedIndex = 0
                            grid.contentY = 0
                            searchInput.forceActiveFocus()
                        }
                    }

                    Text {
                        id: chipLbl
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        font.family: "Rubik"
                        font.weight: chip.sel ? Font.Bold : Font.Medium
                        font.pixelSize: 11
                        color: chip.sel ? Colors.onprimary : Colors.textMuted
                    }
                }
            }
        }

        GridView {
            id: grid
            width: parent.width
            height: parent.height - 26 - 36 - 26 - 30
            cellWidth: Math.floor(width / view.cols)
            cellHeight: 44
            clip: true
            model: view.filteredEmojis

            delegate: Rectangle {
                id: cell
                required property var modelData
                required property int index
                readonly property bool sel: index === view.selectedIndex
                width: grid.cellWidth - 4
                height: grid.cellHeight - 4
                radius: 10
                color: sel
                    ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.24)
                    : (cellHover.hovered ? Colors.surfaceAlt : "transparent")
                border.width: sel ? 1 : 0
                border.color: Colors.primary

                HoverHandler { id: cellHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.pickEmoji(cell.modelData)
                    onEntered: view.selectedIndex = cell.index
                }

                Text {
                    anchors.centerIn: parent
                    text: cell.modelData.e
                    font.pixelSize: 22
                }
            }
        }
    }
}
