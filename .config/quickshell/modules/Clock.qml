pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

Row {
    id: root

    property color color: Colors.secondary
    property string fontFamily: "Gabarito"
    property int fontWeight: Font.ExtraBold
    property int fontSize: 18
    property string format: "HH:mm"

    spacing: 0

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property alias date: clock.date

    TextMetrics {
        id: digitMetrics
        font.family: root.fontFamily
        font.weight: root.fontWeight
        font.pixelSize: root.fontSize
        text: "8"
    }

    TextMetrics {
        id: colonMetrics
        font.family: root.fontFamily
        font.weight: root.fontWeight
        font.pixelSize: root.fontSize
        text: ":"
    }

    readonly property string timeStr: Qt.formatDateTime(clock.date, root.format)

    Repeater {
        model: root.timeStr.length

        Item {
            id: slot
            required property int index
            readonly property string ch: root.timeStr.charAt(index)
            readonly property bool isColon: ch === ":"

            width: Math.ceil(isColon ? colonMetrics.advanceWidth : digitMetrics.advanceWidth) + 1
            height: Math.ceil(digitMetrics.height)
            clip: true

            property string prevChar: ""
            property bool initialized: false

            onChChanged: {
                if (!initialized)
                    return
                if (ch === prevChar)
                    return
                rollAnim.stop()
                oldText.text = prevChar
                prevChar = ch
                newText.text = ch
                oldText.y = 0
                oldText.opacity = 1
                newText.y = slot.height
                newText.opacity = 0
                rollAnim.start()
            }

            Component.onCompleted: {
                prevChar = ch
                newText.text = ch
                newText.y = 0
                newText.opacity = 1
                oldText.opacity = 0
                initialized = true
            }

            Text {
                id: oldText
                width: slot.width
                height: slot.height
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: root.color
                font.family: root.fontFamily
                font.weight: root.fontWeight
                font.pixelSize: root.fontSize
            }

            Text {
                id: newText
                width: slot.width
                height: slot.height
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: root.color
                font.family: root.fontFamily
                font.weight: root.fontWeight
                font.pixelSize: root.fontSize
            }

            ParallelAnimation {
                id: rollAnim
                NumberAnimation {
                    target: oldText
                    property: "y"
                    from: 0
                    to: -slot.height
                    duration: 380
                    easing.type: Easing.OutQuint
                }
                NumberAnimation {
                    target: oldText
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: 300
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: newText
                    property: "y"
                    from: slot.height
                    to: 0
                    duration: 380
                    easing.type: Easing.OutQuint
                }
                NumberAnimation {
                    target: newText
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 340
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
