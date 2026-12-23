pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Non-blinking VS Code-style expanding/shrinking block cursor.
// Steady opacity; while idle it smoothly expands and shrinks vertically from
// center, and while typing/moving it stays full height with a horizontal trail.
Item {
    id: root

    required property TextInput target
    required property bool active
    property real baseWidth: 8
    property real baseHeight: 18
    property real popWidthBoost: 3
    property real popHeightBoost: 2
    property real offsetX: 1
    property real maxRadius: 4
    property color cursorColor: Colors.primary
    property real cursorOpacity: 0.92

    z: -1
    anchors.fill: parent
    visible: root.active

    readonly property real targetX: root.target.cursorRectangle.x
    property real leadX: targetX
    property real trailX: targetX
    property bool isTyping: false
    property bool popActive: false
    property real popAmt: popActive ? 1.0 : 0.0
    property real breathScale: 1.0

    Behavior on leadX {
        enabled: root.active
        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
    }
    Behavior on trailX {
        enabled: root.active
        NumberAnimation { duration: 175; easing.type: Easing.OutCubic }
    }
    Behavior on popAmt {
        enabled: root.active
        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
    }

    SequentialAnimation on breathScale {
        running: root.active && !root.isTyping
        loops: Animation.Infinite
        NumberAnimation { to: 0.08; duration: 480; easing.type: Easing.InOutCubic }
        NumberAnimation { to: 1.0; duration: 480; easing.type: Easing.InOutCubic }
    }

    NumberAnimation {
        id: breathResetAnim
        target: root
        property: "breathScale"
        to: 1.0
        duration: 90
        easing.type: Easing.OutCubic
    }

    function pulse(): void {
        root.isTyping = true
        root.popActive = true
        breathResetAnim.restart()
        popTimer.restart()
        idleTimer.restart()
    }

    onActiveChanged: {
        if (!root.active) {
            popTimer.stop()
            idleTimer.stop()
            breathResetAnim.stop()
            root.isTyping = false
            root.popActive = false
            root.breathScale = 1.0
        }
    }

    Connections {
        target: root.target
        function onTextChanged(): void {
            if (root.active)
                root.pulse()
        }
        function onCursorPositionChanged(): void {
            if (root.active)
                root.pulse()
        }
    }

    Timer {
        id: popTimer
        interval: 95
        repeat: false
        onTriggered: root.popActive = false
    }

    Timer {
        id: idleTimer
        interval: 480
        repeat: false
        onTriggered: root.isTyping = false
    }

    Rectangle {
        id: cursorRect
        readonly property real span: Math.abs(root.leadX - root.trailX)
        x: Math.min(root.leadX, root.trailX) + root.offsetX
        anchors.verticalCenter: parent.verticalCenter
        width: root.baseWidth + span + root.popWidthBoost * root.popAmt
        height: Math.max(0, (root.baseHeight + root.popHeightBoost * root.popAmt) * root.breathScale)
        radius: Math.min(root.maxRadius, height / 2)
        color: root.cursorColor
        opacity: root.cursorOpacity
    }
}
