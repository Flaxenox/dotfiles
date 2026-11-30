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

    implicitWidth: root.iconSize + 4
    implicitHeight: root.iconSize + 6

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

    // Three delicate rising & gently swaying steam wisps above the mug rim
    Repeater {
        model: [
            { baseX: -3.2, delay: 0,   drift: -1.4 },
            { baseX: -0.6, delay: 430, drift: 1.5  },
            { baseX: 2.0,  delay: 860, drift: -1.1 }
        ]

        delegate: Rectangle {
            id: wisp
            required property var modelData
            property real progress: 0.0

            width: 1.8
            height: 4.5
            radius: 0.9
            color: root.steamColor
            x: (root.width / 2 - 1) + modelData.baseX + Math.sin(progress * Math.PI * 2.0) * modelData.drift
            y: (root.height - root.iconSize) - progress * 6.5
            opacity: root.runningSteam ? Math.sin(progress * Math.PI) * 0.85 : 0.0
            scale: 0.75 + progress * 0.35
            visible: root.active

            SequentialAnimation on progress {
                running: root.runningSteam
                loops: Animation.Infinite
                PauseAnimation { duration: wisp.modelData.delay }
                NumberAnimation {
                    from: 0.0
                    to: 1.0
                    duration: 1280
                    easing.type: Easing.InOutSine
                }
            }
        }
    }
}
