pragma ComponentBehavior: Bound
import QtQuick
import ".."

Item {
    id: root

    property bool active: false
    property bool animateSteam: true
    property int iconSize: 15
    property color color: active ? Colors.primary : Colors.secondary
    property color steamColor: Colors.primary

    readonly property bool runningSteam: root.active && root.animateSteam && root.visible
    readonly property real s: root.iconSize / 15.0

    clip: false
    implicitWidth: root.iconSize + 4
    implicitHeight: root.iconSize + 8

    // Coffee cup glyph (Material Symbols Rounded: local_cafe)
    Text {
        id: cup
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        text: "\ue541"
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.iconSize
        font.variableAxes: ({ "FILL": root.active ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
        color: root.color
        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    // Three continuous curling steam wisps centered over the cup bowl
    // (local_cafe has its handle on the right, so the bowl center sits slightly left)
    Repeater {
        model: [
            { baseX: -3.8, delay: 0,   drift: -1.3 },
            { baseX: -1.2, delay: 400, drift: 1.4  },
            { baseX: 1.4,  delay: 800, drift: -1.1 }
        ]

        delegate: Rectangle {
            id: wisp
            required property var modelData
            property real progress: 0.0
            property bool started: false

            readonly property bool shouldAnimate: root.runningSteam && wisp.started

            width: Math.max(1.5, 1.9 * root.s)
            height: Math.max(3.8, 4.8 * root.s)
            radius: width / 2
            color: root.steamColor
            x: (root.width / 2 - width / 2)
               + modelData.baseX * root.s
               + Math.sin(progress * Math.PI * 2.0) * modelData.drift * root.s
            y: (root.height - root.iconSize * 0.88) - progress * (root.iconSize * 0.52 + 2.0)
            opacity: wisp.shouldAnimate ? Math.sin(progress * Math.PI) * 0.92 : 0.0
            scale: 0.72 + progress * 0.36
            visible: root.active

            function syncStart(): void {
                startTimer.stop()
                if (!root.runningSteam) {
                    wisp.started = false
                    wisp.progress = 0.0
                } else if (wisp.modelData.delay === 0) {
                    wisp.started = true
                } else if (!wisp.started) {
                    startTimer.restart()
                }
            }

            Component.onCompleted: wisp.syncStart()

            Connections {
                target: root
                function onRunningSteamChanged(): void {
                    wisp.syncStart()
                }
            }

            Timer {
                id: startTimer
                interval: wisp.modelData.delay
                repeat: false
                onTriggered: {
                    if (root.runningSteam)
                        wisp.started = true
                }
            }

            NumberAnimation on progress {
                running: wisp.shouldAnimate
                loops: Animation.Infinite
                from: 0.0
                to: 1.0
                duration: 1200
                easing.type: Easing.Linear
            }
        }
    }
}
