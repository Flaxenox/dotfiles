import ".."
import QtQuick
import Quickshell
import Quickshell.Services.UPower
PanelWindow {
  id: pillPanel
  property bool wallpaperOpen: false
  readonly property alias hovered: hover.hovered
  anchors { top: true }
  mask: Region { item: hoverHit }
  margins { top: -4 }
  implicitWidth: 560
  implicitHeight: 145
  exclusiveZone: 50
  color: 'transparent'

  Item {
    id: hoverHit
    anchors.top: parent.top
    anchors.topMargin: 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: hover.hovered ? 500 : 90
    height: hover.hovered ? 100 : 40
  }

  CardShadow {
    target: pill
  }
  Rectangle {
    id: pill
    clip: true
    opacity: pillPanel.wallpaperOpen ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: pillPanel.wallpaperOpen ? 40 : 180; easing.type: Easing.OutCubic } }
    anchors.top: parent.top
    anchors.topMargin: 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: 90
    height: 40
    radius: 30
    color: '#1e2019'

    states: State {
      name: "hovered"
      when: hover.hovered
      PropertyChanges {
        pill.width: 500
        pill.height: 100
        pill.radius: 24
        clockText.x: 36
        clockText.y: 15
        clockText.scale: 1.16
        dateText.opacity: pillPanel.wallpaperOpen ? 0 : 1
        dateText.scale: 1.0
        dateSlide.y: 0
        wsBar.opacity: pillPanel.wallpaperOpen ? 0 : 1
        wsBar.scale: 1.0
        wsSlide.y: 0
        mediaBar.opacity: pillPanel.wallpaperOpen ? 0 : 1
        mediaBar.scale: 1.0
        mediaSlide.x: 0
        mediaSlide.y: 0
      }
    }

    transitions: [
      Transition {
        from: ""
        to: "hovered"
        ParallelAnimation {
          NumberAnimation {
            target: pill
            properties: "width,height,radius"
            duration: 360
            easing.type: Easing.InOutCubic
          }
          NumberAnimation {
            target: clockText
            properties: "x,y,scale"
            duration: 360
            easing.type: Easing.InOutCubic
          }
          SequentialAnimation {
            PauseAnimation { duration: 40 }
            ParallelAnimation {
              NumberAnimation {
                targets: [dateText, wsBar]
                property: "opacity"
                duration: 240
                easing.type: Easing.OutCubic
              }
              NumberAnimation {
                targets: [dateSlide, wsSlide]
                property: "y"
                duration: 300
                easing.type: Easing.OutCubic
              }
              NumberAnimation {
                targets: [dateText, wsBar]
                property: "scale"
                duration: 300
                easing.type: Easing.OutCubic
              }
            }
          }
          SequentialAnimation {
            PauseAnimation { duration: 75 }
            ParallelAnimation {
              NumberAnimation {
                target: mediaBar
                property: "opacity"
                duration: 220
                easing.type: Easing.OutCubic
              }
              NumberAnimation {
                target: mediaBar
                property: "scale"
                duration: 280
                easing.type: Easing.OutCubic
              }
              NumberAnimation {
                target: mediaSlide
                properties: "x,y"
                duration: 280
                easing.type: Easing.OutCubic
              }
            }
          }
        }
      },
      Transition {
        from: "hovered"
        to: ""
        ParallelAnimation {
          NumberAnimation {
            targets: [dateText, wsBar, mediaBar]
            property: "opacity"
            duration: 90
            easing.type: Easing.OutCubic
          }
          NumberAnimation {
            targets: [dateSlide, wsSlide, mediaSlide]
            properties: "x,y"
            duration: 120
            easing.type: Easing.OutCubic
          }
          NumberAnimation {
            targets: [dateText, wsBar, mediaBar]
            property: "scale"
            duration: 120
            easing.type: Easing.OutCubic
          }
          NumberAnimation {
            target: pill
            properties: "width,height,radius"
            duration: 260
            easing.type: Easing.InOutCubic
          }
          NumberAnimation {
            target: clockText
            properties: "x,y,scale"
            duration: 260
            easing.type: Easing.InOutCubic
          }
        }
      }
    ]

    HoverHandler {
      id: hover
    }

    Item {
      id: contentWrap
      width: 500
      height: 100
      anchors.top: parent.top
      anchors.horizontalCenter: parent.horizontalCenter

      Item {
        id: batteryWrap
        readonly property bool onBattery: UPower.onBattery
        readonly property bool canShow: onBattery && !hover.hovered && !pillPanel.wallpaperOpen
        property real leftFrac: 0.0
        property real rightFrac: 0.0
        property int revealDelay: 0
        anchors.top: parent.top
        anchors.topMargin: 30
        anchors.horizontalCenter: parent.horizontalCenter
        width: 54
        height: 4
        opacity: 0
        scale: 0.94
        transformOrigin: Item.Center
        visible: opacity > 0

        Component.onCompleted: {
          if (canShow) {
            opacity = 1.0
            scale = 1.0
            leftFrac = 0.0
            rightFrac = 1.0
          }
        }

        function startIn(delayMs: int): void {
          batteryOutAnim.stop()
          batteryQuickHideAnim.stop()
          batteryInAnim.stop()
          revealDelay = delayMs
          leftFrac = 0.0
          rightFrac = 0.0
          opacity = 0.0
          scale = 0.94
          batteryInAnim.start()
        }

        function startPlugOut(): void {
          batteryInAnim.stop()
          batteryQuickHideAnim.stop()
          batteryOutAnim.stop()
          leftFrac = 0.0
          rightFrac = 1.0
          batteryOutAnim.start()
        }

        function startQuickHide(): void {
          batteryInAnim.stop()
          batteryOutAnim.stop()
          batteryQuickHideAnim.restart()
        }

        onOnBatteryChanged: {
          if (hover.hovered || pillPanel.wallpaperOpen)
            return
          if (onBattery)
            startIn(0)
          else if (opacity > 0.01)
            startPlugOut()
        }

        Connections {
          target: hover
          function onHoveredChanged(): void {
            if (hover.hovered && batteryWrap.opacity > 0)
              batteryWrap.startQuickHide()
            else if (batteryWrap.canShow)
              batteryWrap.startIn(110)
          }
        }

        Connections {
          target: pillPanel
          function onWallpaperOpenChanged(): void {
            if (pillPanel.wallpaperOpen && batteryWrap.opacity > 0)
              batteryWrap.startQuickHide()
            else if (batteryWrap.canShow)
              batteryWrap.startIn(110)
          }
        }

        SequentialAnimation {
          id: batteryInAnim
          PauseAnimation { duration: batteryWrap.revealDelay }
          ParallelAnimation {
            NumberAnimation { target: batteryWrap; property: "opacity"; from: 0.0; to: 1.0; duration: 300; easing.type: Easing.InOutCubic }
            NumberAnimation { target: batteryWrap; property: "scale"; from: 0.94; to: 1.0; duration: 340; easing.type: Easing.InOutCubic }
            NumberAnimation { target: batteryWrap; property: "rightFrac"; from: 0.0; to: 1.0; duration: 640; easing.type: Easing.InOutCubic }
          }
        }

        ParallelAnimation {
          id: batteryOutAnim
          NumberAnimation { target: batteryWrap; property: "leftFrac"; from: 0.0; to: 1.0; duration: 560; easing.type: Easing.InOutCubic }
          SequentialAnimation {
            PauseAnimation { duration: 260 }
            ParallelAnimation {
              NumberAnimation { target: batteryWrap; property: "opacity"; to: 0.0; duration: 300; easing.type: Easing.InOutCubic }
              NumberAnimation { target: batteryWrap; property: "scale"; to: 0.94; duration: 300; easing.type: Easing.InOutCubic }
            }
          }
        }

        ParallelAnimation {
          id: batteryQuickHideAnim
          NumberAnimation { target: batteryWrap; property: "opacity"; to: 0.0; duration: 90; easing.type: Easing.OutCubic }
          NumberAnimation { target: batteryWrap; property: "scale"; to: 0.78; duration: 110; easing.type: Easing.OutCubic }
        }

        Rectangle {
          id: pillBatteryTrack
          anchors.fill: parent
          radius: 2
          clip: true
          color: Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.25)

          Rectangle {
            readonly property real targetWidth: pillBatteryTrack.width * (UPower.displayDevice?.percentage ?? 0)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            x: targetWidth * batteryWrap.leftFrac
            width: Math.max(0, targetWidth * (batteryWrap.rightFrac - batteryWrap.leftFrac))
            radius: parent.radius
            color: (UPower.displayDevice?.percentage ?? 0) <= 0.2 ? "#f38ba8" : Colors.secondary
          }
        }
      }
      Clock {
        id: clockText
        x: (500 - width) / 2
        y: (UPower.onBattery || batteryWrap.opacity > 0.05) ? 6 : (40 - height) / 2
        transformOrigin: Item.TopLeft
        scale: 1.0
        opacity: pillPanel.wallpaperOpen ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: pillPanel.wallpaperOpen ? 40 : 160; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !hover.hovered; NumberAnimation { duration: 240; easing.type: Easing.InOutCubic } }
      }
      Text {
        id: dateText
        anchors.top: clockText.bottom
        anchors.topMargin: 7
        anchors.left: clockText.left
        text: Qt.formatDateTime(clockText.date, "ddd, MMM d")
        color: Colors.textMuted
        font.family: "Gabarito"
        font.weight: Font.Medium
        font.pixelSize: 13
        transformOrigin: Item.TopLeft
        scale: 0.94
        opacity: 0
        visible: opacity > 0
        transform: Translate { id: dateSlide; y: -12 }
      }
      Workspace {
        id: wsBar
        anchors.top: dateText.bottom
        anchors.topMargin: 10
        anchors.left: clockText.left
        transformOrigin: Item.TopLeft
        scale: 0.94
        opacity: 0
        visible: opacity > 0
        transform: Translate { id: wsSlide; y: -14 }
      }
      Media {
        id: mediaBar
        anchors.right: parent.right
        anchors.rightMargin: 22
        anchors.verticalCenter: parent.verticalCenter
        transformOrigin: Item.Center
        scale: 0.92
        opacity: 0
        visible: opacity > 0
        transform: Translate { id: mediaSlide; x: -16; y: 10 }
      }
    }
  }
 }
