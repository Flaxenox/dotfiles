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

    property string activePath: ""
    property string previewHex: Colors.primary.toString()
    property var themeCache: ({})
    property string pendingPreviewPath: ""
    property real wheelAccum: 0

    implicitWidth: 740
    implicitHeight: 228

    onActiveChanged: {
        if (active) {
            view.selectActiveWallpaper()
            stateReader.running = false
            stateReader.running = true
        }
    }

    function selectActiveWallpaper(): void {
        if (!view.activePath || wallModel.count === 0)
            return
        for (let i = 0; i < wallModel.count; i++) {
            const p = wallModel.get(i, "filePath") || ""
            if (p === view.activePath) {
                if (wallPathView.currentIndex !== i) {
                    const prevDur = wallPathView.highlightMoveDuration
                    wallPathView.highlightMoveDuration = 0
                    wallPathView.currentIndex = i
                    wallPathView.positionViewAtIndex(i, PathView.Center)
                    Qt.callLater(() => { wallPathView.highlightMoveDuration = prevDur })
                }
                return
            }
        }
    }

    function focusList(): void {
        wallPathView.forceActiveFocus()
    }

    function schedulePreview(): void {
        previewDelayTimer.restart()
    }

    function cancelPreview(): void {
        previewDelayTimer.stop()
    }

    readonly property string selectedPath: {
        if (wallModel.count === 0 || wallPathView.currentIndex < 0 || wallPathView.currentIndex >= wallModel.count)
            return ""
        return wallModel.get(wallPathView.currentIndex, "filePath") || ""
    }

    readonly property string selectedName: {
        if (wallModel.count === 0 || wallPathView.currentIndex < 0 || wallPathView.currentIndex >= wallModel.count)
            return "No wallpapers"
        const raw = wallModel.get(wallPathView.currentIndex, "fileBaseName") || ""
        return raw.replace(/_\d+x\d+$/, "")
    }

    readonly property string themeName: {
        const c = Qt.color(view.previewHex)
        const hex = c.toString().toUpperCase()
        if (c.hslSaturation < 0.12)
            return "Monochrome Dark · " + hex
        const deg = (c.hslHue < 0 ? 0 : c.hslHue) * 360
        let hueName = "Tonal"
        if (deg < 20 || deg >= 340) hueName = "Crimson"
        else if (deg < 48)           hueName = "Amber"
        else if (deg < 75)           hueName = "Gold"
        else if (deg < 140)          hueName = "Sage"
        else if (deg < 175)          hueName = "Emerald"
        else if (deg < 205)          hueName = "Teal"
        else if (deg < 245)          hueName = "Ocean"
        else if (deg < 285)          hueName = "Indigo"
        else if (deg < 320)          hueName = "Violet"
        else                         hueName = "Rose"
        return hueName + " Dark · " + hex
    }

    function updatePreview(): void {
        const path = view.selectedPath
        if (!path)
            return
        if (view.themeCache[path]) {
            view.previewHex = view.themeCache[path]
            return
        }
        view.pendingPreviewPath = path
        previewProc.command = [
            "matugen",
            "--dry-run",
            "--source-color-index", "0",
            "image", path,
            "--json", "hex"
        ]
        previewProc.running = false
        previewProc.running = true
    }

    onSelectedPathChanged: updatePreview()

    function applyWallpaper(path): void {
        if (!path || path.length === 0)
            return
        view.activePath = path
        applyProc.command = [
            "bash",
            "-c",
            '"$HOME/.config/quickshell/scripts/set-wall.sh" "$1"',
            "--",
            path
        ]
        applyProc.running = false
        applyProc.running = true
    }

    function applyIndex(index): void {
        if (index < 0 || index >= wallModel.count)
            return
        const path = wallModel.get(index, "filePath")
        if (!path)
            return
        wallPathView.currentIndex = index
        view.applyWallpaper(path)
        view.requestClose()
    }

    function stepSelection(delta): void {
        if (wallModel.count === 0)
            return
        if (delta > 0)
            wallPathView.incrementCurrentIndex()
        else
            wallPathView.decrementCurrentIndex()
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

    Timer {
        id: previewDelayTimer
        interval: 220
        repeat: false
        onTriggered: view.updatePreview()
    }

    Process {
        id: applyProc
    }

    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    const p = data?.colors?.primary?.dark?.color ?? data?.colors?.primary?.dark
                    if (typeof p === "string" && p.startsWith("#")) {
                        const cache = Object.assign({}, view.themeCache)
                        cache[view.pendingPreviewPath] = p
                        view.themeCache = cache
                        if (view.pendingPreviewPath === view.selectedPath)
                            view.previewHex = p
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: stateReader
        command: ["cat", StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "") + "/.cache/quickshell_wall"]
        running: true
        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() !== "") {
                    view.activePath = line.trim()
                    if (view.active)
                        view.selectActiveWallpaper()
                }
            }
        }
    }

    FolderListModel {
        id: wallModel
        folder: StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/dotfiles/wallpapers"
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        sortField: FolderListModel.Name
        onCountChanged: {
            view.selectActiveWallpaper()
            view.updatePreview()
        }
    }

    MouseArea {
        anchors.fill: parent
        z: 10
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => view.handleWheel(wheel)
    }

    Text {
        id: headerTitle
        text: "Wallpapers"
        font.family: "Gabarito"
        font.weight: Font.ExtraBold
        font.pixelSize: 16
        color: Colors.secondary
        x: 20
        y: 14
    }

    Row {
        id: themeRow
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
            color: view.previewHex
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        Text {
            text: view.themeName
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }
    }

    PathView {
        id: wallPathView
        anchors.top: parent.top
        anchors.topMargin: 46
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerRow.top
        anchors.bottomMargin: 12
        anchors.leftMargin: 12
        anchors.rightMargin: 12

        clip: true
        interactive: true
        model: wallModel
        focus: view.active
        cacheItemCount: 8

        readonly property real itemStep: 232
        readonly property real span: Math.max(1, pathItemCount) * itemStep

        pathItemCount: Math.max(1, Math.min(wallModel.count, 5))
        preferredHighlightBegin: 0.5
        preferredHighlightEnd: 0.5
        highlightRangeMode: PathView.StrictlyEnforceRange
        highlightMoveDuration: 220

        path: Path {
            startX: wallPathView.width / 2 - wallPathView.span / 2
            startY: wallPathView.height / 2 + 2
            PathAttribute { name: "cardScale"; value: 0.88 }
            PathAttribute { name: "cardOpacity"; value: 0.0 }

            PathLine {
                x: wallPathView.width / 2 - wallPathView.itemStep
                y: wallPathView.height / 2 + 2
            }
            PathAttribute { name: "cardScale"; value: 0.94 }
            PathAttribute { name: "cardOpacity"; value: 0.72 }

            PathLine {
                x: wallPathView.width / 2
                y: wallPathView.height / 2 - 2
            }
            PathAttribute { name: "cardScale"; value: 1.0 }
            PathAttribute { name: "cardOpacity"; value: 1.0 }

            PathLine {
                x: wallPathView.width / 2 + wallPathView.itemStep
                y: wallPathView.height / 2 + 2
            }
            PathAttribute { name: "cardScale"; value: 0.94 }
            PathAttribute { name: "cardOpacity"; value: 0.72 }

            PathLine {
                x: wallPathView.width / 2 + wallPathView.span / 2
                y: wallPathView.height / 2 + 2
            }
            PathAttribute { name: "cardScale"; value: 0.88 }
            PathAttribute { name: "cardOpacity"; value: 0.0 }
        }

        Keys.onLeftPressed: view.stepSelection(-1)
        Keys.onRightPressed: view.stepSelection(1)
        Keys.onEscapePressed: view.requestClose()
        Keys.onReturnPressed: view.applyIndex(wallPathView.currentIndex)
        Keys.onEnterPressed: view.applyIndex(wallPathView.currentIndex)

        delegate: Item {
            id: thumbWrap
            required property int index
            required property string filePath
            required property url fileUrl
            readonly property bool isCurrent: view.activePath === filePath
            readonly property bool isSelected: wallPathView.currentIndex === index

            width: 224
            height: wallPathView.height
            z: thumbWrap.isSelected ? 3 : (thumbHover.hovered ? 2 : 1)
            scale: PathView.cardScale
            opacity: !thumbWrap.isSelected && thumbHover.hovered ? Math.max(PathView.cardOpacity, 0.9) : PathView.cardOpacity

            ClippingRectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 16
                color: Colors.surfaceAlt
                scale: (!thumbWrap.isSelected && thumbHover.hovered) ? 1.03 : 1.0
                Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                border.color: thumbWrap.isSelected
                    ? view.previewHex
                    : (thumbHover.hovered ? Colors.primary : (thumbWrap.isCurrent ? Colors.secondary : Colors.border))
                border.width: (thumbWrap.isCurrent || thumbWrap.isSelected || thumbHover.hovered) ? 2 : 1
                Behavior on border.color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Image {
                    anchors.fill: parent
                    source: thumbWrap.fileUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 448
                    sourceSize.height: 252
                }
            }

            HoverHandler { id: thumbHover }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (wallPathView.currentIndex === thumbWrap.index)
                        view.applyIndex(thumbWrap.index)
                    else
                        wallPathView.currentIndex = thumbWrap.index
                }
                onDoubleClicked: view.applyIndex(thumbWrap.index)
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
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 180)
            elide: Text.ElideRight
            text: view.selectedName
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "󰌑 Enter to Apply   " + (wallModel.count > 0 ? (wallPathView.currentIndex + 1) + " / " + wallModel.count : "0 / 0")
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }
    }
}
