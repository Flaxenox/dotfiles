pragma ComponentBehavior: Bound
import QtQuick
import ".."

Item {
    id: root

    property color dotColor: Colors.secondary
    property real dotSize: 7.5
    property int entryDelay: 0

    width: dotSize
    height: 40

    readonly property var glideCurve: [0.25, 0.80, 0.30, 1.0, 1.0, 1.0]

    // Motion trail ghost 2 (furthest behind)
    Rectangle {
        id: trail2
        width: root.dotSize * 0.60
        height: root.dotSize * 0.60
        radius: height / 2
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        color: root.dotColor
        antialiasing: true
        smooth: true
        opacity: 0
        transform: [
            Translate { id: trail2Move; y: 10 },
            Scale {
                id: trail2Scale
                origin.x: trail2.width / 2
                origin.y: trail2.height / 2
                xScale: 0.58
                yScale: 1.50
            }
        ]
    }

    // Motion trail ghost 1 (closer behind)
    Rectangle {
        id: trail1
        width: root.dotSize * 0.78
        height: root.dotSize * 0.78
        radius: height / 2
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        color: root.dotColor
        antialiasing: true
        smooth: true
        opacity: 0
        transform: [
            Translate { id: trail1Move; y: 10 },
            Scale {
                id: trail1Scale
                origin.x: trail1.width / 2
                origin.y: trail1.height / 2
                xScale: 0.50
                yScale: 1.62
            }
        ]
    }

    // Main dot: rises smoothly with no snap, liquid vertical-oval -> soft wide -> circle
    Rectangle {
        id: mainDot
        width: root.dotSize
        height: root.dotSize
        radius: height / 2
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        color: root.dotColor
        antialiasing: true
        smooth: true
        opacity: 0
        transform: [
            Translate { id: mainMove; y: 10 },
            Scale {
                id: mainScale
                origin.x: mainDot.width / 2
                origin.y: mainDot.height / 2
                xScale: 0.42
                yScale: 1.78
            }
        ]
    }

    Timer {
        id: delayTimer
        interval: Math.max(0, root.entryDelay)
        repeat: false
        onTriggered: riseAnim.start()
    }

    Component.onCompleted: {
        if (root.entryDelay > 0)
            delayTimer.start()
        else
            riseAnim.start()
    }

    ParallelAnimation {
        id: riseAnim

        // Smooth visible fade-in so the oval shape reads clearly from the start.
        NumberAnimation {
            target: mainDot
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 130
            easing.type: Easing.InOutCubic
        }

        // Balanced ease-in-out rise (no abrupt jump on the first frames).
        NumberAnimation {
            target: mainMove
            property: "y"
            from: 10
            to: 0
            duration: 280
            easing.type: Easing.InOutCubic
        }

        // Liquid vertical oval -> gentle wide droplet settle -> crisp circle.
        SequentialAnimation {
            ParallelAnimation {
                NumberAnimation { target: mainScale; property: "xScale"; from: 0.42; to: 1.15; duration: 240; easing.type: Easing.InOutCubic }
                NumberAnimation { target: mainScale; property: "yScale"; from: 1.78; to: 0.87; duration: 240; easing.type: Easing.InOutCubic }
            }
            ParallelAnimation {
                NumberAnimation { target: mainScale; property: "xScale"; to: 0.96; duration: 150; easing.type: Easing.InOutSine }
                NumberAnimation { target: mainScale; property: "yScale"; to: 1.04; duration: 150; easing.type: Easing.InOutSine }
            }
            ParallelAnimation {
                NumberAnimation { target: mainScale; property: "xScale"; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
                NumberAnimation { target: mainScale; property: "yScale"; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        // Trail 1: soft lagged streak gliding behind the dot.
        SequentialAnimation {
            PauseAnimation { duration: 35 }
            ParallelAnimation {
                SequentialAnimation {
                    NumberAnimation { target: trail1; property: "opacity"; from: 0.0; to: 0.36; duration: 85; easing.type: Easing.InOutSine }
                    NumberAnimation { target: trail1; property: "opacity"; to: 0.0; duration: 200; easing.type: Easing.InOutSine }
                }
                NumberAnimation { target: trail1Move; property: "y"; from: 10; to: 0; duration: 260; easing.type: Easing.InOutCubic }
                NumberAnimation { target: trail1Scale; property: "xScale"; from: 0.50; to: 1.0; duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: root.glideCurve }
                NumberAnimation { target: trail1Scale; property: "yScale"; from: 1.62; to: 1.0; duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: root.glideCurve }
            }
        }

        // Trail 2: fainter echo behind trail 1.
        SequentialAnimation {
            PauseAnimation { duration: 70 }
            ParallelAnimation {
                SequentialAnimation {
                    NumberAnimation { target: trail2; property: "opacity"; from: 0.0; to: 0.20; duration: 80; easing.type: Easing.InOutSine }
                    NumberAnimation { target: trail2; property: "opacity"; to: 0.0; duration: 185; easing.type: Easing.InOutSine }
                }
                NumberAnimation { target: trail2Move; property: "y"; from: 10; to: 0; duration: 245; easing.type: Easing.InOutCubic }
                NumberAnimation { target: trail2Scale; property: "xScale"; from: 0.58; to: 1.0; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.glideCurve }
                NumberAnimation { target: trail2Scale; property: "yScale"; from: 1.50; to: 1.0; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.glideCurve }
            }
        }
    }
}
