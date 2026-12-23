pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import Qt.labs.folderlistmodel
import Quickshell.Io
import Quickshell.Widgets
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    property string activeThemePath: ""
    property int selectedIndex: 0
    property real wheelAccum: 0

    implicitWidth: 320
    implicitHeight: {
        const visibleRows = Math.max(1, Math.min(3, themeModel.count))
        return 50 + visibleRows * 60 + Math.max(0, visibleRows - 1) * 6 + 42
    }

    readonly property string themeStatePath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "")
        + "/.cache/quickshell_theme"
    readonly property string wallStatePath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "")
        + "/.cache/quickshell_wall"

    ListModel {
        id: themeModel
    }

    readonly property var currentThemeObj: {
        for (let i = 0; i < themeModel.count; i++) {
            const it = themeModel.get(i)
            if (it && it.path === view.activeThemePath)
                return it
        }
        return {
            name: "Wallpaper",
            wallName: "",
            primary: Colors.primary.toString(),
            path: ""
        }
    }

    readonly property var selectedThemeObj: {
        if (view.selectedIndex >= 0 && view.selectedIndex < themeModel.count)
            return themeModel.get(view.selectedIndex)
        return null
    }

    function refreshThemes(): void {
        syncThemesProc.running = false
        syncThemesProc.running = true
    }

    function focusList(): void {
        view.forceActiveFocus()
        themeStateProc.running = true
        view.refreshThemes()
    }

    function selectCurrentTheme(): void {
        for (let i = 0; i < themeModel.count; i++) {
            if (themeModel.get(i).path === view.activeThemePath) {
                view.selectedIndex = i
                return
            }
        }
        if (view.selectedIndex >= themeModel.count)
            view.selectedIndex = Math.max(0, themeModel.count - 1)
    }

    function applyTheme(t): void {
        if (!t || !t.path)
            return
        view.activeThemePath = t.path
        applyProc.command = [
            "bash",
            "-c",
            '"$HOME/.config/quickshell/scripts/set-theme.sh" "$1"',
            "--",
            t.path
        ]
        applyProc.running = false
        applyProc.running = true
    }

    function applyIndex(idx: int): void {
        if (idx < 0 || idx >= themeModel.count)
            return
        view.selectedIndex = idx
        view.applyTheme(themeModel.get(idx))
        view.requestClose()
    }

    function stepSelection(delta: int): void {
        if (themeModel.count === 0)
            return
        view.selectedIndex = (view.selectedIndex + delta + themeModel.count) % themeModel.count
    }

    Keys.onUpPressed: view.stepSelection(-1)
    Keys.onDownPressed: view.stepSelection(1)
    Keys.onLeftPressed: view.stepSelection(-1)
    Keys.onRightPressed: view.stepSelection(1)
    Keys.onEscapePressed: view.requestClose()
    Keys.onReturnPressed: view.applyIndex(view.selectedIndex)
    Keys.onEnterPressed: view.applyIndex(view.selectedIndex)
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_K) {
            view.stepSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_J || event.key === Qt.Key_Tab) {
            view.stepSelection(1)
            event.accepted = true
        }
    }

    function handleWheel(wheel): void {
        const dx = wheel.angleDelta.x
        const dy = wheel.angleDelta.y
        const primary = Math.abs(dy) >= Math.abs(dx) ? dy : dx
        view.wheelAccum += primary
        if (Math.abs(view.wheelAccum) >= 90) {
            view.stepSelection(view.wheelAccum > 0 ? -1 : 1)
            view.wheelAccum = 0
        }
    }

    // Watches wallpapers folder so adding/removing wallpapers auto-updates themes
    FolderListModel {
        id: wallWatchModel
        folder: StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/dotfiles/wallpapers"
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        onCountChanged: view.refreshThemes()
    }

    Process {
        id: applyProc
    }

    Process {
        id: themeStateProc
        command: [
            "bash", "-c",
            'if [[ -f "$1" ]]; then cat "$1"; elif [[ -f "$2" ]]; then cat "$2"; fi',
            "--", view.themeStatePath, view.wallStatePath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim()
                if (p.length > 0)
                    view.activeThemePath = p
                if (view.active)
                    view.selectCurrentTheme()
            }
        }
    }

    Process {
        id: syncThemesProc
        command: [
            "bash", "-c",
            'python3 "$HOME/.config/quickshell/scripts/sync-themes.py"'
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text)
                    if (!Array.isArray(arr))
                        return
                    const prevPath = view.selectedThemeObj ? view.selectedThemeObj.path : ""
                    // Update in-place instead of calling clear(), which collapsed
                    // implicitHeight and slammed themeScroll.contentY to 0 mid-morph.
                    let same = (themeModel.count === arr.length)
                    if (same) {
                        for (let i = 0; i < arr.length; i++) {
                            const cur = themeModel.get(i)
                            const nxt = arr[i]
                            if (!cur || !nxt || cur.path !== nxt.path || cur.name !== nxt.name || cur.primary !== nxt.primary) {
                                same = false
                                break
                            }
                        }
                    }
                    if (!same) {
                        const common = Math.min(themeModel.count, arr.length)
                        for (let i = 0; i < common; i++)
                            themeModel.set(i, arr[i])
                        while (themeModel.count > arr.length)
                            themeModel.remove(themeModel.count - 1)
                        for (let i = common; i < arr.length; i++)
                            themeModel.append(arr[i])
                    }
                    if (prevPath) {
                        for (let j = 0; j < themeModel.count; j++) {
                            if (themeModel.get(j).path === prevPath) {
                                view.selectedIndex = j
                                return
                            }
                        }
                    }
                    view.selectCurrentTheme()
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: {
        themeStateProc.running = true
        view.refreshThemes()
    }

    MouseArea {
        anchors.fill: parent
        z: 10
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => view.handleWheel(wheel)
    }

    // Header: Title on left + current active theme pill with swatch dot on right
    Text {
        id: headerTitle
        text: "Themes"
        font.family: "Gabarito"
        font.weight: Font.ExtraBold
        font.pixelSize: 16
        color: Colors.secondary
        x: 20
        y: 14
    }

    Row {
        id: currentThemeRow
        anchors.top: parent.top
        anchors.topMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: 20
        spacing: 6

        Rectangle {
            width: 8
            height: 8
            radius: 4
            anchors.verticalCenter: parent.verticalCenter
            color: view.currentThemeObj.primary
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        Text {
            id: currentThemeLabel
            width: Math.min(implicitWidth, 180)
            elide: Text.ElideRight
            text: "Current · " + view.currentThemeObj.name
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }
    }

    // Vertical track showing 3 themes at a time with Control Center-style sliding selector
    Flickable {
        id: themeScroll
        anchors.top: parent.top
        anchors.topMargin: 50
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerRow.top
        anchors.bottomMargin: 10
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        clip: true
        contentWidth: width
        contentHeight: cardTrack.height
        interactive: false
        boundsBehavior: Flickable.StopAtBounds

        readonly property real maxScroll: Math.max(0, cardTrack.height - height)
        contentY: {
            const selCenter = view.selectedIndex * (cardTrack.rowH + cardTrack.rowGap) + cardTrack.rowH / 2
            return Math.max(0, Math.min(maxScroll, selCenter - height / 2))
        }

        Behavior on contentY {
            enabled: view.active
            NumberAnimation { duration: 240; easing.type: Easing.InOutCubic }
        }

        Item {
            id: cardTrack
            readonly property int count: Math.max(1, themeModel.count)
            readonly property real rowGap: 6
            readonly property real rowH: 60
            width: themeScroll.width
            height: count * rowH + Math.max(0, count - 1) * rowGap

            Column {
                anchors.fill: parent
                spacing: cardTrack.rowGap

                Repeater {
                    model: themeModel

                    delegate: Item {
                        id: themeCard
                        required property int index
                        required property string path
                        required property string wallName
                        required property string name
                        required property string bg
                        required property string surface
                        required property string surfaceAlt
                        required property string primary
                        required property string secondary
                        required property string tertiary

                        readonly property bool isCurrent: view.activeThemePath === path
                        readonly property bool isSelected: view.selectedIndex === index

                        width: cardTrack.width
                        height: cardTrack.rowH

                        ClippingRectangle {
                            id: cardBg
                            anchors.fill: parent
                            radius: 16
                            color: themeCard.surface
                            border.width: themeCard.isCurrent ? 1.5 : 1
                            border.color: themeCard.isCurrent ? Colors.secondary : Colors.border
                            Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            // Preview tint of the wallpaper shown only when selected
                            Image {
                                anchors.fill: parent
                                source: themeCard.path !== "" ? ("file://" + themeCard.path) : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 448
                                sourceSize.height: 252
                                opacity: themeCard.isSelected ? 0.42 : 0.0
                                visible: opacity > 0
                                Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            }

                            // Static scrim gradient so no gradient mesh rebuilds during transitions
                            Rectangle {
                                anchors.fill: parent
                                gradient: Gradient {
                                    GradientStop {
                                        position: 0.0
                                        color: Qt.rgba(Qt.color(themeCard.surface).r,
                                                       Qt.color(themeCard.surface).g,
                                                       Qt.color(themeCard.surface).b,
                                                       0.44)
                                    }
                                    GradientStop {
                                        position: 1.0
                                        color: Qt.rgba(Qt.color(themeCard.bg).r,
                                                       Qt.color(themeCard.bg).g,
                                                       Qt.color(themeCard.bg).b,
                                                       0.72)
                                    }
                                }
                            }
                        }

                        // Active dot top-right if currently applied
                        Rectangle {
                            visible: themeCard.isCurrent
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 10
                            width: 6
                            height: 6
                            radius: 3
                            color: themeCard.primary
                        }

                        // Sibling content outside ClippingRectangle for zero extra clip pass.
                        // Pure GPU Translate + scale with smooth InOutCubic timing.
                        Item {
                            id: cardContent
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                id: titleText
                                y: Math.round((cardContent.height - height) / 2)
                                text: themeCard.name
                                font.family: "Gabarito"
                                font.weight: Font.Bold
                                font.pixelSize: 14
                                color: themeCard.primary
                                transformOrigin: Item.Center
                                scale: themeCard.isSelected ? 1.02 : 0.94

                                readonly property real targetX: themeCard.isSelected
                                    ? (cardContent.width - width) / 2
                                    : 0
                                readonly property real targetY: themeCard.isSelected ? -12 : 0

                                transform: Translate {
                                    x: titleText.targetX
                                    y: titleText.targetY
                                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
                                    Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
                                }
                                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
                            }

                            Row {
                                id: swatchRow
                                x: cardContent.width - width
                                y: Math.round((cardContent.height - height) / 2)
                                spacing: 7
                                transformOrigin: Item.Center
                                scale: themeCard.isSelected ? 1.0 : 0.84

                                readonly property real targetX: themeCard.isSelected
                                    ? -((cardContent.width - width) / 2)
                                    : 0
                                readonly property real targetY: themeCard.isSelected ? 12 : 0

                                transform: Translate {
                                    x: swatchRow.targetX
                                    y: swatchRow.targetY
                                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
                                    Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
                                }
                                Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }

                                Repeater {
                                    model: [
                                        themeCard.bg,
                                        themeCard.surfaceAlt,
                                        themeCard.primary,
                                        themeCard.secondary,
                                        themeCard.tertiary
                                    ]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 14
                                        height: 14
                                        radius: 7
                                        color: modelData
                                        border.width: 1
                                        border.color: Qt.rgba(1, 1, 1, 0.24)
                                    }
                                }
                            }
                        }

                        HoverHandler {
                            onHoveredChanged: {
                                if (hovered)
                                    view.selectedIndex = themeCard.index
                            }
                            onPointChanged: {
                                if (hovered && view.selectedIndex !== themeCard.index)
                                    view.selectedIndex = themeCard.index
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.applyIndex(themeCard.index)
                        }
                    }
                }
            }

            // Smooth sliding selection highlight (exact ControlCenterView animation)
            Rectangle {
                id: selectionPill
                visible: themeModel.count > 0
                x: 0
                y: view.selectedIndex * (cardTrack.rowH + cardTrack.rowGap)
                width: cardTrack.width
                height: cardTrack.rowH
                radius: 16
                readonly property color accent: view.selectedThemeObj?.primary ?? Colors.primary
                color: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
                border.width: 1.5
                border.color: Qt.rgba(accent.r, accent.g, accent.b, 0.72)

                Behavior on y { enabled: view.active; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }
    }

    Item {
        id: footerRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.bottomMargin: 14
        height: 18

        Text {
            anchors.left: parent.left
            anchors.right: footerRight.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: view.selectedThemeObj
                  ? ((view.selectedThemeObj.wallName || view.selectedThemeObj.name) + " · " + String(view.selectedThemeObj.primary).toUpperCase())
                  : "Loading themes..."
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }

        Text {
            id: footerRight
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "󰌑 Enter   " + (themeModel.count > 0 ? (view.selectedIndex + 1) + " / " + themeModel.count : "0 / 0")
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }
    }
}
