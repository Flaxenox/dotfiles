pragma ComponentBehavior: Bound
import QtQuick
import ".."

Item {
    id: view

    // "volume" | "mic" | "brightness"
    property string kind: "volume"
    property real value: 0.0
    property bool muted: false

    property real slashLeft: 0.0
    property real slashRight: 0.0
    property bool animateBar: true

    signal valueScrubbed(real v)
    signal iconClicked()

    readonly property bool isMuted: (view.kind === "volume" || view.kind === "mic") && view.muted
    readonly property real cardW: view.isMuted ? 56 : 230
    readonly property real cardH: 46
    readonly property real displayFrac: view.isMuted ? 0.0 : Math.max(0.0, Math.min(1.0, view.value))
    readonly property color accentColor: view.isMuted ? "#f38ba8" : Colors.primary

    // Smooth, immediate tracked value for rolling & shading the brightness sun
    property real animatedValue: view.displayFrac
    Behavior on animatedValue {
        enabled: view.animateBar
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    function openFresh(k: string, val: real, isM: bool): void {
        muteSlashAnim.stop()
        unmuteSlashAnim.stop()
        freshSlashDelay.stop()
        view.animateBar = false
        view.kind = k
        view.value = val
        view.muted = isM
        if ((k === "volume" || k === "mic") && isM) {
            view.slashLeft = 0.0
            view.slashRight = 0.0
            freshSlashDelay.restart()
        } else {
            view.slashLeft = 0.0
            view.slashRight = 0.0
        }
        Qt.callLater(() => { view.animateBar = true })
    }

    Timer {
        id: freshSlashDelay
        interval: 80
        repeat: false
        onTriggered: {
            if (view.isMuted)
                muteSlashAnim.restart()
        }
    }

    onIsMutedChanged: {
        freshSlashDelay.stop()
        if (view.isMuted) {
            unmuteSlashAnim.stop()
            view.slashLeft = 0.0
            view.slashRight = 0.0
            muteSlashAnim.restart()
        } else {
            muteSlashAnim.stop()
            if (view.slashRight > view.slashLeft) {
                view.slashLeft = 0.0
                view.slashRight = 1.0
                unmuteSlashAnim.restart()
            } else {
                view.slashLeft = 0.0
                view.slashRight = 0.0
            }
        }
    }

    NumberAnimation {
        id: muteSlashAnim
        target: view
        property: "slashRight"
        from: 0.0
        to: 1.0
        duration: 210
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: unmuteSlashAnim
        target: view
        property: "slashLeft"
        from: 0.0
        to: 1.0
        duration: 190
        easing.type: Easing.OutCubic
    }

    // Use un-slashed base icon for volume/mic so our animated diagonal line draws the mute slash
    readonly property string iconGlyph: {
        if (view.kind === "brightness")
            return "\ue518"     // light_mode sun (rolls + loses FILL/shade)
        if (view.kind === "mic")
            return "\ue029"     // mic
        if (view.value <= 0.005 && !view.isMuted)
            return "\ue04e"     // volume_mute (speaker with no waves)
        if (view.value <= 0.33 && !view.isMuted)
            return "\ue04d"     // volume_down
        return "\ue050"         // volume_up
    }

    readonly property color iconColor: {
        if (view.isMuted)
            return "#f38ba8"
        if (view.kind === "brightness") {
            const t = view.animatedValue
            const base = Colors.textMuted
            const hi = Colors.primary
            return Qt.rgba(
                base.r + (hi.r - base.r) * t,
                base.g + (hi.g - base.g) * t,
                base.b + (hi.b - base.b) * t,
                0.65 + 0.35 * t
            )
        }
        return Colors.primary
    }

    // Icon button (centered when muted; left-aligned when slider is shown)
    Item {
        id: iconSlot
        x: view.isMuted ? (view.width - width) / 2 : 13
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        scale: view.isMuted ? 1.04 : 1.0
        transformOrigin: Item.Center

        Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.85 } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }

        Text {
            id: iconGlyphText
            anchors.centerIn: parent
            text: view.iconGlyph
            font.family: "Material Symbols Rounded"
            font.pixelSize: 20
            font.variableAxes: view.kind === "brightness"
                ? ({ "FILL": Math.max(0.0, 1.0 - view.animatedValue), "GRAD": 0, "opsz": 24, "wght": Math.round(650 - 200 * view.animatedValue) })
                : ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
            color: view.iconColor
            rotation: view.kind === "brightness" ? (view.animatedValue * 270) : 0
            transformOrigin: Item.Center

            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.InOutCubic } }
        }

        // Animated diagonal slash (left-to-right enter on mute, left-to-right wipe out on unmute)
        Item {
            id: slashContainer
            anchors.centerIn: parent
            width: 24
            height: 5
            rotation: 45
            transformOrigin: Item.Center
            visible: view.slashRight > view.slashLeft

            // Subtle cutout halo behind the slash for clean separation
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: slashContainer.width * view.slashLeft - 0.5
                width: Math.max(0, slashContainer.width * (view.slashRight - view.slashLeft) + 1.0)
                height: 4.5
                radius: height / 2
                color: "#1e2019"
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: slashContainer.width * view.slashLeft
                width: Math.max(0, slashContainer.width * (view.slashRight - view.slashLeft))
                height: 2.2
                radius: height / 2
                color: "#f38ba8"
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: view.kind === "volume" || view.kind === "mic"
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: view.iconClicked()
        }
    }

    // Interactive smooth slider bar (hidden when muted)
    Item {
        id: barHit
        anchors.left: iconSlot.right
        anchors.leftMargin: 11
        anchors.right: parent.right
        anchors.rightMargin: 15
        anchors.verticalCenter: parent.verticalCenter
        height: 28
        opacity: view.isMuted ? 0.0 : 1.0
        scale: view.isMuted ? 0.86 : 1.0
        transformOrigin: Item.Left
        visible: opacity > 0

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.75 } }

        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 7
            radius: 3.5
            clip: true
            color: Qt.rgba(view.accentColor.r, view.accentColor.g, view.accentColor.b, 0.20)

            Rectangle {
                id: fillBar
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                radius: parent.radius
                width: track.width * view.displayFrac
                color: view.accentColor

                Behavior on width {
                    enabled: view.animateBar
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: !view.isMuted
            cursorShape: Qt.PointingHandCursor
            function applyPos(xPos: real): void {
                const raw = Math.max(0.0, Math.min(1.0, xPos / Math.max(1, width)))
                const stepped = Math.round(raw * 20) / 20
                view.valueScrubbed(stepped)
            }
            onPressed: (mouse) => applyPos(mouse.x)
            onPositionChanged: (mouse) => {
                if (pressed)
                    applyPos(mouse.x)
            }
        }
    }
}
