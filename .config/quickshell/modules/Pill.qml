import ".."
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
PanelWindow {
  id: pillPanel
  property bool wallpaperOpen: false
  property bool caffeineEnabled: false
  property bool nightLightEnabled: false
  property bool recordingActive: false
  property int recordElapsedSec: 0
  property var appIconMap: ({})
  readonly property var activeWorkspace: Hyprland.monitorFor(pillPanel.screen)?.activeWorkspace ?? Hyprland.focusedWorkspace
  property bool specialFullscreen: false
  readonly property bool fullscreenHidden: (pillPanel.activeWorkspace?.hasFullscreen ?? false) || pillPanel.specialFullscreen
  readonly property int wsId: pillPanel.activeWorkspace?.id ?? -1
  property int lastWsId: -1
  property bool lastFs: false
  property bool fsSyncQueued: false
  property real fsOpacity: 1.0
  property real fsY: 0.0
  property real fsScale: 1.0

  function checkSpecialFullscreen(): void {
    specialFsProc.running = false
    specialFsProc.running = true
  }

  Process {
    id: specialFsProc
    command: [
      "python3", "-c",
      "import json,subprocess,sys\n" +
      "mon_name = sys.argv[1]\n" +
      "mons = json.loads(subprocess.check_output(['hyprctl','monitors','-j'], text=True))\n" +
      "sp = ''\n" +
      "for m in mons:\n" +
      "    if not mon_name or m.get('name') == mon_name:\n" +
      "        sp = (m.get('specialWorkspace') or {}).get('name') or ''\n" +
      "        if sp: break\n" +
      "if not sp:\n" +
      "    print('0'); sys.exit(0)\n" +
      "ws_list = json.loads(subprocess.check_output(['hyprctl','workspaces','-j'], text=True))\n" +
      "for w in ws_list:\n" +
      "    if w.get('name') == sp and w.get('hasfullscreen'):\n" +
      "        print('1'); sys.exit(0)\n" +
      "clients = json.loads(subprocess.check_output(['hyprctl','clients','-j'], text=True))\n" +
      "for c in clients:\n" +
      "    wname = (c.get('workspace') or {}).get('name') or ''\n" +
      "    if wname == sp and (int(c.get('fullscreen') or 0) > 0 or int(c.get('fullscreenClient') or 0) > 0):\n" +
      "        print('1'); sys.exit(0)\n" +
      "print('0')",
      pillPanel.screen?.name ?? ""
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        pillPanel.specialFullscreen = (text.trim() === "1")
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event): void {
      const n = String(event?.name ?? "")
      if (n === "activespecial" || n === "activespecialv2"
          || n === "fullscreen"
          || n === "workspace" || n === "workspacev2"
          || n === "movewindow" || n === "movewindowv2"
          || n === "closewindow" || n === "openwindow") {
        pillPanel.checkSpecialFullscreen()
      }
    }
  }

  Component.onCompleted: {
    pillPanel.checkSpecialFullscreen()
    const curFs = pillPanel.fullscreenHidden
    pillPanel.lastWsId = pillPanel.wsId
    pillPanel.lastFs = curFs
    pillPanel.fsY = curFs ? -56 : 0
    pillPanel.fsScale = curFs ? 0.86 : 1.0
    pillPanel.fsOpacity = curFs ? 0 : 1
  }

  ParallelAnimation {
    id: fsHideAnim
    NumberAnimation { target: pillPanel; property: "fsY"; to: -56; duration: 520; easing.type: Easing.InOutCubic }
    NumberAnimation { target: pillPanel; property: "fsScale"; to: 0.86; duration: 520; easing.type: Easing.InOutCubic }
    NumberAnimation { target: pillPanel; property: "fsOpacity"; to: 0; duration: 500; easing.type: Easing.InCubic }
  }

  ParallelAnimation {
    id: fsShowAnim
    NumberAnimation { target: pillPanel; property: "fsY"; to: 0; duration: 380; easing.type: Easing.OutQuint }
    NumberAnimation { target: pillPanel; property: "fsScale"; to: 1.0; duration: 380; easing.type: Easing.OutQuint }
    NumberAnimation { target: pillPanel; property: "fsOpacity"; to: 1; duration: 300; easing.type: Easing.OutCubic }
  }

  function queueFsSync(): void {
    if (pillPanel.fsSyncQueued)
      return
    pillPanel.fsSyncQueued = true
    Qt.callLater(() => {
      pillPanel.fsSyncQueued = false
      pillPanel.syncFullscreenState()
    })
  }

  function syncFullscreenState(): void {
    const curWs = pillPanel.wsId
    const curFs = pillPanel.fullscreenHidden
    const switchedWs = pillPanel.lastWsId > 0 && curWs !== pillPanel.lastWsId
    const fsChanged = curFs !== pillPanel.lastFs
    pillPanel.lastWsId = curWs
    pillPanel.lastFs = curFs
    if (!fsChanged)
      return
    fsHideAnim.stop()
    fsShowAnim.stop()
    if (switchedWs) {
      // Workspace switch: snap immediately so the pill is just there without popping out of anywhere.
      pillPanel.fsY = curFs ? -56 : 0
      pillPanel.fsScale = curFs ? 0.86 : 1.0
      pillPanel.fsOpacity = curFs ? 0 : 1
    } else if (curFs) {
      fsHideAnim.restart()
    } else {
      fsShowAnim.restart()
    }
  }

  onFullscreenHiddenChanged: pillPanel.queueFsSync()
  onWsIdChanged: pillPanel.queueFsSync()

  readonly property real idleWidth: pill.idleWidth
  signal toggleCaffeine()
  signal toggleNightLight()
  signal stopRecording()
  signal openControl()
  signal openCalendar()
  readonly property bool hovered: hitHover.hovered || hover.hovered
  // Force the pill to stay expanded while the overlay is covering it (so the
  // panel can hand back to the hovered pill without shrinking first).
  property bool hoverOverride: false
  // Hold the pill's expanded state briefly while fading out on open so it
  // never starts collapsing underneath the overlay before pillZoneHover updates.
  property bool hideHoldExpanded: false
  onWallpaperOpenChanged: {
    if (pillPanel.wallpaperOpen) {
      pillPanel.hideHoldExpanded = (pillPanel.hovered || pillPanel.hoverOverride) && !pillPanel.fullscreenHidden
      hideHoldTimer.restart()
    } else {
      hideHoldTimer.stop()
      pillPanel.hideHoldExpanded = false
    }
  }
  Timer {
    id: hideHoldTimer
    interval: 45
    repeat: false
    onTriggered: pillPanel.hideHoldExpanded = false
  }
  readonly property bool expanded: (pillPanel.hovered || pillPanel.hoverOverride || pillPanel.hideHoldExpanded) && !pillPanel.fullscreenHidden
  // Live geometry of the pill card, used by IslandOverlay to morph from/into
  // exactly what is currently on screen (including mid-animation sizes).
  readonly property real cardWidth: pill.width
  readonly property real cardHeight: pill.height
  readonly property real cardRadius: pill.radius
  // Keep Pill on Overlay so Hyprland doesn't abruptly hide it before a
  // fullscreen window's transition finishes; QML fades/slides it out smoothly.
  WlrLayershell.layer: WlrLayer.Overlay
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
    anchors.topMargin: 0
    anchors.horizontalCenter: parent.horizontalCenter
    // Extend up to the very top screen edge (y=0) and slightly wider than idle
    // so flicking the cursor to the top center opens the pill reliably.
    width: (pillPanel.fullscreenHidden || pillPanel.wallpaperOpen) ? 0 : Math.max(pill.width + 24, 120)
    height: (pillPanel.fullscreenHidden || pillPanel.wallpaperOpen) ? 0 : (pill.height + 12)

    HoverHandler {
      id: hitHover
      enabled: !pillPanel.fullscreenHidden && !pillPanel.wallpaperOpen
    }

    MouseArea {
      anchors.fill: parent
      enabled: !pillPanel.fullscreenHidden && !pillPanel.wallpaperOpen
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton)
          pillPanel.openCalendar()
        else
          pillPanel.openControl()
      }
    }
  }

  Item {
    id: pillContainer
    anchors.fill: parent
    opacity: pillPanel.fsOpacity
    visible: opacity > 0
    scale: pillPanel.fsScale
    transformOrigin: Item.Top
    transform: Translate {
      y: pillPanel.fsY
    }

  CardShadow {
    target: pill
  }
  Rectangle {
    id: pill
    readonly property int activeIndicatorCount:
      (pillPanel.caffeineEnabled ? 1 : 0)
      + (pillPanel.nightLightEnabled ? 1 : 0)
      + (pillPanel.recordingActive ? 1 : 0)
    readonly property real activeIndicatorsWidth: {
      if (activeIndicatorCount === 0)
        return 0
      const wCaff = pillPanel.caffeineEnabled ? 18 : 0
      const wMoon = pillPanel.nightLightEnabled ? 16 : 0
      const wRec = pillPanel.recordingActive ? 16 : 0
      return 6 + wCaff + wMoon + wRec + (activeIndicatorCount - 1) * 5
    }
    property real idleWidth: activeIndicatorCount > 0 ? Math.round(92 + activeIndicatorsWidth) : 90
    Behavior on idleWidth { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    clip: true
    opacity: pillPanel.wallpaperOpen ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: pillPanel.wallpaperOpen ? 30 : 60; easing.type: Easing.OutCubic } }
    anchors.top: parent.top
    anchors.topMargin: 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: idleWidth
    height: 40
    radius: 30
    color: '#1e2019'

    states: State {
      name: "hovered"
      when: pillPanel.expanded
      PropertyChanges {
        pill.width: 500
        pill.height: 100
        pill.radius: 24
        clockText.x: 36
        clockText.y: 15
        clockText.scale: 1.16
        batteryWrap.x: 36 + (clockText.width * 1.16 - batteryWrap.width) / 2
        batteryWrap.y: 15 + clockText.height * 1.16 + 1
        dateText.opacity: 1
        dateText.scale: 1.0
        dateSlide.y: 0
        wsBar.opacity: 1
        wsBar.scale: 1.0
        wsSlide.y: 0
        mediaBar.opacity: 1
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
          NumberAnimation {
            target: batteryWrap
            properties: "x,y"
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
        id: collapseTransition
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
          NumberAnimation {
            target: batteryWrap
            properties: "x,y"
            duration: 260
            easing.type: Easing.InOutCubic
          }
        }
      }
    ]

    HoverHandler {
      id: hover
    }

    MouseArea {
      anchors.fill: parent
      z: -1
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton)
          pillPanel.openCalendar()
        else
          pillPanel.openControl()
      }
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
        property real leftFrac: 0.0
        property real rightFrac: 0.0
        x: (500 - width) / 2
        y: 30
        width: 54
        height: 4
        opacity: 0
        scale: 0.94
        transformOrigin: Item.Center
        visible: opacity > 0

        function snapVisible(): void {
          batteryInAnim.stop()
          batteryOutAnim.stop()
          opacity = 1.0
          scale = 1.0
          leftFrac = 0.0
          rightFrac = 1.0
        }

        Component.onCompleted: {
          if (onBattery)
            snapVisible()
        }

        function startIn(): void {
          batteryOutAnim.stop()
          batteryInAnim.stop()
          leftFrac = 0.0
          rightFrac = 0.0
          opacity = 0.0
          scale = 0.94
          batteryInAnim.start()
        }

        function startPlugOut(): void {
          batteryInAnim.stop()
          batteryOutAnim.stop()
          leftFrac = 0.0
          rightFrac = 1.0
          batteryOutAnim.start()
        }

        onOnBatteryChanged: {
          if (onBattery) {
            if (pillPanel.visible && !pillPanel.wallpaperOpen)
              startIn()
            else
              snapVisible()
          } else if (opacity > 0.01) {
            startPlugOut()
          }
        }

        Connections {
          target: pillPanel
          function onVisibleChanged(): void {
            if (pillPanel.visible && batteryWrap.onBattery && !batteryInAnim.running && batteryWrap.opacity < 0.99)
              batteryWrap.snapVisible()
          }
          function onWallpaperOpenChanged(): void {
            if (!pillPanel.wallpaperOpen && batteryWrap.onBattery && !batteryInAnim.running && batteryWrap.opacity < 0.99)
              batteryWrap.snapVisible()
          }
        }

        ParallelAnimation {
          id: batteryInAnim
          NumberAnimation { target: batteryWrap; property: "opacity"; from: 0.0; to: 1.0; duration: 300; easing.type: Easing.InOutCubic }
          NumberAnimation { target: batteryWrap; property: "scale"; from: 0.94; to: 1.0; duration: 340; easing.type: Easing.InOutCubic }
          NumberAnimation { target: batteryWrap; property: "rightFrac"; from: 0.0; to: 1.0; duration: 640; easing.type: Easing.InOutCubic }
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
        y: (40 - height) / 2
        transformOrigin: Item.TopLeft
        scale: 1.0
        transform: Translate {
          id: clockShift
          x: (!pillPanel.expanded && pill.activeIndicatorsWidth > 0) ? -(pill.activeIndicatorsWidth / 2) : 0
          y: (!pillPanel.expanded && (UPower.onBattery || batteryWrap.opacity > 0.05)) ? -2.5 : 0
          Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
          Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.InOutCubic } }
        }
      }
      Row {
        id: statusIndicatorsRow
        x: clockText.x + clockShift.x + clockText.width * clockText.scale + (pillPanel.expanded ? 10 : 6)
        y: clockText.y + clockShift.y + (clockText.height * clockText.scale - height) / 2
        height: 20
        spacing: pillPanel.expanded ? 7 : 5

        CaffeineIcon {
          id: pillCaffeine
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: -3
          width: pillPanel.caffeineEnabled ? implicitWidth : 0
          active: pillPanel.caffeineEnabled
          animateSteam: pillPanel.caffeineEnabled && !pillPanel.wallpaperOpen
          iconSize: 14
          color: Colors.primary
          opacity: (pillPanel.caffeineEnabled && !pillPanel.wallpaperOpen) ? 1 : 0
          scale: (pillPanel.caffeineEnabled && !pillPanel.wallpaperOpen) ? 1.0 : 0.65
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
          MouseArea {
            anchors.fill: parent
            enabled: hover.hovered && pillPanel.caffeineEnabled
            acceptedButtons: Qt.LeftButton
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillPanel.toggleCaffeine()
          }
        }

        // Night Light moon logo when active
        Item {
          id: pillMoon
          anchors.verticalCenter: parent.verticalCenter
          width: pillPanel.nightLightEnabled ? 16 : 0
          height: 18
          opacity: (pillPanel.nightLightEnabled && !pillPanel.wallpaperOpen) ? 1 : 0
          scale: (pillPanel.nightLightEnabled && !pillPanel.wallpaperOpen) ? 1.0 : 0.65
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

          Rectangle {
            anchors.centerIn: parent
            width: 18
            height: 18
            radius: 9
            color: "#fab387"
            opacity: 0.16
          }

          Text {
            anchors.centerIn: parent
            text: "\ue51c"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 14
            font.variableAxes: ({ "FILL": 1, "GRAD": 0, "opsz": 20, "wght": 600 })
            color: "#fab387"
            rotation: -12
          }

          MouseArea {
            anchors.fill: parent
            enabled: hover.hovered && pillPanel.nightLightEnabled
            acceptedButtons: Qt.LeftButton
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillPanel.toggleNightLight()
          }
        }

        // Screen Recording pulsing dot with ring around it when recording
        Item {
          id: pillRecBadge
          anchors.verticalCenter: parent.verticalCenter
          width: pillPanel.recordingActive ? 16 : 0
          height: 16
          opacity: (pillPanel.recordingActive && !pillPanel.wallpaperOpen) ? 1 : 0
          scale: (pillPanel.recordingActive && !pillPanel.wallpaperOpen) ? 1.0 : 0.65
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

          Rectangle {
            id: recRing
            anchors.centerIn: parent
            width: 14
            height: 14
            radius: 7
            color: Qt.rgba(0.953, 0.545, 0.659, 0.14)
            border.width: 1.5
            border.color: "#f38ba8"

            SequentialAnimation on scale {
              running: pillPanel.recordingActive && !pillPanel.wallpaperOpen
              loops: Animation.Infinite
              NumberAnimation { from: 0.94; to: 1.08; duration: 750; easing.type: Easing.InOutSine }
              NumberAnimation { from: 1.08; to: 0.94; duration: 750; easing.type: Easing.InOutSine }
            }

            SequentialAnimation on opacity {
              running: pillPanel.recordingActive && !pillPanel.wallpaperOpen
              loops: Animation.Infinite
              NumberAnimation { from: 0.95; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.45; to: 0.95; duration: 750; easing.type: Easing.InOutSine }
            }
          }

          Rectangle {
            id: recDot
            anchors.centerIn: parent
            width: 6
            height: 6
            radius: 3
            color: "#f38ba8"

            SequentialAnimation on opacity {
              running: pillPanel.recordingActive && !pillPanel.wallpaperOpen
              loops: Animation.Infinite
              NumberAnimation { from: 1.0; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.45; to: 1.0; duration: 750; easing.type: Easing.InOutSine }
            }
          }

          MouseArea {
            anchors.fill: parent
            enabled: hover.hovered && pillPanel.recordingActive
            acceptedButtons: Qt.LeftButton
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillPanel.stopRecording()
          }
        }
      }
      Text {
        id: dateText
        anchors.top: clockText.bottom
        anchors.topMargin: batteryWrap.onBattery ? (Math.ceil(clockText.height * 0.16) + 9) : 7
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
        appIconMap: pillPanel.appIconMap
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
 }
