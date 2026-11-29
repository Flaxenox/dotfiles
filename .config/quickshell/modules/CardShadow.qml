pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

RectangularShadow {
    required property Rectangle target

    anchors.fill: target
    radius: target.radius
    blur: 18
    spread: 0
    offset: Qt.vector2d(0, 3)
    color: Qt.rgba(0, 0, 0, 0.58)
    opacity: target.opacity
    visible: opacity > 0
}
