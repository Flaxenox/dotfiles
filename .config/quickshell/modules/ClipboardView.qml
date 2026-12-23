pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    property var allItems: []
    property string filterKind: "all" // "all" | "text" | "image" | "media" | "files"
    property string query: ""
    property int selectedIndex: 0

    readonly property var filteredItems: {
        const q = view.query.trim().toLowerCase()
        const fk = view.filterKind
        const out = []
        for (let i = 0; i < view.allItems.length; i++) {
            const it = view.allItems[i]
            if (!it)
                continue
            const k = String(it.kind ?? "text")
            if (fk === "text" && k !== "text")
                continue
            if (fk === "image" && k !== "image")
                continue
            if (fk === "media" && k !== "gif" && k !== "video")
                continue
            if (fk === "files" && k !== "files")
                continue
            if (q.length > 0) {
                const hay = (String(it.preview ?? "") + " " + String(it.text ?? "") + " " + String(it.mime ?? "") + " " + k).toLowerCase()
                if (!hay.includes(q))
                    continue
            }
            out.push(it)
        }
        return out
    }

    readonly property real cardW: 440
    readonly property real cardH: {
        const topH = 14 + 28 + 10 + 34 + 8 + 26 + 10 // header + search + filter pills
        const n = view.filteredItems.length
        if (n === 0)
            return topH + 64 + 14
        let bodyH = Math.max(0, n - 1) * 6
        for (let i = 0; i < n; i++) {
            const k = String(view.filteredItems[i].kind ?? "text")
            bodyH += (k === "image" || k === "gif" || k === "video") ? 74 : 52
        }
        return Math.min(Math.max(196, topH + Math.min(bodyH, 310) + 14), 460)
    }

    onActiveChanged: {
        if (active) {
            view.refresh()
            view.selectedIndex = 0
        }
    }

    function focusDefault(): void {
        searchInput.forceActiveFocus()
    }

    function reset(): void {
        view.query = ""
        view.filterKind = "all"
        view.selectedIndex = 0
        searchInput.text = ""
        listView.contentY = 0
    }

    function refresh(): void {
        listProc.running = false
        listProc.running = true
    }

    function copyItem(item): void {
        if (!item || !item.id)
            return
        Quickshell.execDetached([
            "/bin/sh", "-c",
            "s=\"$HOME/.config/quickshell/scripts/clipboard-action.py\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/clipboard-action.py\"; exec python3 \"$s\" copy \"$1\"",
            "qs-clip-copy",
            String(item.id)
        ])
        view.requestClose()
    }

    function deleteItem(item): void {
        if (!item || !item.id)
            return
        const targetId = String(item.id)
        const next = []
        for (let i = 0; i < view.allItems.length; i++) {
            if (String(view.allItems[i].id) !== targetId)
                next.push(view.allItems[i])
        }
        view.allItems = next
        if (view.selectedIndex >= view.filteredItems.length)
            view.selectedIndex = Math.max(0, view.filteredItems.length - 1)
        actionProc.command = [
            "/bin/sh", "-c",
            "s=\"$HOME/.config/quickshell/scripts/clipboard-action.py\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/clipboard-action.py\"; exec python3 \"$s\" delete \"$1\"",
            "qs-clip-del",
            targetId
        ]
        actionProc.running = false
        actionProc.running = true
    }

    function clearAll(): void {
        if (view.allItems.length === 0)
            return
        view.allItems = []
        view.selectedIndex = 0
        actionProc.command = [
            "/bin/sh", "-c",
            "s=\"$HOME/.config/quickshell/scripts/clipboard-action.py\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/clipboard-action.py\"; exec python3 \"$s\" clear"
        ]
        actionProc.running = false
        actionProc.running = true
    }

    function formatSize(bytes): string {
        const b = Number(bytes ?? 0)
        if (b < 1024) return b + " B"
        if (b < 1024 * 1024) return (b / 1024).toFixed(1) + " KB"
        return (b / (1024 * 1024)).toFixed(1) + " MB"
    }

    function formatAge(ts): string {
        const sec = Math.max(0, Math.floor((Date.now() - Number(ts ?? 0)) / 1000))
        if (sec < 60) return "now"
        if (sec < 3600) return Math.floor(sec / 60) + "m"
        return Math.floor(sec / 3600) + "h"
    }

    function kindGlyph(kind: string): string {
        if (kind === "image") return "\ue3f4"  // image
        if (kind === "gif")   return "\ue908"  // gif_box
        if (kind === "video") return "\ue02c"  // movie
        if (kind === "files") return "\ue2c7"  // folder
        return "\ue262"                        // short_text
    }

    function moveSelection(delta: int): void {
        const n = view.filteredItems.length
        if (n === 0)
            return
        view.selectedIndex = (Math.max(0, Math.min(n - 1, view.selectedIndex)) + delta + n) % n
        listView.positionViewAtIndex(view.selectedIndex, ListView.Contain)
    }

    function triggerSelected(): void {
        const n = view.filteredItems.length
        if (n === 0)
            return
        const idx = Math.max(0, Math.min(n - 1, view.selectedIndex))
        view.copyItem(view.filteredItems[idx])
    }

    Process {
        id: listProc
        command: [
            "/bin/sh", "-c",
            "s=\"$HOME/.config/quickshell/scripts/clipboard-action.py\"; [ -x \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/clipboard-action.py\"; exec python3 \"$s\" list"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text)
                    view.allItems = Array.isArray(parsed) ? parsed : []
                    if (view.selectedIndex >= view.filteredItems.length)
                        view.selectedIndex = Math.max(0, view.filteredItems.length - 1)
                } catch (e) {
                    view.allItems = []
                }
            }
        }
    }

    Process {
        id: actionProc
    }

    // Header
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 18
        anchors.rightMargin: 14
        height: 28

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\ue14f" // content_paste
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                color: Colors.primary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Clipboard"
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.text
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: 18
                width: countText.implicitWidth + 10
                radius: 9
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)

                Text {
                    id: countText
                    anchors.centerIn: parent
                    text: String(view.allItems.length)
                    font.family: "Rubik"
                    font.weight: Font.Medium
                    font.pixelSize: 11
                    color: Colors.primary
                }
            }
        }

        // Clear all icon button
        Rectangle {
            id: clearBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 28
            height: 28
            radius: 14
            opacity: view.allItems.length > 0 ? 1.0 : 0.35
            color: clearHover.hovered && view.allItems.length > 0
                ? Qt.rgba(0.953, 0.545, 0.659, 0.18)
                : Colors.surfaceAlt
            border.width: 1
            border.color: clearHover.hovered && view.allItems.length > 0 ? "#f38ba8" : Colors.border

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            HoverHandler { id: clearHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: view.allItems.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: view.allItems.length > 0
                onClicked: view.clearAll()
            }

            Text {
                anchors.centerIn: parent
                text: "\ue0b8" // clear_all
                font.family: "Material Symbols Rounded"
                font.pixelSize: 16
                font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                color: clearHover.hovered && view.allItems.length > 0 ? "#f38ba8" : Colors.textMuted
            }
        }
    }

    // Search bar
    Rectangle {
        id: searchBox
        anchors.top: headerRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 10
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 34
        radius: 17
        color: Colors.background
        border.width: 1
        border.color: searchInput.activeFocus ? Colors.primary : Colors.border

        Text {
            id: searchIcon
            anchors.left: parent.left
            anchors.leftMargin: 11
            anchors.verticalCenter: parent.verticalCenter
            text: "\ue8b6" // search
            font.family: "Material Symbols Rounded"
            font.pixelSize: 16
            font.variableAxes: ({ "FILL": 0, "GRAD": 200, "opsz": 24, "wght": 600 })
            color: searchInput.activeFocus ? Colors.primary : Colors.textMuted
        }

        Text {
            anchors.left: searchIcon.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "Search clipboard..."
            font.family: "Rubik"
            font.pixelSize: 13
            color: Colors.textMuted
            opacity: 0.7
            visible: searchInput.text.length === 0
        }

        TextInput {
            id: searchInput
            anchors.fill: parent
            anchors.leftMargin: 35
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: Colors.text
            font.family: "Rubik"
            font.pixelSize: 13
            clip: true
            cursorVisible: false
            cursorDelegate: Item {}

            BlockCursor {
                target: searchInput
                active: view.active && searchInput.activeFocus
                baseWidth: 7
                baseHeight: 16
                popWidthBoost: 2
                popHeightBoost: 2
                maxRadius: 3.5
                cursorColor: Colors.primary
                cursorOpacity: 0.90
            }

            onTextChanged: {
                view.query = text
                view.selectedIndex = 0
                listView.contentY = 0
            }

            Keys.onEscapePressed: view.requestClose()
            Keys.onUpPressed: view.moveSelection(-1)
            Keys.onDownPressed: view.moveSelection(1)
            Keys.onReturnPressed: view.triggerSelected()
            Keys.onEnterPressed: view.triggerSelected()
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier)) {
                    const n = view.filteredItems.length
                    if (n > 0)
                        view.deleteItem(view.filteredItems[Math.max(0, Math.min(n - 1, view.selectedIndex))])
                    event.accepted = true
                }
            }
        }
    }

    // Filter pills
    Row {
        id: filterRow
        anchors.top: searchBox.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 6

        Repeater {
            model: [
                { key: "all",   icon: "\ue871", label: "All" },
                { key: "text",  icon: "\ue262", label: "Text" },
                { key: "image", icon: "\ue3f4", label: "Img" },
                { key: "media", icon: "\ue02c", label: "GIF/Vid" },
                { key: "files", icon: "\ue2c7", label: "Files" }
            ]
            delegate: Rectangle {
                id: pill
                required property var modelData
                readonly property bool isSel: view.filterKind === pill.modelData.key
                height: 26
                width: pillRow.implicitWidth + 16
                radius: 13
                color: pill.isSel
                    ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)
                    : (pillHover.hovered ? Colors.surfaceAlt : Colors.background)
                border.width: 1
                border.color: pill.isSel ? Colors.primary : Colors.border

                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                HoverHandler { id: pillHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        view.filterKind = pill.modelData.key
                        view.selectedIndex = 0
                        listView.contentY = 0
                    }
                }

                Row {
                    id: pillRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.icon
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 13
                        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                        color: pill.isSel ? Colors.primary : Colors.textMuted
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.label
                        font.family: "Rubik"
                        font.weight: pill.isSel ? Font.Medium : Font.Normal
                        font.pixelSize: 11
                        color: pill.isSel ? Colors.primary : Colors.textMuted
                    }
                }
            }
        }
    }

    // Empty state
    Item {
        anchors.top: filterRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        visible: view.filteredItems.length === 0

        Text {
            anchors.centerIn: parent
            text: view.allItems.length === 0 ? "Nothing copied yet" : "No matches"
            font.family: "Rubik"
            font.pixelSize: 13
            color: Colors.textMuted
            opacity: 0.75
        }
    }

    // History list
    ListView {
        id: listView
        anchors.top: filterRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottomMargin: 12
        clip: true
        spacing: 6
        model: view.filteredItems
        visible: view.filteredItems.length > 0
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: rowCard
            required property var modelData
            required property int index

            readonly property string kind: String(modelData.kind ?? "text")
            readonly property bool isVisual: kind === "image" || kind === "gif" || kind === "video"
            readonly property bool isSelected: view.selectedIndex === index
            readonly property string thumbPath: String(modelData.thumb ?? "")
            readonly property string thumbUrl: thumbPath.startsWith("/") ? ("file://" + thumbPath) : thumbPath

            width: listView.width
            height: rowCard.isVisual ? 74 : 52
            radius: 14
            color: (rowCard.isSelected || rowHover.hovered)
                ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, rowCard.isSelected ? 0.14 : 0.08)
                : Colors.surfaceAlt
            border.width: 1
            border.color: rowCard.isSelected ? Colors.primary : (rowHover.hovered ? Colors.secondary : Colors.border)

            Behavior on color { ColorAnimation { duration: 110 } }
            Behavior on border.color { ColorAnimation { duration: 110 } }

            HoverHandler { id: rowHover }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        view.deleteItem(rowCard.modelData)
                    } else {
                        view.selectedIndex = rowCard.index
                        view.copyItem(rowCard.modelData)
                    }
                }
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                // Preview box: animated GIF / image / video thumbnail / icon glyph
                ClippingRectangle {
                    width: rowCard.isVisual ? 78 : 32
                    height: rowCard.isVisual ? 56 : 32
                    radius: rowCard.isVisual ? 10 : 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: rowCard.isVisual
                        ? Colors.background
                        : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)

                    AnimatedImage {
                        anchors.fill: parent
                        visible: rowCard.kind === "gif" && rowCard.thumbUrl.length > 0
                        source: rowCard.kind === "gif" ? rowCard.thumbUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        playing: view.active && rowCard.kind === "gif"
                        cache: false
                    }

                    Image {
                        anchors.fill: parent
                        visible: (rowCard.kind === "image" || rowCard.kind === "video") && rowCard.thumbUrl.length > 0 && status !== Image.Error
                        source: (rowCard.kind === "image" || rowCard.kind === "video") ? rowCard.thumbUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 240
                        sourceSize.height: 160
                    }

                    // Video play badge overlay
                    Rectangle {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        radius: 12
                        color: Qt.rgba(0, 0, 0, 0.58)
                        visible: rowCard.kind === "video" && rowCard.thumbUrl.length > 0

                        Text {
                            anchors.centerIn: parent
                            text: "\ue037" // play_arrow
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 16
                            font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                            color: "#ffffff"
                        }
                    }

                    // Fallback / text / files icon
                    Text {
                        anchors.centerIn: parent
                        visible: !rowCard.isVisual || rowCard.thumbUrl.length === 0
                        text: view.kindGlyph(rowCard.kind)
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: rowCard.isVisual ? 22 : 17
                        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 700 })
                        color: Colors.primary
                    }

                    // Compact GIF badge
                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 3
                        height: 14
                        width: gifBadge.implicitWidth + 6
                        radius: 5
                        color: Qt.rgba(0, 0, 0, 0.68)
                        visible: rowCard.kind === "gif"

                        Text {
                            id: gifBadge
                            anchors.centerIn: parent
                            text: "GIF"
                            font.family: "Rubik"
                            font.weight: Font.Bold
                            font.pixelSize: 8
                            color: "#ffffff"
                        }
                    }
                }

                // Content summary
                Column {
                    width: parent.width - (rowCard.isVisual ? 78 : 32) - 10 - 30
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: String(rowCard.modelData.preview ?? "")
                        color: Colors.text
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        maximumLineCount: 2
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        width: parent.width
                        text: view.formatSize(rowCard.modelData.size) + " · " + view.formatAge(rowCard.modelData.ts)
                        color: Colors.textMuted
                        font.family: "Rubik"
                        font.pixelSize: 11
                        opacity: 0.72
                        elide: Text.ElideRight
                    }
                }

                // Delete single item icon
                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: delHover.hovered ? Qt.rgba(0.953, 0.545, 0.659, 0.2) : "transparent"

                    HoverHandler { id: delHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.deleteItem(rowCard.modelData)
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "\ue872" // delete
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 15
                        font.variableAxes: ({ "FILL": 1, "GRAD": 200, "opsz": 24, "wght": 600 })
                        color: delHover.hovered ? "#f38ba8" : Colors.textMuted
                        opacity: (rowHover.hovered || rowCard.isSelected || delHover.hovered) ? 0.95 : 0.35
                    }
                }
            }
        }
    }
}
