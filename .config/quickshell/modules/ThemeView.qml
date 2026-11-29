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
    property real wheelAccum: 0

    implicitWidth: 740
    implicitHeight: 228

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
        if (themePathView.currentIndex >= 0 && themePathView.currentIndex < themeModel.count)
            return themeModel.get(themePathView.currentIndex)
        return null
    }

    function refreshThemes(): void {
        syncThemesProc.running = false
        syncThemesProc.running = true
    }

    function focusList(): void {
        themePathView.forceActiveFocus()
        themeStateProc.running = true
        view.refreshThemes()
    }

    function selectCurrentTheme(): void {
        for (let i = 0; i < themeModel.count; i++) {
            if (themeModel.get(i).path === view.activeThemePath) {
                themePathView.currentIndex = i
                return
            }
        }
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
        themePathView.currentIndex = idx
        view.applyTheme(themeModel.get(idx))
        view.requestClose()
    }

    function stepSelection(delta: int): void {
        if (themeModel.count === 0)
            return
        if (delta > 0)
            themePathView.incrementCurrentIndex()
        else
            themePathView.decrementCurrentIndex()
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
                    themeModel.clear()
                    for (let i = 0; i < arr.length; i++)
                        themeModel.append(arr[i])
                    if (prevPath) {
                        for (let j = 0; j < themeModel.count; j++) {
                            if (themeModel.get(j).path === prevPath) {
                                themePathView.currentIndex = j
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
            text: "Current · " + view.currentThemeObj.name
                  + (view.currentThemeObj.wallName ? (" (" + view.currentThemeObj.wallName + ")") : "")
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }
    }

    PathView {
        id: themePathView
        anchors.top: parent.top
        anchors.topMargin: 46
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerRow.top
        anchors.bottomMargin: 12
        anchors.leftMargin: 12
        anchors.rightMargin: 12

        clip: true
        interactive: false
        model: themeModel
        focus: view.active
        cacheItemCount: 8

        readonly property real itemStep: 232
        readonly property real span: Math.max(1, pathItemCount) * itemStep

        pathItemCount: Math.max(1, Math.min(themeModel.count, 5))
        preferredHighlightBegin: 0.5
        preferredHighlightEnd: 0.5
        highlightRangeMode: PathView.StrictlyEnforceRange
        highlightMoveDuration: 300

        path: Path {
            startX: themePathView.width / 2 - themePathView.span / 2
            startY: themePathView.height / 2 + 2
            PathAttribute { name: "cardScale"; value: 0.88 }
            PathAttribute { name: "cardOpacity"; value: 0.0 }

            PathLine {
                x: themePathView.width / 2 - themePathView.itemStep
                y: themePathView.height / 2 + 2
            }
            PathAttribute { name: "cardScale"; value: 0.94 }
            PathAttribute { name: "cardOpacity"; value: 0.72 }

            PathLine {
                x: themePathView.width / 2
                y: themePathView.height / 2 - 2
            }
            PathAttribute { name: "cardScale"; value: 1.0 }
            PathAttribute { name: "cardOpacity"; value: 1.0 }

            PathLine {
                x: themePathView.width / 2 + themePathView.itemStep
                y: themePathView.height / 2 + 2
            }
            PathAttribute { name: "cardScale"; value: 0.94 }
            PathAttribute { name: "cardOpacity"; value: 0.72 }

            PathLine {
                x: themePathView.width / 2 + themePathView.span / 2
                y: themePathView.height / 2 + 2
            }
            PathAttribute { name: "cardScale"; value: 0.88 }
            PathAttribute { name: "cardOpacity"; value: 0.0 }
        }

        Keys.onLeftPressed: view.stepSelection(-1)
        Keys.onRightPressed: view.stepSelection(1)
        Keys.onEscapePressed: view.requestClose()
        Keys.onReturnPressed: view.applyIndex(themePathView.currentIndex)
        Keys.onEnterPressed: view.applyIndex(themePathView.currentIndex)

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
            readonly property bool isSelected: themePathView.currentIndex === index

            width: 224
            height: themePathView.height
            z: themeCard.isSelected ? 2 : 1
            scale: PathView.cardScale
            opacity: PathView.cardOpacity

            ClippingRectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 16
                color: themeCard.surface
                border.color: themeCard.isSelected
                              ? themeCard.primary
                              : (themeCard.isCurrent ? Colors.secondary : Colors.border)
                border.width: (themeCard.isCurrent || themeCard.isSelected) ? 2 : 1
                Behavior on border.color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                // Subtle top accent preview bar (mini dynamic-island aesthetic)
                Rectangle {
                    anchors.top: parent.top
                    anchors.topMargin: 10
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: themeCard.isSelected ? 64 : 48
                    height: 14
                    radius: 7
                    color: themeCard.bg
                    border.width: 1
                    border.color: Qt.rgba(Qt.color(themeCard.primary).r,
                                          Qt.color(themeCard.primary).g,
                                          Qt.color(themeCard.primary).b, 0.35)
                    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutQuint } }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 22
                        height: 4
                        radius: 2
                        color: themeCard.primary
                    }
                }

                // Active dot top-right if currently applied
                Rectangle {
                    visible: themeCard.isCurrent
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 10
                    width: 8
                    height: 8
                    radius: 4
                    color: themeCard.primary
                }

                // Theme name + source wallpaper name + palette circles directly underneath
                Column {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 8
                    width: parent.width - 24
                    spacing: 10

                    Column {
                        width: parent.width
                        spacing: 2

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: themeCard.name
                            font.family: "Gabarito"
                            font.weight: Font.Bold
                            font.pixelSize: 15
                            color: themeCard.primary
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: themeCard.wallName
                            font.family: "Gabarito"
                            font.weight: Font.Medium
                            font.pixelSize: 11
                            color: themeCard.secondary
                            opacity: 0.78
                        }
                    }

                    // Color circles underneath the theme name
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        scale: themeCard.isSelected ? 1.06 : 0.96
                        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }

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
                                width: 18
                                height: 18
                                radius: 9
                                color: modelData
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.20)
                            }
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (themePathView.currentIndex === themeCard.index)
                        view.applyIndex(themeCard.index)
                    else
                        themePathView.currentIndex = themeCard.index
                }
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
            width: Math.min(implicitWidth, 260)
            elide: Text.ElideRight
            text: view.selectedThemeObj
                  ? (view.selectedThemeObj.name + " · " + String(view.selectedThemeObj.primary).toUpperCase())
                  : "Loading themes..."
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "󰌑 Enter to Apply   " + (themeModel.count > 0 ? (themePathView.currentIndex + 1) + " / " + themeModel.count : "0 / 0")
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 12
            color: Colors.secondary
        }
    }
}
