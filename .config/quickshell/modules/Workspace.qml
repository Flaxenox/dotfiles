pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import ".."

Item {
    id: root

    readonly property real dotSize: 7
    readonly property real pillWidth: 15
    readonly property real gap: 10
    readonly property real step: root.dotSize + root.gap
    readonly property real padX: (root.pillWidth - root.dotSize) / 2
    readonly property int wsCount: 5

    readonly property int focusedId: Hyprland.focusedWorkspace?.id ?? 1
    readonly property int activeIndex: (root.focusedId >= 1 && root.focusedId <= root.wsCount)
        ? (root.focusedId - 1)
        : -1

    implicitWidth: (root.wsCount - 1) * root.step + root.dotSize + root.padX * 2
    implicitHeight: root.dotSize

    function workspaceForId(wsId) {
        const list = Hyprland.workspaces.values ?? []
        for (let i = 0; i < list.length; i++) {
            const ws = list[i]
            if (ws && ws.id === wsId)
                return ws
        }
        return null
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -5
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => {
            if (wheel.angleDelta.y > 0)
                Hyprland.dispatch("workspace e-1")
            else if (wheel.angleDelta.y < 0)
                Hyprland.dispatch("workspace e+1")
        }
    }

    Row {
        id: dotRow
        x: root.padX
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.gap

        Repeater {
            model: root.wsCount

            Item {
                id: dotSlot
                required property int index
                readonly property int wsId: index + 1
                readonly property bool isActive: root.focusedId === wsId
                readonly property var wsObj: root.workspaceForId(wsId)
                readonly property bool occupied: (wsObj?.toplevels?.values?.length ?? 0) > 0
                readonly property bool urgent: wsObj?.urgent ?? false

                width: root.dotSize
                height: root.dotSize

                Rectangle {
                    anchors.fill: parent
                    radius: root.dotSize / 2
                    scale: dotHover.hovered && !dotSlot.isActive ? 1.25 : 1.0
                    color: dotSlot.urgent
                        ? "#f38ba8"
                        : (dotSlot.occupied
                            ? Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.42)
                            : Colors.surfaceAlt)

                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }

                HoverHandler {
                    id: dotHover
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Hyprland.dispatch("workspace " + dotSlot.wsId)
                }
            }
        }
    }

    // Smooth sliding & stretching active capsule synced with Hyprland's wsSlide curve
    Rectangle {
        id: activePill
        visible: root.activeIndex >= 0
        readonly property real targetX: root.activeIndex >= 0 ? root.activeIndex * root.step : 0
        property real leadX: targetX
        property real trailX: targetX
        anchors.verticalCenter: parent.verticalCenter
        x: Math.min(activePill.leadX, activePill.trailX)
        width: root.pillWidth + Math.abs(activePill.leadX - activePill.trailX)
        height: root.dotSize
        radius: root.dotSize / 2
        color: Colors.secondary

        Behavior on leadX {
            NumberAnimation {
                duration: 240
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0]
            }
        }
        Behavior on trailX {
            NumberAnimation {
                duration: 400
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0]
            }
        }
    }
}
