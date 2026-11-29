pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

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

    function launchIndex(idx): void {
        if (idx < 0 || idx >= view.filteredApps.length)
            return
        const entry = view.filteredApps[idx]
        if (!entry)
            return
        view.requestClose()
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
            onTextChanged: view.query = text
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 15
            color: Colors.secondary
            selectionColor: Colors.secondary
            selectedTextColor: Colors.onprimary
            clip: true
            focus: view.active

            Keys.onUpPressed: view.stepSelection(-1)
            Keys.onDownPressed: view.stepSelection(1)
            Keys.onEscapePressed: view.requestClose()
            Keys.onReturnPressed: view.launchIndex(appList.currentIndex)
            Keys.onEnterPressed: view.launchIndex(appList.currentIndex)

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

    ListView {
        id: appList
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
                    source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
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
