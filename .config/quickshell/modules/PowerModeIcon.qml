pragma ComponentBehavior: Bound
import QtQuick
import ".."

Item {
    id: root

    // "performance" | "balanced" | "battery"
    required property string modeId
    property bool active: false
    property bool highlighted: false
    property bool animate: true
    property int iconSize: 24
    property color accentColor: Colors.primary
    property color color: (root.active || root.highlighted) ? root.accentColor : Colors.secondary

    readonly property bool engaged: root.active || root.highlighted
    readonly property bool animRunning: root.animate && root.visible && root.engaged

    implicitWidth: root.iconSize + 14
    implicitHeight: root.iconSize + 10

    // Normalized [0, 1) phase driving continuous mode-specific icon motion
    property real cyclePhase: 0.0
    property real surgePop: 0.0

    onActiveChanged: {
        if (root.active && root.animate)
            surgeAnim.restart()
    }

    onHighlightedChanged: {
        if (root.highlighted && !root.active && root.animate)
            surgeAnim.restart()
    }

    SequentialAnimation {
        id: surgeAnim
        NumberAnimation {
            target: root
            property: "surgePop"
            from: 0.0
            to: 1.0
            duration: 130
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "surgePop"
            from: 1.0
            to: 0.0
            duration: 240
            easing.type: Easing.OutBack
            easing.overshoot: 1.1
        }
    }

    NumberAnimation {
        id: cycleAnim
        target: root
        property: "cyclePhase"
        from: 0.0
        to: 1.0
        duration: root.modeId === "performance" ? 1350 : (root.modeId === "balanced" ? 2100 : 2400)
        loops: Animation.Infinite
        running: root.animRunning
    }

    // Soft breathing radial glow behind the glyph when active or highlighted
    Rectangle {
        id: glowHalo
        anchors.centerIn: parent
        width: root.iconSize + 8
        height: root.iconSize + 8
        radius: width / 2
        color: root.accentColor
        opacity: root.animRunning
                 ? ((root.active ? 0.16 : 0.10) + 0.07 * Math.sin(root.cyclePhase * Math.PI * 2.0))
                 : 0.0
        scale: root.animRunning
               ? (0.94 + 0.12 * Math.sin(root.cyclePhase * Math.PI * 2.0) + root.surgePop * 0.18)
               : 0.8
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    // Smoothly morph glyph fill when engaged
    property real fillWeight: root.engaged ? 1.0 : 0.0
    Behavior on fillWeight { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    // Core Material Symbols Rounded glyph with per-mode kinematics
    Text {
        id: glyph
        anchors.centerIn: parent
        text: {
            if (root.modeId === "performance") return "\uea0b" // bolt
            if (root.modeId === "balanced")    return "\ueaf6" // balance
            return "\uea35"                                    // eco leaf
        }
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.iconSize
        font.variableAxes: ({
            "FILL": root.fillWeight,
            "GRAD": 0,
            "opsz": 24,
            "wght": Math.round(550 + root.fillWeight * 100)
        })
        color: root.color
        Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

        transformOrigin: root.modeId === "battery" ? Item.BottomLeft : Item.Center

        scale: {
            const base = root.engaged ? 1.05 : 1.0
            const burst = root.surgePop * 0.18
            if (!root.animRunning)
                return base + burst
            if (root.modeId === "performance")
                return base + burst + Math.max(0, Math.sin(root.cyclePhase * Math.PI * 4.0)) * 0.07
            if (root.modeId === "balanced")
                return base + burst + Math.cos(root.cyclePhase * Math.PI * 2.0) * 0.025
            return base + burst + Math.sin(root.cyclePhase * Math.PI * 2.0) * 0.03
        }

        rotation: {
            if (!root.animRunning)
                return 0.0
            const t = root.cyclePhase * Math.PI * 2.0
            if (root.modeId === "performance")
                return Math.sin(t * 2.0) * 3.5 + (root.surgePop * -8.0)
            if (root.modeId === "balanced")
                return Math.sin(t) * 8.5
            // Soft leaf sway in a gentle breeze
            return -2.5 + Math.sin(t) * 7.5
        }

        transform: Translate {
            y: !root.animRunning
               ? 0.0
               : (root.modeId === "balanced"
                  ? Math.cos(root.cyclePhase * Math.PI * 4.0) * -0.9
                  : (root.modeId === "performance" ? -root.surgePop * 1.6 : Math.sin(root.cyclePhase * Math.PI * 2.0) * -0.8))
        }
    }

    // Performance mode: 4 crackling electric spark rays darting outward from the bolt
    Repeater {
        model: root.modeId === "performance" ? [
            { angle: -42, dist: 14.5, dx:  7.0, dy: -6.5, delay: 0   },
            { angle: 138, dist: 14.5, dx: -7.0, dy:  6.5, delay: 290 },
            { angle:  32, dist: 14.0, dx:  8.0, dy:  3.0, delay: 580 },
            { angle: 212, dist: 14.0, dx: -8.0, dy: -3.0, delay: 870 }
        ] : []

        delegate: Rectangle {
            id: spark
            required property var modelData
            property real progress: 0.0

            width: 2.0
            height: 5.0
            radius: 1.0
            color: root.accentColor
            antialiasing: true
            rotation: modelData.angle + 90
            x: root.width / 2 - width / 2 + modelData.dx + Math.cos(modelData.angle * Math.PI / 180.0) * (progress * modelData.dist * 0.45)
            y: root.height / 2 - height / 2 + modelData.dy + Math.sin(modelData.angle * Math.PI / 180.0) * (progress * modelData.dist * 0.45)
            opacity: root.animRunning ? Math.sin(progress * Math.PI) * 0.92 : 0.0
            scale: 0.65 + progress * 0.45
            visible: root.engaged

            SequentialAnimation on progress {
                running: root.animRunning
                loops: Animation.Infinite
                PauseAnimation { duration: spark.modelData.delay }
                NumberAnimation {
                    from: 0.0
                    to: 1.0
                    duration: 820
                    easing.type: Easing.OutCubic
                }
                PauseAnimation { duration: 240 }
            }
        }
    }

    // Balanced mode: twin harmonic equilibrium dots gliding in counter-phase beside the scale pans
    Repeater {
        model: root.modeId === "balanced" ? [
            { side: -1, phaseOffset: 0.0 },
            { side:  1, phaseOffset: Math.PI }
        ] : []

        delegate: Rectangle {
            id: panOrb
            required property var modelData
            readonly property real angle: root.cyclePhase * Math.PI * 2.0 + modelData.phaseOffset

            width: 3.2
            height: 3.2
            radius: 1.6
            color: root.accentColor
            visible: root.engaged
            x: root.width / 2 - width / 2 + modelData.side * 13.5
            y: root.height / 2 - height / 2 + Math.sin(angle) * 3.4 - 1.0
            opacity: root.animRunning ? (0.48 + 0.42 * (0.5 - 0.5 * Math.sin(angle))) : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
    }

    // Battery mode: 3 gentle rising green eco motes drifting upward off the leaf
    Repeater {
        model: root.modeId === "battery" ? [
            { baseX: -2.0, drift: -2.2, delay: 0   },
            { baseX:  3.0, drift:  2.0, delay: 460 },
            { baseX:  7.5, drift: -1.6, delay: 920 }
        ] : []

        delegate: Rectangle {
            id: leafMote
            required property var modelData
            property real progress: 0.0

            width: 2.6
            height: 2.6
            radius: 1.3
            color: root.accentColor
            visible: root.engaged
            x: root.width / 2 - width / 2 + modelData.baseX + Math.sin(progress * Math.PI * 2.0) * modelData.drift
            y: root.height / 2 - 2.0 - progress * 11.5
            opacity: root.animRunning ? Math.sin(progress * Math.PI) * 0.88 : 0.0
            scale: 0.7 + Math.sin(progress * Math.PI) * 0.45

            SequentialAnimation on progress {
                running: root.animRunning
                loops: Animation.Infinite
                PauseAnimation { duration: leafMote.modelData.delay }
                NumberAnimation {
                    from: 0.0
                    to: 1.0
                    duration: 1450
                    easing.type: Easing.InOutSine
                }
            }
        }
    }
}
