pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import ".."

Item {
    id: view

    required property bool active
    property real volumeValue: 0.0
    property bool volumeMuted: false
    property bool micMuted: false
    property real brightnessValue: 1.0
    property bool dndEnabled: false

    signal requestClose()
    signal requestLock()
    signal toggleVolumeMute()
    signal toggleMicMute()
    signal toggleDnd()
    signal volumeScrubbed(real v)
    signal brightnessScrubbed(real v)

    // "main" | "wifi" | "bluetooth"
    property string page: "main"
    property var pendingWifiNet: null
    property string wifiPskError: ""

    readonly property real cardW: 400
    readonly property real cardH: view.page === "main" ? 268 : 316

    readonly property WifiDevice wifiDevice: {
        const list = Networking.devices.values ?? []
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].type === DeviceType.Wifi)
                return list[i]
        }
        return null
    }

    readonly property var connectedWifi: {
        if (!view.wifiDevice)
            return null
        const nets = view.wifiDevice.networks.values ?? []
        for (let i = 0; i < nets.length; i++) {
            if (nets[i] && nets[i].connected)
                return nets[i]
        }
        return null
    }

    readonly property var sortedWifiNetworks: {
        if (!view.wifiDevice || !Networking.wifiEnabled)
            return []
        const raw = view.wifiDevice.networks.values ?? []
        const byName = ({})
        for (let i = 0; i < raw.length; i++) {
            const n = raw[i]
            if (!n || !n.name || n.name.trim() === "")
                continue
            const prev = byName[n.name]
            if (!prev || n.connected || (n.signalStrength > prev.signalStrength && !prev.connected))
                byName[n.name] = n
        }
        const arr = Object.values(byName)
        arr.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            if (a.known !== b.known) return a.known ? -1 : 1
            return b.signalStrength - a.signalStrength
        })
        return arr
    }

    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter

    readonly property var btDevicesList: {
        const list = Bluetooth.devices.values ?? []
        const out = []
        for (let i = 0; i < list.length; i++) {
            const d = list[i]
            if (d && (d.paired || d.connected || d.name))
                out.push(d)
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            if (a.paired !== b.paired) return a.paired ? -1 : 1
            return String(a.name).localeCompare(String(b.name))
        })
        return out
    }

    readonly property string btSubtitle: {
        if (!view.btAdapter || !view.btAdapter.enabled)
            return "Off"
        const list = view.btDevicesList
        const connected = []
        for (let i = 0; i < list.length; i++) {
            if (list[i].connected)
                connected.push(list[i].name || "Device")
        }
        if (connected.length === 1)
            return connected[0]
        if (connected.length > 1)
            return connected.length + " connected"
        return "On"
    }

    function reset(): void {
        view.page = "main"
        view.pendingWifiNet = null
        view.wifiPskError = ""
        pskInput.text = ""
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    onActiveChanged: {
        if (!active) {
            if (view.wifiDevice)
                view.wifiDevice.scannerEnabled = false
            if (view.btAdapter && view.btAdapter.discovering)
                view.btAdapter.discovering = false
            view.reset()
        }
    }

    onPageChanged: {
        if (view.wifiDevice)
            view.wifiDevice.scannerEnabled = (view.active && view.page === "wifi")
        if (view.page !== "wifi") {
            view.pendingWifiNet = null
            view.wifiPskError = ""
            pskInput.text = ""
        }
        if (view.page !== "bluetooth" && view.btAdapter && view.btAdapter.discovering)
            view.btAdapter.discovering = false
    }

    Keys.onEscapePressed: {
        if (view.pendingWifiNet) {
            view.pendingWifiNet = null
            pskInput.text = ""
            view.forceActiveFocus()
        } else if (view.page !== "main") {
            view.page = "main"
            view.forceActiveFocus()
        } else {
            view.requestClose()
        }
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
    }

    // Main Control Center Page
    Item {
        id: mainPage
        anchors.fill: parent
        opacity: view.page === "main" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "main" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        // Header
        Item {
            id: headerRow
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 14
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            height: 28

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Control Center"
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.secondary
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Lock quick action
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: lockBtnHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55)
                    border.width: 1
                    border.color: lockBtnHover.hovered ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    HoverHandler { id: lockBtnHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.requestLock()
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue897"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 15
                        font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                        color: lockBtnHover.hovered ? Colors.primary : Colors.secondary
                    }
                }

                // Sleep quick action
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: sleepBtnHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55)
                    border.width: 1
                    border.color: sleepBtnHover.hovered ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    HoverHandler { id: sleepBtnHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.requestLock()
                            suspendProc.running = true
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\uef44"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 15
                        font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                        color: sleepBtnHover.hovered ? Colors.primary : Colors.secondary
                    }
                }
            }
        }

        // 2x2 Quick Toggles Grid
        Grid {
            id: tileGrid
            anchors.top: headerRow.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            columns: 2
            rowSpacing: 8
            columnSpacing: 8

            readonly property real tileW: (width - columnSpacing) / 2

            // Tile 1: Wi-Fi
            Rectangle {
                width: tileGrid.tileW
                height: 52
                radius: 14
                readonly property bool isOn: Networking.wifiEnabled
                color: isOn
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                       : Colors.surfaceAlt
                border.width: 1
                border.color: isOn
                              ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.45)
                              : Colors.border
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: wifiArrow.left
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                }

                Text {
                    id: wifiTileIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: Networking.wifiEnabled ? "\ue63e" : "\ue648"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 19
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                    color: Networking.wifiEnabled ? Colors.primary : Colors.textMuted
                }

                Column {
                    anchors.left: wifiTileIcon.right
                    anchors.leftMargin: 10
                    anchors.right: wifiArrow.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        width: parent.width
                        text: "Wi-Fi"
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        color: Colors.text
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: !Networking.wifiEnabled
                              ? "Off"
                              : (view.connectedWifi ? view.connectedWifi.name : "Disconnected")
                        font.family: "Rubik"
                        font.pixelSize: 11
                        color: Networking.wifiEnabled ? Colors.secondary : Colors.textMuted
                    }
                }

                Rectangle {
                    id: wifiArrow
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 36
                    radius: 10
                    color: wifiArrowHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                    HoverHandler { id: wifiArrowHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.page = "wifi"
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5cc"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 18
                        color: Colors.textMuted
                    }
                }
            }

            // Tile 2: Bluetooth
            Rectangle {
                width: tileGrid.tileW
                height: 52
                radius: 14
                readonly property bool isOn: view.btAdapter?.enabled ?? false
                color: isOn
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                       : Colors.surfaceAlt
                border.width: 1
                border.color: isOn
                              ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.45)
                              : Colors.border
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: btArrow.left
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (view.btAdapter)
                            view.btAdapter.enabled = !view.btAdapter.enabled
                    }
                }

                Text {
                    id: btTileIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: (view.btAdapter?.enabled ?? false) ? "\ue1a7" : "\ue1a9"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 19
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                    color: (view.btAdapter?.enabled ?? false) ? Colors.primary : Colors.textMuted
                }

                Column {
                    anchors.left: btTileIcon.right
                    anchors.leftMargin: 10
                    anchors.right: btArrow.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        width: parent.width
                        text: "Bluetooth"
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        color: Colors.text
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: view.btSubtitle
                        font.family: "Rubik"
                        font.pixelSize: 11
                        color: (view.btAdapter?.enabled ?? false) ? Colors.secondary : Colors.textMuted
                    }
                }

                Rectangle {
                    id: btArrow
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 36
                    radius: 10
                    color: btArrowHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                    HoverHandler { id: btArrowHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.page = "bluetooth"
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5cc"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 18
                        color: Colors.textMuted
                    }
                }
            }

            // Tile 3: Do Not Disturb
            Rectangle {
                width: tileGrid.tileW
                height: 52
                radius: 14
                color: view.dndEnabled
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                       : Colors.surfaceAlt
                border.width: 1
                border.color: view.dndEnabled
                              ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.45)
                              : Colors.border
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.toggleDnd()
                }

                Text {
                    id: dndTileIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.dndEnabled ? "\ue7f6" : "\ue644"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 19
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                    color: view.dndEnabled ? Colors.primary : Colors.textMuted
                }

                Column {
                    anchors.left: dndTileIcon.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        width: parent.width
                        text: "Do Not Disturb"
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        color: Colors.text
                    }
                    Text {
                        width: parent.width
                        text: view.dndEnabled ? "Silenced" : "Off"
                        font.family: "Rubik"
                        font.pixelSize: 11
                        color: view.dndEnabled ? Colors.secondary : Colors.textMuted
                    }
                }
            }

            // Tile 4: Mic Mute
            Rectangle {
                width: tileGrid.tileW
                height: 52
                radius: 14
                readonly property bool isActive: !view.micMuted
                color: view.micMuted
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.14)
                       : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)
                border.width: 1
                border.color: view.micMuted
                              ? Qt.rgba(0.953, 0.545, 0.659, 0.45)
                              : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.45)
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.toggleMicMute()
                }

                Text {
                    id: micTileIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.micMuted ? "\ue02b" : "\ue029"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 19
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                    color: view.micMuted ? "#f38ba8" : Colors.primary
                }

                Column {
                    anchors.left: micTileIcon.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        width: parent.width
                        text: "Microphone"
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        color: Colors.text
                    }
                    Text {
                        width: parent.width
                        text: view.micMuted ? "Muted" : "Live"
                        font.family: "Rubik"
                        font.pixelSize: 11
                        color: view.micMuted ? "#f38ba8" : Colors.secondary
                    }
                }
            }
        }

        // Volume & Brightness Sliders
        Column {
            anchors.top: tileGrid.bottom
            anchors.topMargin: 14
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 10

            // Volume slider row
            Item {
                width: parent.width
                height: 36

                Rectangle {
                    anchors.fill: parent
                    radius: 18
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Item {
                        id: volIconBtn
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24

                        Text {
                            anchors.centerIn: parent
                            text: view.volumeMuted
                                  ? "\ue04f"
                                  : (view.volumeValue <= 0.33 ? "\ue04d" : "\ue050")
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                            color: view.volumeMuted ? "#f38ba8" : Colors.primary
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.toggleVolumeMute()
                        }
                    }

                    Item {
                        anchors.left: volIconBtn.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        height: 26

                        Rectangle {
                            id: volTrack
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 7
                            radius: 3.5
                            clip: true
                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)

                            Rectangle {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                radius: parent.radius
                                width: volTrack.width * (view.volumeMuted ? 0.0 : Math.max(0.0, Math.min(1.0, view.volumeValue)))
                                color: view.volumeMuted ? "#f38ba8" : Colors.primary
                                Behavior on width { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            function applyPos(xPos: real): void {
                                const raw = Math.max(0.0, Math.min(1.0, xPos / Math.max(1, width)))
                                view.volumeScrubbed(Math.round(raw * 20) / 20)
                            }
                            onPressed: (mouse) => applyPos(mouse.x)
                            onPositionChanged: (mouse) => { if (pressed) applyPos(mouse.x) }
                        }
                    }
                }
            }

            // Brightness slider row
            Item {
                width: parent.width
                height: 36

                Rectangle {
                    anchors.fill: parent
                    radius: 18
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Text {
                        id: brightIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 13
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\ue518"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 18
                        font.variableAxes: ({
                            "FILL": Math.max(0.0, 1.0 - view.brightnessValue),
                            "GRAD": 0,
                            "opsz": 20,
                            "wght": Math.round(650 - 200 * view.brightnessValue)
                        })
                        rotation: view.brightnessValue * 270
                        color: Colors.primary
                        Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }

                    Item {
                        anchors.left: brightIcon.right
                        anchors.leftMargin: 11
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        height: 26

                        Rectangle {
                            id: brightTrack
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 7
                            radius: 3.5
                            clip: true
                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)

                            Rectangle {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                radius: parent.radius
                                width: brightTrack.width * Math.max(0.05, Math.min(1.0, view.brightnessValue))
                                color: Colors.primary
                                Behavior on width { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            function applyPos(xPos: real): void {
                                const raw = Math.max(0.05, Math.min(1.0, xPos / Math.max(1, width)))
                                view.brightnessScrubbed(Math.round(raw * 20) / 20)
                            }
                            onPressed: (mouse) => applyPos(mouse.x)
                            onPositionChanged: (mouse) => { if (pressed) applyPos(mouse.x) }
                        }
                    }
                }
            }
        }
    }

    // Sub-page: Wi-Fi Networks
    Item {
        id: wifiPage
        anchors.fill: parent
        opacity: view.page === "wifi" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "wifi" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Item {
            id: wifiHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 14
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 28

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    color: wifiBackHover.hovered ? Colors.surfaceAlt : "transparent"
                    HoverHandler { id: wifiBackHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.page = "main"
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5c4"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 17
                        color: Colors.secondary
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Wi-Fi"
                    font.family: "Gabarito"
                    font.weight: Font.ExtraBold
                    font.pixelSize: 16
                    color: Colors.secondary
                }
            }

            // Wi-Fi toggle pill
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                height: 24
                radius: 12
                color: Networking.wifiEnabled ? Colors.primary : Colors.surfaceAlt
                border.width: 1
                border.color: Networking.wifiEnabled ? Colors.primary : Colors.border
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    x: Networking.wifiEnabled ? parent.width - width - 3 : 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 9
                    color: Networking.wifiEnabled ? Colors.onprimary : Colors.textMuted
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                }
            }
        }

        // Inline PSK prompt when clicking an unknown secured network
        Rectangle {
            id: pskBar
            visible: view.pendingWifiNet !== null
            anchors.top: wifiHeader.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 40
            radius: 12
            color: Colors.background
            border.width: 1
            border.color: Colors.primary

            TextInput {
                id: pskInput
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 44
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                font.family: "Rubik"
                font.pixelSize: 13
                color: Colors.text
                clip: true

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: "Password for " + (view.pendingWifiNet?.name ?? "") + "..."
                    font.family: "Rubik"
                    font.pixelSize: 12
                    color: Colors.textMuted
                    visible: pskInput.text.length === 0
                }

                Keys.onReturnPressed: {
                    if (view.pendingWifiNet && text.length > 0) {
                        view.pendingWifiNet.connectWithPsk(text)
                        text = ""
                        view.pendingWifiNet = null
                    }
                }
                Keys.onEnterPressed: {
                    if (view.pendingWifiNet && text.length > 0) {
                        view.pendingWifiNet.connectWithPsk(text)
                        text = ""
                        view.pendingWifiNet = null
                    }
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "Esc"
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
            }
        }

        ListView {
            anchors.top: pskBar.visible ? pskBar.bottom : wifiHeader.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            clip: true
            spacing: 4
            model: view.sortedWifiNetworks

            delegate: Rectangle {
                id: netRow
                required property var modelData
                width: ListView.view.width
                height: 42
                radius: 12
                color: netRow.modelData.connected
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                       : (netHover.hovered ? Colors.surfaceAlt : "transparent")
                border.width: netRow.modelData.connected ? 1 : 0
                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.4)

                HoverHandler { id: netHover }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const n = netRow.modelData
                        if (n.connected) {
                            n.disconnect()
                        } else if (n.known || n.security === WifiSecurityType.Open) {
                            n.connect()
                        } else {
                            view.pendingWifiNet = n
                            pskInput.text = ""
                            Qt.callLater(() => pskInput.forceActiveFocus())
                        }
                    }
                }

                Text {
                    id: netIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\ue63e"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 18
                    color: netRow.modelData.connected ? Colors.primary : Colors.secondary
                }

                Text {
                    anchors.left: netIcon.right
                    anchors.leftMargin: 10
                    anchors.right: netBadge.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: netRow.modelData.name
                    font.family: "Rubik"
                    font.weight: netRow.modelData.connected ? Font.Medium : Font.Normal
                    font.pixelSize: 13
                    color: netRow.modelData.connected ? Colors.primary : Colors.text
                }

                Text {
                    id: netBadge
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: netRow.modelData.connected
                          ? "\ue5ca"
                          : (netRow.modelData.security !== WifiSecurityType.Open ? "\ue897" : "")
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 15
                    color: netRow.modelData.connected ? Colors.primary : Colors.textMuted
                }
            }
        }
    }

    // Sub-page: Bluetooth Devices
    Item {
        id: btPage
        anchors.fill: parent
        opacity: view.page === "bluetooth" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "bluetooth" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Item {
            id: btHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 14
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 28

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    color: btBackHover.hovered ? Colors.surfaceAlt : "transparent"
                    HoverHandler { id: btBackHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.page = "main"
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5c4"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 17
                        color: Colors.secondary
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Bluetooth"
                    font.family: "Gabarito"
                    font.weight: Font.ExtraBold
                    font.pixelSize: 16
                    color: Colors.secondary
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                // Scan toggle
                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    visible: view.btAdapter?.enabled ?? false
                    color: (view.btAdapter?.discovering ?? false)
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.2)
                           : (btScanHover.hovered ? Colors.surfaceAlt : "transparent")
                    HoverHandler { id: btScanHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (view.btAdapter)
                                view.btAdapter.discovering = !view.btAdapter.discovering
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5d5"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 16
                        color: (view.btAdapter?.discovering ?? false) ? Colors.primary : Colors.secondary
                    }
                }

                // Adapter power pill
                Rectangle {
                    width: 44
                    height: 24
                    radius: 12
                    readonly property bool isOn: view.btAdapter?.enabled ?? false
                    color: isOn ? Colors.primary : Colors.surfaceAlt
                    border.width: 1
                    border.color: isOn ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Rectangle {
                        x: parent.isOn ? parent.width - width - 3 : 3
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        radius: 9
                        color: parent.isOn ? Colors.onprimary : Colors.textMuted
                        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (view.btAdapter)
                                view.btAdapter.enabled = !view.btAdapter.enabled
                        }
                    }
                }
            }
        }

        ListView {
            anchors.top: btHeader.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            clip: true
            spacing: 4
            model: (view.btAdapter?.enabled ?? false) ? view.btDevicesList : []

            delegate: Rectangle {
                id: btRow
                required property var modelData
                width: ListView.view.width
                height: 42
                radius: 12
                color: btRow.modelData.connected
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                       : (btRowHover.hovered ? Colors.surfaceAlt : "transparent")
                border.width: btRow.modelData.connected ? 1 : 0
                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.4)

                HoverHandler { id: btRowHover }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const d = btRow.modelData
                        if (d.connected)
                            d.disconnect()
                        else if (d.paired)
                            d.connect()
                        else
                            d.pair()
                    }
                }

                Text {
                    id: btDevIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\ue1a7"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 18
                    color: btRow.modelData.connected ? Colors.primary : Colors.secondary
                }

                Text {
                    anchors.left: btDevIcon.right
                    anchors.leftMargin: 10
                    anchors.right: btStatusText.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: btRow.modelData.name || btRow.modelData.address
                    font.family: "Rubik"
                    font.weight: btRow.modelData.connected ? Font.Medium : Font.Normal
                    font.pixelSize: 13
                    color: btRow.modelData.connected ? Colors.primary : Colors.text
                }

                Text {
                    id: btStatusText
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        const d = btRow.modelData
                        if (d.connected && d.batteryAvailable) {
                            const b = d.battery > 1 ? Math.round(d.battery) : Math.round(d.battery * 100)
                            return b + "%"
                        }
                        if (d.connected)
                            return "Connected"
                        return d.paired ? "Paired" : "Pair"
                    }
                    font.family: "Rubik"
                    font.pixelSize: 11
                    color: btRow.modelData.connected ? Colors.primary : Colors.textMuted
                }
            }
        }
    }
}
