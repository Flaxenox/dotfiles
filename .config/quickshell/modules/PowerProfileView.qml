pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.UPower
import ".."

Item {
    id: view

    required property bool active
    property int selectedIndex: 1

    signal requestClose()

    readonly property real cardW: 360
    readonly property real cardH: 142
    readonly property real tileW: 104
    readonly property real tileH: 76
    readonly property real tileGap: 8

    readonly property var modes: [
        { id: "performance", label: "Performance", sub: "Max speed", profile: PowerProfile.Performance },
        { id: "balanced",    label: "Balanced",    sub: "Everyday",  profile: PowerProfile.Balanced    },
        { id: "battery",     label: "Battery",     sub: "Eco saver", profile: PowerProfile.PowerSaver  }
    ]

    function accentFor(modeId: string): color {
        if (modeId === "performance") return "#fab387"
        if (modeId === "battery")     return "#a6e3a1"
        return Colors.primary
    }

    function indexForProfile(prof: int): int {
        for (let i = 0; i < view.modes.length; i++) {
            if (view.modes[i].profile === prof)
                return i
        }
        return 1
    }

    function syncToCurrent(): void {
        view.selectedIndex = view.indexForProfile(PowerProfiles.profile)
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function moveSelection(delta: int): void {
        const len = view.modes.length
        for (let step = 1; step <= len; step++) {
            const candidate = (view.selectedIndex + delta * step + len * 2) % len
            if (view.isTileAvailable(candidate)) {
                view.selectedIndex = candidate
                return
            }
        }
    }

    function isTileAvailable(idx: int): bool {
        if (idx < 0 || idx >= view.modes.length)
            return false
        if (view.modes[idx].profile === PowerProfile.Performance)
            return PowerProfiles.hasPerformanceProfile
        return true
    }

    function applyMode(idx: int): void {
        if (!view.isTileAvailable(idx))
            return
        view.selectedIndex = idx
        PowerProfiles.profile = view.modes[idx].profile
    }

    function cycleNext(): void {
        const current = view.indexForProfile(PowerProfiles.profile)
        for (let step = 1; step <= view.modes.length; step++) {
            const nextIdx = (current + step) % view.modes.length
            if (view.isTileAvailable(nextIdx)) {
                view.applyMode(nextIdx)
                return
            }
        }
    }

    Keys.onLeftPressed: view.moveSelection(-1)
    Keys.onRightPressed: view.moveSelection(1)
    Keys.onReturnPressed: view.applyMode(view.selectedIndex)
    Keys.onEnterPressed: view.applyMode(view.selectedIndex)
    Keys.onSpacePressed: view.applyMode(view.selectedIndex)
    Keys.onEscapePressed: view.requestClose()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_H) {
            view.moveSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_L || event.key === Qt.Key_Tab) {
            view.moveSelection(1)
            event.accepted = true
        } else if (event.key === Qt.Key_1) {
            view.applyMode(0)
            event.accepted = true
        } else if (event.key === Qt.Key_2) {
            view.applyMode(1)
            event.accepted = true
        } else if (event.key === Qt.Key_3) {
            view.applyMode(2)
            event.accepted = true
        }
    }

    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 24

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Battery Mode"
            font.family: "Gabarito"
            font.weight: Font.ExtraBold
            font.pixelSize: 16
            color: Colors.secondary
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Subtle live battery percentage pill when battery hardware is present
            Rectangle {
                visible: UPower.displayDevice?.isLaptopBattery ?? false
                width: batRow.implicitWidth + 14
                height: 20
                radius: 10
                color: Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.7)
                border.width: 1
                border.color: Colors.border

                Row {
                    id: batRow
                    anchors.centerIn: parent
                    spacing: 4

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: view.accentFor(view.modes[view.indexForProfile(PowerProfiles.profile)].id)
                        Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property int pct: Math.round((UPower.displayDevice?.percentage ?? 0) * 100)
                        text: (UPower.onBattery ? "" : "AC · ") + pct + "%"
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 11
                        color: Colors.textMuted
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Esc"
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
            }
        }
    }

    Item {
        id: tileTrack
        anchors.top: headerRow.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.modes.length * view.tileW + (view.modes.length - 1) * view.tileGap
        height: view.tileH

        readonly property color selectedAccent: view.accentFor(view.modes[view.selectedIndex].id)

        // Base slot cards
        Row {
            anchors.fill: parent
            spacing: view.tileGap

            Repeater {
                model: view.modes

                delegate: Rectangle {
                    id: slotCard
                    required property int index
                    required property var modelData
                    readonly property bool isCurrent: PowerProfiles.profile === modelData.profile
                    readonly property color modeAccent: view.accentFor(modelData.id)

                    width: view.tileW
                    height: view.tileH
                    radius: 16
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: slotCard.isCurrent
                                  ? Qt.rgba(modeAccent.r, modeAccent.g, modeAccent.b, 0.45)
                                  : Colors.border
                    Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
            }
        }

        // Smooth sliding focus/selection highlight pill
        Rectangle {
            id: selectionPill
            x: view.selectedIndex * (view.tileW + view.tileGap)
            y: 0
            width: view.tileW
            height: view.tileH
            radius: 16
            color: Qt.rgba(tileTrack.selectedAccent.r, tileTrack.selectedAccent.g, tileTrack.selectedAccent.b, 0.16)
            border.width: 1
            border.color: Qt.rgba(tileTrack.selectedAccent.r, tileTrack.selectedAccent.g, tileTrack.selectedAccent.b, 0.65)

            Behavior on x { enabled: view.active; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        // Interactive tiles with bespoke animated icons
        Row {
            anchors.fill: parent
            spacing: view.tileGap

            Repeater {
                model: view.modes

                delegate: Item {
                    id: tileItem
                    required property int index
                    required property var modelData
                    readonly property bool selected: view.selectedIndex === index
                    readonly property bool isCurrent: PowerProfiles.profile === modelData.profile
                    readonly property bool available: view.isTileAvailable(index)
                    readonly property color accent: view.accentFor(modelData.id)

                    width: view.tileW
                    height: view.tileH
                    opacity: tileItem.available ? 1.0 : 0.4

                    HoverHandler {
                        enabled: tileItem.available
                        onHoveredChanged: {
                            if (hovered)
                                view.selectedIndex = tileItem.index
                        }
                        onPointChanged: {
                            if (hovered && view.selectedIndex !== tileItem.index)
                                view.selectedIndex = tileItem.index
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: tileItem.available
                        cursorShape: tileItem.available ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: view.applyMode(tileItem.index)
                        onDoubleClicked: {
                            view.applyMode(tileItem.index)
                            view.requestClose()
                        }
                    }

                    // Active mode pip in top-right corner
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 8
                        anchors.rightMargin: 8
                        width: 6
                        height: 6
                        radius: 3
                        color: tileItem.accent
                        opacity: tileItem.isCurrent ? 1.0 : 0.0
                        scale: tileItem.isCurrent ? 1.0 : 0.4
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale   { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        scale: (tileItem.selected || tileItem.isCurrent) ? 1.04 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        PowerModeIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            modeId: tileItem.modelData.id
                            active: tileItem.isCurrent
                            highlighted: tileItem.selected
                            animate: view.active
                            iconSize: 23
                            accentColor: tileItem.accent
                            color: (tileItem.isCurrent || tileItem.selected) ? tileItem.accent : Colors.secondary
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tileItem.modelData.label
                            font.family: "Rubik"
                            font.weight: tileItem.isCurrent ? Font.DemiBold : (tileItem.selected ? Font.Medium : Font.Normal)
                            font.pixelSize: 12
                            color: (tileItem.isCurrent || tileItem.selected) ? tileItem.accent : Colors.text
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tileItem.modelData.sub
                            font.family: "Rubik"
                            font.pixelSize: 10
                            color: tileItem.isCurrent
                                   ? Qt.rgba(tileItem.accent.r, tileItem.accent.g, tileItem.accent.b, 0.8)
                                   : Colors.textMuted
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }
    }
}
