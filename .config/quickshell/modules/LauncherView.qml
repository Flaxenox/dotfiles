pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."

Item {
    id: view

    required property bool active
    property var appIconMap: ({})
    signal requestClose()
    signal appLaunched(string appName, string appIcon, string appId)

    property string query: ""

    implicitWidth: 420
    implicitHeight: 360

    function focusSearch(): void {
        searchInput.forceActiveFocus()
    }

    function resetIndex(): void {
        appList.currentIndex = 0
    }

    function clearQuery(): void {
        view.query = ""
    }

    readonly property var filteredApps: {
        const list = DesktopEntries.applications.values ?? []
        const q = view.query.trim().toLowerCase()
        const visibleApps = []

        for (let i = 0; i < list.length; i++) {
            const app = list[i]
            if (!app || app.noDisplay || !app.name)
                continue
            if (q === "") {
                visibleApps.push(app)
                continue
            }
            const name = app.name.toLowerCase()
            const gen = (app.genericName || "").toLowerCase()
            if (name.includes(q) || gen.includes(q))
                visibleApps.push(app)
        }

        visibleApps.sort((a, b) => {
            if (q !== "") {
                const aStarts = a.name.toLowerCase().startsWith(q)
                const bStarts = b.name.toLowerCase().startsWith(q)
                if (aStarts !== bStarts)
                    return aStarts ? -1 : 1
            }
            return a.name.localeCompare(b.name)
        })
        return visibleApps
    }

    onQueryChanged: appList.currentIndex = 0

    // Size the card to the number of matches, keeping the same minimum/maximum
    // feel as the original fixed-size launcher.
    readonly property real rowHeight: 42
    readonly property real rowSpacing: 2
    readonly property int minVisibleRows: 1
    readonly property int maxVisibleRows: 6
    readonly property int visibleRows: Math.max(minVisibleRows, Math.min(maxVisibleRows, filteredApps.length))
    // Search row, divider and list margins.
    readonly property real chromeHeight: 75
    // Keep the original 360px look when the full list is shown.
    readonly property real preferredHeight: chromeHeight
        + visibleRows * (rowHeight + rowSpacing) - rowSpacing
        + (visibleRows >= maxVisibleRows ? 23 : 0)

    function resolveEntryIcon(entry): string {
        if (!entry)
            return ""
        const map = view.appIconMap || ({})
        const candidates = [entry.icon, entry.id, (entry.name || "").toLowerCase()]
        for (let i = 0; i < candidates.length; i++) {
            const c = String(candidates[i] ?? "").trim()
            if (!c)
                continue
            const bare = c.replace(/^.*\./, "").toLowerCase()
            const hit = map[c] || map[c.toLowerCase()] || map[bare]
            if (hit)
                return hit
            if (!c.startsWith("/")) {
                const found = Quickshell.iconPath(c, true)
                if (found && found !== "")
                    return found
                if (bare !== c) {
                    const foundBare = Quickshell.iconPath(bare, true)
                    if (foundBare && foundBare !== "")
                        return foundBare
                }
            }
        }
        return map["application-x-executable"] || Quickshell.iconPath("application-x-executable", true)
    }

    function launchIndex(idx): void {
        if (idx < 0 || idx >= view.filteredApps.length)
            return
        const entry = view.filteredApps[idx]
        if (!entry)
            return
        view.appLaunched(entry.name || "App", view.resolveEntryIcon(entry), entry.id || "")
        // Desktop entries without a Path= key inherit Quickshell's own cwd.
        // Default those to $HOME so apps (e.g. kitty) don't open in an
        // arbitrary directory such as /usr/share/applications.
        if (!entry.workingDirectory)
            entry.workingDirectory = Quickshell.env("HOME") || ""
        entry.execute()
    }

    function stepSelection(delta): void {
        if (view.filteredApps.length === 0)
            return
        appList.currentIndex = (appList.currentIndex + delta + view.filteredApps.length) % view.filteredApps.length
    }

    Item {
        id: searchRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 36

        Text {
            id: searchIcon
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            font.family: "Gabarito"
            font.pixelSize: 16
            color: Colors.secondary
        }

        TextInput {
            id: searchInput
            anchors.left: searchIcon.right
            anchors.leftMargin: 10
            anchors.right: countLbl.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter

            text: view.query
            onTextChanged: {
                view.query = text
                if (view.active)
                    blockCursor.pulse()
            }
            onCursorPositionChanged: {
                if (view.active)
                    blockCursor.pulse()
            }
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 15
            color: Colors.secondary
            selectionColor: Colors.secondary
            selectedTextColor: Colors.onprimary
            rightPadding: 12
            clip: true
            focus: view.active
            cursorVisible: false
            cursorDelegate: Item {}

            Keys.onUpPressed: view.stepSelection(-1)
            Keys.onDownPressed: view.stepSelection(1)
            Keys.onEscapePressed: view.requestClose()
            Keys.onReturnPressed: view.launchIndex(appList.currentIndex)
            Keys.onEnterPressed: view.launchIndex(appList.currentIndex)

            // Expanding smear block cursor with smooth typing pulse & idle breath
            Item {
                id: blockCursor
                z: -1
                anchors.fill: parent
                visible: view.active && searchInput.activeFocus

                readonly property real targetX: searchInput.cursorRectangle.x
                property real leadX: targetX
                property real trailX: targetX
                property bool isTyping: false
                property bool popActive: false

                Behavior on leadX {
                    enabled: view.active
                    NumberAnimation { duration: 85; easing.type: Easing.OutCubic }
                }
                Behavior on trailX {
                    enabled: view.active
                    NumberAnimation { duration: 175; easing.type: Easing.OutCubic }
                }

                function pulse(): void {
                    blockCursor.isTyping = true
                    blockCursor.popActive = true
                    cursorPopTimer.restart()
                    cursorIdleTimer.restart()
                }

                Connections {
                    target: view
                    function onActiveChanged(): void {
                        if (view.active) {
                            blockCursor.isTyping = false
                            blockCursor.popActive = false
                        } else {
                            cursorPopTimer.stop()
                            cursorIdleTimer.stop()
                            cursorRect.opacity = 0.92
                        }
                    }
                }

                Timer {
                    id: cursorPopTimer
                    interval: 95
                    repeat: false
                    onTriggered: blockCursor.popActive = false
                }

                Timer {
                    id: cursorIdleTimer
                    interval: 480
                    repeat: false
                    onTriggered: blockCursor.isTyping = false
                }

                Rectangle {
                    id: cursorRect
                    readonly property real baseW: 8
                    readonly property real span: Math.abs(blockCursor.leadX - blockCursor.trailX)
                    x: Math.min(blockCursor.leadX, blockCursor.trailX) + 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(baseW, span + (blockCursor.popActive ? 10 : baseW))
                    height: blockCursor.popActive ? 21 : 19
                    radius: Math.min(4, height / 2)
                    color: Colors.primary
                    opacity: 0.92

                    Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                    SequentialAnimation on opacity {
                        running: blockCursor.visible && !blockCursor.isTyping
                        loops: Animation.Infinite
                        onRunningChanged: { if (!running) cursorRect.opacity = 0.92 }
                        NumberAnimation { from: 0.92; to: 0.22; duration: 540; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.22; to: 0.92; duration: 540; easing.type: Easing.InOutSine }
                    }
                }
            }

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: "Search apps..."
                font.family: "Gabarito"
                font.weight: Font.Bold
                font.pixelSize: 15
                color: Colors.secondary
                opacity: 0.45
                visible: searchInput.text.length === 0
            }
        }

        Text {
            id: countLbl
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: view.filteredApps.length
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 11
            color: Colors.secondary
            opacity: 0.7
        }
    }

    Rectangle {
        id: divider
        anchors.top: searchRow.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 1
        color: Colors.border
    }

    Item {
        id: emptyState
        anchors.fill: appList
        opacity: view.filteredApps.length === 0 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Row {
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\uea76"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                color: Colors.secondary
                opacity: 0.65
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Application not found"
                font.family: "Gabarito"
                font.weight: Font.Medium
                font.pixelSize: 13
                color: Colors.secondary
                opacity: 0.7
            }
        }
    }

    ListView {
        id: appList
        visible: view.filteredApps.length > 0
        anchors.top: divider.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 12

        clip: true
        spacing: view.rowSpacing
        cacheBuffer: 84
        model: view.filteredApps

        highlightFollowsCurrentItem: true
        highlightMoveVelocity: -1
        highlightMoveDuration: 180
        highlight: Rectangle {
            radius: 12
            color: Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.16)
            border.color: Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.35)
            border.width: 1
        }

        add: Transition {
            NumberAnimation { property: "opacity"; from: 0.35; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
        }

        delegate: Item {
            id: row
            required property int index
            required property var modelData
            readonly property bool selected: appList.currentIndex === index

            width: appList.width
            height: view.rowHeight

            Item {
                id: rowInner
                anchors.fill: parent
                transform: Translate {
                    x: row.selected ? 8 : 0
                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
                }

                IconImage {
                    id: appIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    asynchronous: true
                    source: view.resolveEntryIcon(row.modelData)
                }

                Text {
                    id: appName
                    anchors.left: appIcon.right
                    anchors.leftMargin: 12
                    anchors.right: appDesc.text.length > 0 ? appDesc.left : parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: row.modelData.name
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 14
                    color: Colors.secondary
                    opacity: row.selected ? 1.0 : 0.85
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }

                Text {
                    id: appDesc
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 115)
                    elide: Text.ElideRight
                    text: row.modelData.genericName || ""
                    font.family: "Gabarito"
                    font.weight: Font.Medium
                    font.pixelSize: 11
                    color: Colors.secondary
                    opacity: row.selected ? 0.8 : 0.5
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: appList.currentIndex = row.index
                onClicked: view.launchIndex(row.index)
            }
        }
    }
}
