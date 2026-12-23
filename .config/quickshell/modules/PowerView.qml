pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    property bool caffeineEnabled: false
    property int selectedIndex: 0

    signal requestClose()
    signal requestLock()
    signal requestLogout()
    signal toggleCaffeine()

    readonly property real cardW: 400
    readonly property real cardH: 130

    readonly property var actions: [
        { id: "lock",     label: "Lock",     icon: "\ue897", danger: false },
        { id: "sleep",    label: "Sleep",    icon: "\uef44", danger: false },
        { id: "reboot",   label: "Reboot",   icon: "\uf053", danger: false },
        { id: "shutdown", label: "Shutdown", icon: "\ue8ac", danger: true  },
        { id: "logout",   label: "Log Out",  icon: "\ue9ba", danger: false }
    ]

    function resetSelection(): void {
        view.selectedIndex = 0
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function moveSelection(delta: int): void {
        const len = view.actions.length
        view.selectedIndex = (view.selectedIndex + delta + len) % len
    }

    function triggerAction(idx: int): void {
        if (idx < 0 || idx >= view.actions.length)
            return
        const act = view.actions[idx].id
        view.requestClose()
        if (act === "lock") {
            view.requestLock()
        } else if (act === "sleep") {
            view.requestLock()
            suspendDelayTimer.restart()
        } else if (act === "reboot") {
            rebootProc.running = true
        } else if (act === "shutdown") {
            poweroffProc.running = true
        } else if (act === "logout") {
            view.requestLogout()
            logoutDelayTimer.restart()
        }
    }

    Keys.onLeftPressed: view.moveSelection(-1)
    Keys.onRightPressed: view.moveSelection(1)
    Keys.onReturnPressed: view.triggerAction(view.selectedIndex)
    Keys.onEnterPressed: view.triggerAction(view.selectedIndex)
    Keys.onEscapePressed: view.requestClose()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_H) {
            view.moveSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_L) {
            view.moveSelection(1)
            event.accepted = true
        }
    }

    Timer {
        id: suspendDelayTimer
        interval: 120
        repeat: false
        onTriggered: suspendProc.running = true
    }

    Timer {
        id: logoutDelayTimer
        interval: 380
        repeat: false
        onTriggered: logoutProc.running = true
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
    }

    Process {
        id: rebootProc
        command: ["systemctl", "reboot"]
    }

    Process {
        id: poweroffProc
        command: ["systemctl", "poweroff"]
    }
    Process {
        id: logoutProc
        command: [
            "/bin/sh", "-c",
            "hyprctl clients -j | python3 -c 'import json,subprocess,sys; [subprocess.run([\"hyprctl\",\"dispatch\",\"hl.dsp.window.close({ window = \\\"address:\" + c[\"address\"] + \"\\\" })\"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) for c in json.load(sys.stdin) if c.get(\"address\")]'; hyprctl dispatch 'hl.dsp.focus({ workspace = 1 })' >/dev/null 2>&1 || true"
        ]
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
            text: "Power"
            font.family: "Gabarito"
            font.weight: Font.ExtraBold
            font.pixelSize: 16
            color: Colors.secondary
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Caffeine toggle button (coffee cup with steam when enabled)
            Rectangle {
                id: caffBtn
                width: 28
                height: 24
                radius: 12
                color: view.caffeineEnabled
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, caffHover.hovered ? 0.28 : 0.18)
                       : (caffHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55))
                border.width: 1
                border.color: view.caffeineEnabled
                              ? Colors.primary
                              : (caffHover.hovered ? Colors.secondary : Colors.border)
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                HoverHandler { id: caffHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.toggleCaffeine()
                }

                CaffeineIcon {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    active: view.caffeineEnabled
                    animateSteam: view.active
                    iconSize: 15
                    color: view.caffeineEnabled ? Colors.primary : (caffHover.hovered ? Colors.text : Colors.secondary)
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
        anchors.topMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.actions.length * 68 + (view.actions.length - 1) * 8
        height: 68

        readonly property color activeAccent: view.actions[view.selectedIndex].danger ? "#f38ba8" : Colors.primary

        // Static subtle tile slots
        Row {
            anchors.fill: parent
            spacing: 8

            Repeater {
                model: view.actions

                delegate: Rectangle {
                    width: 68
                    height: 68
                    radius: 16
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border
                }
            }
        }

        // Smooth sliding selection highlight
        Rectangle {
            id: selectionPill
            x: view.selectedIndex * (68 + 8)
            y: 0
            width: 68
            height: 68
            radius: 16
            color: Qt.rgba(tileTrack.activeAccent.r, tileTrack.activeAccent.g, tileTrack.activeAccent.b, 0.18)
            border.width: 1
            border.color: Qt.rgba(tileTrack.activeAccent.r, tileTrack.activeAccent.g, tileTrack.activeAccent.b, 0.65)

            Behavior on x { enabled: view.active; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        // Interactive tile content on top
        Row {
            anchors.fill: parent
            spacing: 8

            Repeater {
                model: view.actions

                delegate: Item {
                    id: tileItem
                    required property int index
                    required property var modelData
                    readonly property bool selected: view.selectedIndex === index
                    readonly property color accent: modelData.danger ? "#f38ba8" : Colors.primary

                    width: 68
                    height: 68

                    HoverHandler {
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
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerAction(tileItem.index)
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 5
                        scale: tileItem.selected ? 1.06 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tileItem.modelData.icon
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 22
                            font.variableAxes: ({ "FILL": tileItem.selected ? 1 : 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                            color: tileItem.selected ? tileItem.accent : Colors.secondary
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tileItem.modelData.label
                            font.family: "Rubik"
                            font.weight: tileItem.selected ? Font.Medium : Font.Normal
                            font.pixelSize: 11
                            color: tileItem.selected ? tileItem.accent : Colors.text
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }
    }
}
