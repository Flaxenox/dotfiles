import QtQuick.Effects
import ".."
import QtQuick
import Quickshell
PanelWindow {
  anchors { top: true; right: true; left: true}
  mask: Region { item: pill }
  margins { top: -4 }
  implicitWidth: 250
  implicitHeight: 130
  exclusiveZone: 50
  color: 'transparent'
  MultiEffect {
    anchors.fill: pill
    source: pill
    shadowEnabled: true
    shadowBlur: 0.7
    shadowOpacity: 0.7
    shadowVerticalOffset: 3
    shadowColor: 'black'
  }
  SystemClock {
    id: clock
    precision: SystemClock.Minutes
  }
  Rectangle {
    id: pill                                                                                                                        
    anchors.top: parent.top
    anchors.topMargin: 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: hover.hovered ? 500 : 90
    height: hover.hovered ? 100 : 40
    radius: hover.hovered ? 24 : 30
    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic}}
    Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic}}
    Behavior on radius { NumberAnimation { duration: 220; easing.type: Easing.OutCubic}}
    color: '#1e2019'
    HoverHandler {
      id: hover
    }
    Text { 
      x: hover.hovered ? 20 : (pill.width - width) / 2
      Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
      y: hover.hovered ? 12 : (40 - height) / 2
      Behavior on y {NumberAnimation{ duration: 220; easing.type: Easing.OutCubic } }
      color: Colors.secondary
      text: Qt.formatDateTime(clock.date, "HH:mm")
      font.family: 'Gabarito'
      font.weight: Font.ExtraBold
      font.pixelSize: 18
    }
    Workspace {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom ; anchors.bottomMargin: 18
      opacity: hover.hovered ? 1 : 0 ; visible: opacity > 0
      Behavior on opacity {NumberAnimation { duration: 180 } }
    }
  }
}
