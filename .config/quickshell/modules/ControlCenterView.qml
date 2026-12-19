pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import ".."

Item {
    id: view

    required property bool active
    property bool nightLightEnabled: false
    property bool recordingActive: false
    property int recordElapsedSec: 0
    property bool recordDesktopAudio: true
    property bool recordMicAudio: false
    property int selectedIndex: 0

    signal requestClose()
    signal requestLock()
    signal requestPowerMenu()
    signal requestWifiPassword(var net)
    signal toggleNightLight()
    signal setRecordAudio(bool desktopAudio, bool micAudio)
    signal startRecording(bool desktopAudio, bool micAudio)
    signal stopRecording()
    signal requestScreenshot(string mode)

    // "main" | "wifi" | "bluetooth" | "record"
    property string page: "main"

    readonly property real mainW: 520
    readonly property real subW: 420
    readonly property real cardW: (view.page === "wifi" || view.page === "bluetooth") ? view.subW : view.mainW
    readonly property real cardH: {
        if (view.page === "main")
            return 144
        if (view.page === "record")
            return 240
        if (view.page === "wifi") {
            const headerH = 14 + 28 + 10
            const listH = !Networking.wifiEnabled
                          ? 44
                          : Math.max(44, wifiContentCol.implicitHeight)
            return Math.min(Math.max(124, headerH + listH + 14), 380)
        }
        // "bluetooth"
        const btHeadH = 14 + 28 + 10
        const bodyH = (view.btAdapter?.enabled ?? false) ? Math.max(44, btContentCol.implicitHeight) : 44
        return Math.min(Math.max(124, btHeadH + bodyH + 14), 380)
    }

    function formatDuration(totalSec: int): string {
        const mins = Math.floor(Math.max(0, totalSec) / 60)
        const secs = Math.max(0, totalSec) % 60
        return (mins < 10 ? "0" : "") + mins + ":" + (secs < 10 ? "0" : "") + secs
    }

    function moveSelection(delta: int): void {
        view.selectedIndex = (view.selectedIndex + delta + 5) % 5
    }

    function triggerTile(idx: int): void {
        view.selectedIndex = idx
        if (idx === 0) {
            Networking.wifiEnabled = !Networking.wifiEnabled
        } else if (idx === 1) {
            if (view.btAdapter)
                view.btAdapter.enabled = !view.btAdapter.enabled
        } else if (idx === 2) {
            view.toggleNightLight()
        } else if (idx === 3) {
            if (view.recordingActive)
                view.stopRecording()
            else
                view.page = "record"
        } else if (idx === 4) {
            view.requestScreenshot("region")
        }
    }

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

    property string pendingNetName: ""
    property string pendingAction: "" // "connect" | "disconnect" | ""

    Timer {
        id: wifiPendingTimer
        interval: 8000
        repeat: false
        onTriggered: {
            view.pendingNetName = ""
            view.pendingAction = ""
        }
    }

    function beginWifiAction(net, action: string): void {
        if (!net)
            return
        view.pendingNetName = net.name
        view.pendingAction = action
        wifiPendingTimer.restart()
        if (action === "disconnect")
            net.disconnect()
        else
            net.connect()
    }

    onConnectedWifiChanged: {
        if (view.pendingAction === "connect" && view.connectedWifi && view.connectedWifi.name === view.pendingNetName) {
            view.pendingNetName = ""
            view.pendingAction = ""
            wifiPendingTimer.stop()
        } else if (view.pendingAction === "disconnect" && !view.connectedWifi) {
            view.pendingNetName = ""
            view.pendingAction = ""
            wifiPendingTimer.stop()
        }
    }

    readonly property var connectingWifi: {
        if (!view.wifiDevice)
            return null
        const nets = view.wifiDevice.networks.values ?? []
        for (let i = 0; i < nets.length; i++) {
            const n = nets[i]
            if (n && (n.state === ConnectionState.Connecting || (n.stateChanging && !n.connected)))
                return n
        }
        return null
    }

    readonly property var disconnectingWifi: {
        if (!view.wifiDevice)
            return null
        const nets = view.wifiDevice.networks.values ?? []
        for (let i = 0; i < nets.length; i++) {
            const n = nets[i]
            if (n && (n.state === ConnectionState.Disconnecting || (n.stateChanging && n.connected)))
                return n
        }
        return null
    }

    readonly property bool wifiIsConnecting: Networking.wifiEnabled && (
        view.connectingWifi !== null
        || (view.wifiDevice?.state === ConnectionState.Connecting)
        || (view.pendingAction === "connect" && (!view.connectedWifi || view.connectedWifi.name !== view.pendingNetName))
    )

    readonly property bool wifiIsDisconnecting: Networking.wifiEnabled && (
        view.disconnectingWifi !== null
        || (view.wifiDevice?.state === ConnectionState.Disconnecting)
        || (view.pendingAction === "disconnect" && view.connectedWifi !== null)
    )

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
            if (!prev || n.connected || n.state === ConnectionState.Connecting
                || (n.signalStrength > prev.signalStrength && !prev.connected && prev.state !== ConnectionState.Connecting))
                byName[n.name] = n
        }
        const arr = Object.values(byName)
        arr.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            const aConn = a.state === ConnectionState.Connecting
            const bConn = b.state === ConnectionState.Connecting
            if (aConn !== bConn) return aConn ? -1 : 1
            if (a.known !== b.known) return a.known ? -1 : 1
            return b.signalStrength - a.signalStrength
        })
        return arr
    }

    readonly property var savedWifiNetworks: {
        const list = view.sortedWifiNetworks
        const out = []
        for (let i = 0; i < list.length; i++) {
            const n = list[i]
            if (n && (n.connected || n.known))
                out.push(n)
        }
        return out
    }

    readonly property var availableWifiNetworks: {
        const list = view.sortedWifiNetworks
        const out = []
        for (let i = 0; i < list.length; i++) {
            const n = list[i]
            if (n && !n.connected && !n.known)
                out.push(n)
        }
        return out
    }

    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter

    readonly property var btPairedDevices: {
        const list = Bluetooth.devices.values ?? []
        const out = []
        for (let i = 0; i < list.length; i++) {
            const d = list[i]
            if (d && (d.paired || d.bonded || d.connected))
                out.push(d)
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            return String(a.name || a.deviceName || a.address).localeCompare(String(b.name || b.deviceName || b.address))
        })
        return out
    }

    readonly property var btScannedDevices: {
        const list = Bluetooth.devices.values ?? []
        const out = []
        for (let i = 0; i < list.length; i++) {
            const d = list[i]
            if (!d || d.paired || d.bonded || d.connected)
                continue
            const devName = String(d.deviceName ?? "").trim()
            const aliasName = String(d.name ?? "").trim()
            const addr = String(d.address ?? "").trim()
            const looksLikeAddr = aliasName === addr || aliasName === addr.replace(/:/g, "-")
            if (d.pairing || devName.length > 0 || (aliasName.length > 0 && !looksLikeAddr))
                out.push(d)
        }
        out.sort((a, b) => String(a.name || a.deviceName).localeCompare(String(b.name || b.deviceName)))
        return out
    }

    readonly property var btDevicesList: btPairedDevices.concat(btScannedDevices)

    readonly property bool wifiScanning: view.active && view.page === "wifi" && Networking.wifiEnabled
                                         && ((view.wifiDevice?.scannerEnabled ?? false) || wifiRescanProc.running)

    Process {
        id: wifiRescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
    }

    function requestWifiScan(): void {
        if (!view.wifiDevice || !Networking.wifiEnabled)
            return
        if (!view.wifiDevice.scannerEnabled)
            view.wifiDevice.scannerEnabled = true
        if (!wifiRescanProc.running)
            wifiRescanProc.running = true
    }

    function syncWifiScan(): void {
        if (!view.wifiDevice)
            return
        const wantScan = view.active && Networking.wifiEnabled
        if (view.wifiDevice.scannerEnabled !== wantScan)
            view.wifiDevice.scannerEnabled = wantScan
        if (wantScan)
            view.requestWifiScan()
    }

    Timer {
        id: wifiReassertTimer
        interval: 600
        repeat: false
        onTriggered: view.syncWifiScan()
    }

    Timer {
        id: wifiKeepScanTimer
        interval: 6000
        repeat: true
        running: view.active && view.page === "wifi" && Networking.wifiEnabled
        onTriggered: view.requestWifiScan()
    }

    Connections {
        target: Networking
        function onWifiEnabledChanged(): void {
            view.syncWifiScan()
            if (view.active && Networking.wifiEnabled)
                wifiReassertTimer.restart()
        }
    }

    Connections {
        target: view.wifiDevice
        function onScannerEnabledChanged(): void {
            if (view.active && Networking.wifiEnabled && !view.wifiDevice.scannerEnabled)
                wifiReassertTimer.restart()
        }
    }

    onWifiDeviceChanged: view.syncWifiScan()

    property string pendingBtAddr: ""
    property string pendingBtAction: "" // "connect" | "disconnect" | ""

    Timer {
        id: btPendingTimer
        interval: 8000
        repeat: false
        onTriggered: {
            view.pendingBtAddr = ""
            view.pendingBtAction = ""
            view.syncBtDiscovery()
        }
    }

    function connectBtDevice(d): void {
        if (!d)
            return
        if (!d.trusted)
            d.trusted = true
        view.pendingBtAddr = String(d.address ?? "")
        view.pendingBtAction = "connect"
        btPendingTimer.restart()
        btKeepScanTimer.stop()
        if (view.btAdapter && view.btAdapter.discovering)
            view.btAdapter.discovering = false
        Qt.callLater(() => {
            if (d)
                d.connect()
        })
    }

    function disconnectBtDevice(d): void {
        if (!d)
            return
        view.pendingBtAddr = String(d.address ?? "")
        view.pendingBtAction = "disconnect"
        btPendingTimer.restart()
        d.disconnect()
    }

    function pairBtDevice(d): void {
        if (!d)
            return
        if (view.btAdapter) {
            if (!view.btAdapter.pairable)
                view.btAdapter.pairable = true
            if (view.btAdapter.discovering)
                view.btAdapter.discovering = false
        }
        if (!d.trusted)
            d.trusted = true
        btKeepScanTimer.stop()
        Qt.callLater(() => {
            if (d)
                d.pair()
        })
    }

    function syncBtDiscovery(): void {
        if (!view.btAdapter)
            return
        const onBtPage = view.active && view.page === "bluetooth" && view.btAdapter.enabled
        if (onBtPage && !view.btAdapter.pairable)
            view.btAdapter.pairable = true
        const wantScan = onBtPage && view.pendingBtAction !== "connect"
        if (wantScan) {
            if (!view.btAdapter.discovering)
                view.btAdapter.discovering = true
        } else {
            btKeepScanTimer.stop()
            if (view.btAdapter.discovering)
                view.btAdapter.discovering = false
        }
    }

    Timer {
        id: btKeepScanTimer
        interval: 900
        repeat: false
        onTriggered: view.syncBtDiscovery()
    }

    Connections {
        target: view.btAdapter
        function onEnabledChanged(): void {
            view.syncBtDiscovery()
        }
        function onDiscoveringChanged(): void {
            if (view.active && view.page === "bluetooth" && view.btAdapter?.enabled
                && view.pendingBtAction !== "connect" && !view.btAdapter.discovering)
                btKeepScanTimer.restart()
        }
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
        view.selectedIndex = 0
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    onActiveChanged: {
        view.syncWifiScan()
        view.syncBtDiscovery()
    }

    onPageChanged: {
        view.syncWifiScan()
        view.syncBtDiscovery()
    }

    Keys.onLeftPressed: {
        if (view.page === "main")
            view.moveSelection(-1)
    }
    Keys.onRightPressed: {
        if (view.page === "main")
            view.moveSelection(1)
    }
    Keys.onReturnPressed: {
        if (view.page === "main")
            view.triggerTile(view.selectedIndex)
    }
    Keys.onEnterPressed: {
        if (view.page === "main")
            view.triggerTile(view.selectedIndex)
    }
    Keys.onSpacePressed: {
        if (view.page === "main")
            view.triggerTile(view.selectedIndex)
    }
    Keys.onPressed: (event) => {
        if (view.page !== "main")
            return
        if (event.key === Qt.Key_H) {
            view.moveSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_L || event.key === Qt.Key_Tab) {
            view.moveSelection(1)
            event.accepted = true
        } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
            view.triggerTile(event.key - Qt.Key_1)
            event.accepted = true
        }
    }

    Keys.onEscapePressed: {
        if (view.page !== "main") {
            view.page = "main"
            view.forceActiveFocus()
        } else {
            view.requestClose()
        }
    }

    // Main Control Center Page
    Item {
        id: mainPage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.mainW
        opacity: view.page === "main" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "main" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: view.page === "main" ? 220 : 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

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

            MouseArea {
                anchors.fill: parent
                z: -1
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: view.requestClose()
            }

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

                // Power menu quick action
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: powerBtnHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55)
                    border.width: 1
                    border.color: powerBtnHover.hovered ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    HoverHandler { id: powerBtnHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.requestPowerMenu()
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue8ac"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 15
                        font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                        color: powerBtnHover.hovered ? Colors.primary : Colors.secondary
                    }
                }
            }
        }

        // Horizontal Quick Toggles Track (with PowerView-style sliding selection pill & animations)
        Item {
            id: tileTrack
            anchors.top: headerRow.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 76

            readonly property real tileGap: 8
            readonly property real tileW: (width - tileGap * 4) / 5
            readonly property real tileH: 76
            readonly property color selectedAccent: {
                if (view.selectedIndex === 2) return "#fab387"
                if (view.selectedIndex === 3) return "#f38ba8"
                if (view.selectedIndex === 4) return "#a6e3a1"
                return Colors.primary
            }

            // Static base slots
            Row {
                anchors.fill: parent
                spacing: tileTrack.tileGap

                Repeater {
                    model: 5

                    delegate: Rectangle {
                        id: baseSlot
                        required property int index
                        readonly property bool isOn: {
                            if (index === 0) return Networking.wifiEnabled
                            if (index === 1) return view.btAdapter?.enabled ?? false
                            if (index === 2) return view.nightLightEnabled
                            if (index === 3) return view.recordingActive
                            return false
                        }
                        readonly property color accent: {
                            if (index === 2) return "#fab387"
                            if (index === 3) return "#f38ba8"
                            if (index === 4) return "#a6e3a1"
                            return Colors.primary
                        }

                        width: tileTrack.tileW
                        height: tileTrack.tileH
                        radius: 16
                        color: baseSlot.isOn
                               ? Qt.rgba(baseSlot.accent.r, baseSlot.accent.g, baseSlot.accent.b, 0.14)
                               : Colors.surfaceAlt
                        border.width: 1
                        border.color: baseSlot.isOn
                                      ? Qt.rgba(baseSlot.accent.r, baseSlot.accent.g, baseSlot.accent.b, 0.42)
                                      : Colors.border
                        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                }
            }

            // Smooth sliding selection highlight (matches PowerView / PowerProfileView)
            Rectangle {
                id: selectionPill
                x: view.selectedIndex * (tileTrack.tileW + tileTrack.tileGap)
                y: 0
                width: tileTrack.tileW
                height: tileTrack.tileH
                radius: 16
                color: Qt.rgba(tileTrack.selectedAccent.r, tileTrack.selectedAccent.g, tileTrack.selectedAccent.b, 0.16)
                border.width: 1
                border.color: Qt.rgba(tileTrack.selectedAccent.r, tileTrack.selectedAccent.g, tileTrack.selectedAccent.b, 0.65)

                Behavior on x { enabled: view.active && view.page === "main"; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }
                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            // Interactive 4 tiles on top
            Row {
                anchors.fill: parent
                spacing: tileTrack.tileGap

                // Tile 0: Wi-Fi
                Item {
                    id: wifiTile
                    readonly property bool selected: view.selectedIndex === 0
                    readonly property bool isOn: Networking.wifiEnabled
                    property real fillLevel: (wifiTile.selected || wifiTile.isOn) ? 1.0 : 0.0
                    Behavior on fillLevel { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    width: tileTrack.tileW
                    height: tileTrack.tileH

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered)
                                view.selectedIndex = 0
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerTile(0)
                    }

                    Item {
                        anchors.fill: parent
                        scale: wifiTile.selected ? 1.05 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        Text {
                            id: wifiTileIcon
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.leftMargin: 11
                            anchors.topMargin: 10
                            text: wifiTile.isOn ? "\ue63e" : "\ue648"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 19
                            font.variableAxes: ({ "FILL": wifiTile.fillLevel, "GRAD": 0, "opsz": 24, "wght": 600 })
                            color: (wifiTile.isOn || wifiTile.selected) ? Colors.primary : Colors.secondary
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            SequentialAnimation on opacity {
                                running: view.wifiIsConnecting || view.wifiIsDisconnecting
                                loops: Animation.Infinite
                                onRunningChanged: { if (!running) wifiTileIcon.opacity = 1.0 }
                                NumberAnimation { from: 1.0; to: 0.35; duration: 500; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.35; to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                            }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 11
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 9
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: "Wi-Fi"
                                font.family: "Rubik"
                                font.weight: wifiTile.selected ? Font.Medium : Font.Normal
                                font.pixelSize: 12
                                color: wifiTile.selected ? Colors.primary : Colors.text
                                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: {
                                    if (!wifiTile.isOn)
                                        return "Off"
                                    if (view.wifiIsDisconnecting)
                                        return "Disconnecting..."
                                    if (view.wifiIsConnecting) {
                                        const targetName = view.connectingWifi?.name
                                            || (view.pendingAction === "connect" ? view.pendingNetName : "")
                                        return targetName !== "" ? ("Connecting · " + targetName) : "Connecting..."
                                    }
                                    return view.connectedWifi ? view.connectedWifi.name : "Disconnected"
                                }
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: (view.wifiIsConnecting || wifiTile.isOn) ? Colors.secondary : Colors.textMuted
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 6
                        anchors.topMargin: 7
                        width: 24
                        height: 24
                        radius: 8
                        color: wifiArrowHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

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
                            font.pixelSize: 16
                            color: wifiArrowHover.hovered ? Colors.primary : Colors.textMuted
                        }
                    }
                }

                // Tile 1: Bluetooth
                Item {
                    id: btTile
                    readonly property bool selected: view.selectedIndex === 1
                    readonly property bool isOn: view.btAdapter?.enabled ?? false
                    property real fillLevel: (btTile.selected || btTile.isOn) ? 1.0 : 0.0
                    Behavior on fillLevel { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    width: tileTrack.tileW
                    height: tileTrack.tileH

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered)
                                view.selectedIndex = 1
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerTile(1)
                    }

                    Item {
                        anchors.fill: parent
                        scale: btTile.selected ? 1.05 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        Text {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.leftMargin: 11
                            anchors.topMargin: 10
                            text: btTile.isOn ? "\ue1a7" : "\ue1a9"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 19
                            font.variableAxes: ({ "FILL": btTile.fillLevel, "GRAD": 0, "opsz": 24, "wght": 600 })
                            color: (btTile.isOn || btTile.selected) ? Colors.primary : Colors.secondary
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 11
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 9
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: "Bluetooth"
                                font.family: "Rubik"
                                font.weight: btTile.selected ? Font.Medium : Font.Normal
                                font.pixelSize: 12
                                color: btTile.selected ? Colors.primary : Colors.text
                                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: view.btSubtitle
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: btTile.isOn ? Colors.secondary : Colors.textMuted
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 6
                        anchors.topMargin: 7
                        width: 24
                        height: 24
                        radius: 8
                        color: btArrowHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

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
                            font.pixelSize: 16
                            color: btArrowHover.hovered ? Colors.primary : Colors.textMuted
                        }
                    }
                }

                // Tile 2: Night Light
                Item {
                    id: nightTile
                    readonly property bool selected: view.selectedIndex === 2
                    readonly property bool isOn: view.nightLightEnabled
                    readonly property color accent: "#fab387"
                    property real fillLevel: (nightTile.selected || nightTile.isOn) ? 1.0 : 0.0
                    Behavior on fillLevel { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    width: tileTrack.tileW
                    height: tileTrack.tileH

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered)
                                view.selectedIndex = 2
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerTile(2)
                    }

                    Item {
                        anchors.fill: parent
                        scale: nightTile.selected ? 1.05 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        // Warm glow halo behind moon icon when enabled
                        Rectangle {
                            anchors.centerIn: nightIcon
                            width: 24
                            height: 24
                            radius: 12
                            color: nightTile.accent
                            opacity: nightTile.isOn ? 0.22 : 0.0
                            scale: nightTile.isOn ? 1.0 : 0.65
                            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on scale   { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                        }

                        Text {
                            id: nightIcon
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.leftMargin: 11
                            anchors.topMargin: 10
                            text: "\ue51c"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 19
                            font.variableAxes: ({ "FILL": nightTile.fillLevel, "GRAD": 0, "opsz": 24, "wght": 600 })
                            rotation: nightTile.isOn ? -14 : 0
                            Behavior on rotation { NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                            color: (nightTile.isOn || nightTile.selected) ? nightTile.accent : Colors.secondary
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 11
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 9
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: "Night Light"
                                font.family: "Rubik"
                                font.weight: nightTile.selected ? Font.Medium : Font.Normal
                                font.pixelSize: 12
                                color: (nightTile.isOn || nightTile.selected) ? nightTile.accent : Colors.text
                                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: nightTile.isOn ? "4000K" : "Off"
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: nightTile.isOn ? nightTile.accent : Colors.textMuted
                            }
                        }
                    }
                }

                // Tile 3: Screen Record (gpu-screen-recorder)
                Item {
                    id: recordTile
                    readonly property bool selected: view.selectedIndex === 3
                    readonly property bool isOn: view.recordingActive
                    readonly property color accent: "#f38ba8"
                    property real fillLevel: (recordTile.selected || recordTile.isOn) ? 1.0 : 0.0
                    Behavior on fillLevel { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    width: tileTrack.tileW
                    height: tileTrack.tileH

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered)
                                view.selectedIndex = 3
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerTile(3)
                    }

                    Item {
                        anchors.fill: parent
                        scale: recordTile.selected ? 1.05 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        Text {
                            id: recIcon
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.leftMargin: 11
                            anchors.topMargin: 10
                            text: recordTile.isOn ? "\ue047" : "\ue04b"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 19
                            font.variableAxes: ({ "FILL": recordTile.fillLevel, "GRAD": 0, "opsz": 24, "wght": 600 })
                            color: (recordTile.isOn || recordTile.selected) ? recordTile.accent : Colors.secondary
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        // Pulsing red REC indicator when actively recording
                        Rectangle {
                            id: recPulseDot
                            anchors.left: recIcon.right
                            anchors.leftMargin: 5
                            anchors.verticalCenter: recIcon.verticalCenter
                            width: 6
                            height: 6
                            radius: 3
                            color: recordTile.accent
                            visible: recordTile.isOn

                            SequentialAnimation on opacity {
                                running: recordTile.isOn && view.active
                                loops: Animation.Infinite
                                NumberAnimation { from: 1.0; to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.25; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                            }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 11
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 9
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: recordTile.isOn ? "Stop Rec" : "Record"
                                font.family: "Rubik"
                                font.weight: (recordTile.isOn || recordTile.selected) ? Font.Medium : Font.Normal
                                font.pixelSize: 12
                                color: (recordTile.isOn || recordTile.selected) ? recordTile.accent : Colors.text
                                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: recordTile.isOn ? view.formatDuration(view.recordElapsedSec) : "Options"
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: recordTile.isOn ? recordTile.accent : Colors.textMuted
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 6
                        anchors.topMargin: 7
                        width: 24
                        height: 24
                        radius: 8
                        color: recArrowHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                        HoverHandler { id: recArrowHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.page = "record"
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "\ue5cc"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 16
                            color: recArrowHover.hovered ? recordTile.accent : Colors.textMuted
                        }
                    }
                }

                // Tile 4: Screenshot (grim + slurp)
                Item {
                    id: shotTile
                    readonly property bool selected: view.selectedIndex === 4
                    readonly property color accent: "#a6e3a1"
                    property real fillLevel: shotTile.selected ? 1.0 : 0.0
                    Behavior on fillLevel { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    width: tileTrack.tileW
                    height: tileTrack.tileH

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered)
                                view.selectedIndex = 4
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.triggerTile(4)
                    }

                    Item {
                        anchors.fill: parent
                        scale: shotTile.selected ? 1.05 : 1.0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        Text {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.leftMargin: 11
                            anchors.topMargin: 10
                            text: "\uf056"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 19
                            font.variableAxes: ({ "FILL": shotTile.fillLevel, "GRAD": 0, "opsz": 24, "wght": 600 })
                            color: shotTile.selected ? shotTile.accent : Colors.secondary
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 11
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 9
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: "Screenshot"
                                font.family: "Rubik"
                                font.weight: shotTile.selected ? Font.Medium : Font.Normal
                                font.pixelSize: 12
                                color: shotTile.selected ? shotTile.accent : Colors.text
                                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: "Region · Grim"
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: Colors.textMuted
                            }
                        }
                    }
                }
            }
        }
    }

    // Sub-page: Wi-Fi Networks
    Item {
        id: wifiPage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.subW
        opacity: view.page === "wifi" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "wifi" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: view.page === "wifi" ? 220 : 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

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

                Text {
                    id: wifiHeaderStatus
                    anchors.verticalCenter: parent.verticalCenter
                    visible: view.wifiIsConnecting || view.wifiIsDisconnecting
                    text: view.wifiIsDisconnecting ? "Disconnecting..." : "Connecting..."
                    font.family: "Rubik"
                    font.pixelSize: 11
                    color: view.wifiIsDisconnecting ? Colors.textMuted : Colors.primary
                    opacity: 0.9

                    SequentialAnimation on opacity {
                        running: view.active && view.page === "wifi" && (view.wifiIsConnecting || view.wifiIsDisconnecting)
                        loops: Animation.Infinite
                        onRunningChanged: { if (!running) wifiHeaderStatus.opacity = 0.9 }
                        NumberAnimation { from: 1.0; to: 0.35; duration: 550; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.35; to: 1.0; duration: 550; easing.type: Easing.InOutSine }
                    }
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                // Flashing Wi-Fi scan dot (clickable to trigger an immediate rescan)
                Item {
                    visible: Networking.wifiEnabled
                    width: 16
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.requestWifiScan()
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 8
                        height: 8
                        radius: 4
                        color: view.wifiScanning ? Colors.primary : Colors.textMuted

                        SequentialAnimation on opacity {
                            running: view.wifiScanning
                            loops: Animation.Infinite
                            NumberAnimation { from: 1.0; to: 0.2; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.2; to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                        }
                    }
                }

                // Wi-Fi toggle pill
                Rectangle {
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
        }

        // Wi-Fi off empty message
        Text {
            visible: !Networking.wifiEnabled
            anchors.top: wifiHeader.bottom
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Wi-Fi is turned off"
            font.family: "Rubik"
            font.pixelSize: 12
            color: Colors.textMuted
        }

        Flickable {
            id: wifiScroll
            visible: Networking.wifiEnabled
            anchors.top: wifiHeader.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            clip: true
            contentWidth: width
            contentHeight: wifiContentCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: wifiContentCol
                width: wifiScroll.width
                spacing: 4

                // Section 1: Saved & Connected Networks
                Text {
                    visible: view.savedWifiNetworks.length > 0
                    text: "SAVED (" + view.savedWifiNetworks.length + ")"
                    leftPadding: 6
                    topPadding: 2
                    bottomPadding: 2
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 10
                    font.letterSpacing: 0.8
                    color: Colors.textMuted
                }

                Repeater {
                    model: view.savedWifiNetworks

                    delegate: Rectangle {
                        id: savedNetRow
                        required property var modelData
                        readonly property bool isConnected: savedNetRow.modelData.connected
                        readonly property bool isConnecting: savedNetRow.modelData.state === ConnectionState.Connecting
                            || (savedNetRow.modelData.stateChanging && !savedNetRow.isConnected)
                            || (view.pendingAction === "connect" && view.pendingNetName === savedNetRow.modelData.name && !savedNetRow.isConnected)
                        readonly property bool isDisconnecting: savedNetRow.modelData.state === ConnectionState.Disconnecting
                            || (savedNetRow.modelData.stateChanging && savedNetRow.isConnected)
                            || (view.pendingAction === "disconnect" && view.pendingNetName === savedNetRow.modelData.name && savedNetRow.isConnected)
                        readonly property bool isBusy: savedNetRow.isConnecting || savedNetRow.isDisconnecting

                        width: wifiContentCol.width
                        height: 42
                        radius: 12
                        color: savedNetRow.isConnected
                               ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                               : (savedNetRow.isConnecting
                                   ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                                   : (savedNetHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45)))
                        border.width: 1
                        border.color: (savedNetRow.isConnected || savedNetRow.isConnecting)
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, savedNetRow.isConnected ? 0.45 : 0.35)
                                      : Colors.border
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        HoverHandler { id: savedNetHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const n = savedNetRow.modelData
                                if (n.connected)
                                    view.beginWifiAction(n, "disconnect")
                                else
                                    view.beginWifiAction(n, "connect")
                            }
                        }

                        Text {
                            id: savedNetIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\ue63e"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            color: (savedNetRow.isConnected || savedNetRow.isConnecting) ? Colors.primary : Colors.secondary

                            SequentialAnimation on opacity {
                                running: savedNetRow.isBusy
                                loops: Animation.Infinite
                                onRunningChanged: { if (!running) savedNetIcon.opacity = 1.0 }
                                NumberAnimation { from: 1.0; to: 0.3; duration: 500; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.3; to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            anchors.left: savedNetIcon.right
                            anchors.leftMargin: 10
                            anchors.right: savedNetStatus.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: savedNetRow.modelData.name
                            font.family: "Rubik"
                            font.weight: (savedNetRow.isConnected || savedNetRow.isConnecting) ? Font.Medium : Font.Normal
                            font.pixelSize: 13
                            color: (savedNetRow.isConnected || savedNetRow.isConnecting) ? Colors.primary : Colors.text
                        }

                        Row {
                            id: savedNetStatus
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                id: savedNetDot
                                visible: savedNetRow.isBusy
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: savedNetRow.isConnecting ? Colors.primary : Colors.textMuted

                                SequentialAnimation on opacity {
                                    running: savedNetRow.isBusy
                                    loops: Animation.Infinite
                                    onRunningChanged: { if (!running) savedNetDot.opacity = 1.0 }
                                    NumberAnimation { from: 1.0; to: 0.2; duration: 480; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.2; to: 1.0; duration: 480; easing.type: Easing.InOutSine }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: savedNetRow.isDisconnecting
                                      ? "Disconnecting..."
                                      : (savedNetRow.isConnecting
                                          ? "Connecting..."
                                          : (savedNetRow.isConnected ? "Connected" : "Saved"))
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: (savedNetRow.isConnected || savedNetRow.isConnecting) ? Colors.primary : Colors.textMuted
                            }
                        }
                    }
                }

                // Spacer between Saved and Available sections
                Item {
                    width: 1
                    height: 6
                    visible: view.savedWifiNetworks.length > 0
                }

                // Section 2: Available Networks
                Text {
                    text: "AVAILABLE" + (view.availableWifiNetworks.length > 0 ? (" (" + view.availableWifiNetworks.length + ")") : "")
                    leftPadding: 6
                    topPadding: 2
                    bottomPadding: 2
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 10
                    font.letterSpacing: 0.8
                    color: Colors.textMuted
                }

                Text {
                    visible: view.availableWifiNetworks.length === 0
                    width: wifiContentCol.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: view.wifiScanning ? "Searching for networks..." : "No nearby networks found"
                    font.family: "Rubik"
                    font.pixelSize: 11
                    color: Colors.textMuted
                }

                Repeater {
                    model: view.availableWifiNetworks

                    delegate: Rectangle {
                        id: availNetRow
                        required property var modelData
                        readonly property bool isConnecting: availNetRow.modelData.state === ConnectionState.Connecting
                            || (availNetRow.modelData.stateChanging && !availNetRow.modelData.connected)
                            || (view.pendingAction === "connect" && view.pendingNetName === availNetRow.modelData.name && !availNetRow.modelData.connected)

                        width: wifiContentCol.width
                        height: 42
                        radius: 12
                        color: availNetRow.isConnecting
                               ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                               : (availNetHover.hovered ? Colors.surfaceAlt : "transparent")
                        border.width: 1
                        border.color: availNetRow.isConnecting
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.35)
                                      : (availNetHover.hovered ? Colors.border : Qt.rgba(Colors.border.r, Colors.border.g, Colors.border.b, 0.4))
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        HoverHandler { id: availNetHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const n = availNetRow.modelData
                                if (n.security === WifiSecurityType.Open)
                                    view.beginWifiAction(n, "connect")
                                else
                                    view.requestWifiPassword(n)
                            }
                        }

                        Text {
                            id: availNetIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\ue63e"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            color: (availNetRow.isConnecting || availNetHover.hovered) ? Colors.primary : Colors.textMuted

                            SequentialAnimation on opacity {
                                running: availNetRow.isConnecting
                                loops: Animation.Infinite
                                onRunningChanged: { if (!running) availNetIcon.opacity = 1.0 }
                                NumberAnimation { from: 1.0; to: 0.3; duration: 500; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.3; to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            anchors.left: availNetIcon.right
                            anchors.leftMargin: 10
                            anchors.right: availNetBadge.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: availNetRow.modelData.name
                            font.family: "Rubik"
                            font.weight: availNetRow.isConnecting ? Font.Medium : Font.Normal
                            font.pixelSize: 13
                            color: availNetRow.isConnecting ? Colors.primary : Colors.text
                        }

                        Row {
                            id: availNetBadge
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                id: availNetDot
                                visible: availNetRow.isConnecting
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: Colors.primary

                                SequentialAnimation on opacity {
                                    running: availNetRow.isConnecting
                                    loops: Animation.Infinite
                                    onRunningChanged: { if (!running) availNetDot.opacity = 1.0 }
                                    NumberAnimation { from: 1.0; to: 0.2; duration: 480; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.2; to: 1.0; duration: 480; easing.type: Easing.InOutSine }
                                }
                            }

                            Text {
                                visible: availNetRow.isConnecting
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Connecting..."
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: Colors.primary
                            }

                            Text {
                                visible: !availNetRow.isConnecting && availNetRow.modelData.security !== WifiSecurityType.Open
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\ue897"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 15
                                color: Colors.textMuted
                            }
                        }
                    }
                }
            }
        }
    }

    // Sub-page: Bluetooth Devices
    Item {
        id: btPage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.subW
        opacity: view.page === "bluetooth" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "bluetooth" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: view.page === "bluetooth" ? 220 : 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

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
                spacing: 10

                // Flashing Bluetooth scan dot (clickable to nudge discovery)
                Item {
                    visible: view.btAdapter?.enabled ?? false
                    width: 16
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.syncBtDiscovery()
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 8
                        height: 8
                        radius: 4
                        color: (view.btAdapter?.discovering ?? false) ? Colors.primary : Colors.textMuted

                        SequentialAnimation on opacity {
                            running: view.active && view.page === "bluetooth" && (view.btAdapter?.discovering ?? false)
                            loops: Animation.Infinite
                            NumberAnimation { from: 1.0; to: 0.2; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.2; to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                        }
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

        // Bluetooth off empty state
        Text {
            visible: !(view.btAdapter?.enabled ?? false)
            anchors.top: btHeader.bottom
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Bluetooth is turned off"
            font.family: "Rubik"
            font.pixelSize: 12
            color: Colors.textMuted
        }

        Flickable {
            id: btScroll
            visible: view.btAdapter?.enabled ?? false
            anchors.top: btHeader.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            clip: true
            contentWidth: width
            contentHeight: btContentCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: btContentCol
                width: btScroll.width
                spacing: 4

                // Section 1: Paired & Connected Devices
                Text {
                    visible: view.btPairedDevices.length > 0
                    text: "PAIRED (" + view.btPairedDevices.length + ")"
                    leftPadding: 6
                    topPadding: 2
                    bottomPadding: 2
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 10
                    font.letterSpacing: 0.8
                    color: Colors.textMuted
                }

                Repeater {
                    model: view.btPairedDevices

                    delegate: Rectangle {
                        id: pairedRow
                        required property var modelData
                        readonly property bool isConnected: pairedRow.modelData.connected
                        readonly property bool isConnecting: pairedRow.modelData.state === BluetoothDeviceState.Connecting
                            || (view.pendingBtAction === "connect" && view.pendingBtAddr === String(pairedRow.modelData.address ?? "") && !pairedRow.isConnected)
                        readonly property bool isDisconnecting: pairedRow.modelData.state === BluetoothDeviceState.Disconnecting
                            || (view.pendingBtAction === "disconnect" && view.pendingBtAddr === String(pairedRow.modelData.address ?? "") && pairedRow.isConnected)
                        readonly property bool isBusy: pairedRow.isConnecting || pairedRow.isDisconnecting

                        onIsConnectedChanged: {
                            if (view.pendingBtAddr === String(pairedRow.modelData.address ?? "")) {
                                if ((view.pendingBtAction === "connect" && pairedRow.isConnected)
                                    || (view.pendingBtAction === "disconnect" && !pairedRow.isConnected)) {
                                    view.pendingBtAddr = ""
                                    view.pendingBtAction = ""
                                    btPendingTimer.stop()
                                    view.syncBtDiscovery()
                                }
                            }
                        }

                        width: btContentCol.width
                        height: 42
                        radius: 12
                        color: pairedRow.isConnected
                               ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                               : (pairedRow.isConnecting
                                   ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                                   : (pairedHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45)))
                        border.width: 1
                        border.color: (pairedRow.isConnected || pairedRow.isConnecting)
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, pairedRow.isConnected ? 0.45 : 0.35)
                                      : Colors.border
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        HoverHandler { id: pairedHover }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                const d = pairedRow.modelData
                                if (mouse.button === Qt.RightButton)
                                    d.forget()
                                else if (d.connected)
                                    view.disconnectBtDevice(d)
                                else
                                    view.connectBtDevice(d)
                            }
                        }

                        Text {
                            id: pairedIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\ue1a7"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            font.variableAxes: ({ "FILL": pairedRow.isConnected ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                            color: (pairedRow.isConnected || pairedRow.isConnecting) ? Colors.primary : Colors.secondary

                            SequentialAnimation on opacity {
                                running: pairedRow.isBusy
                                loops: Animation.Infinite
                                onRunningChanged: { if (!running) pairedIcon.opacity = 1.0 }
                                NumberAnimation { from: 1.0; to: 0.3; duration: 500; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.3; to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            anchors.left: pairedIcon.right
                            anchors.leftMargin: 10
                            anchors.right: pairedStatusText.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: pairedRow.modelData.name || pairedRow.modelData.deviceName || pairedRow.modelData.address
                            font.family: "Rubik"
                            font.weight: (pairedRow.isConnected || pairedRow.isConnecting) ? Font.Medium : Font.Normal
                            font.pixelSize: 13
                            color: (pairedRow.isConnected || pairedRow.isConnecting) ? Colors.primary : Colors.text
                        }

                        Row {
                            id: pairedStatusText
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                id: pairedDot
                                visible: pairedRow.isBusy
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: pairedRow.isConnecting ? Colors.primary : Colors.textMuted

                                SequentialAnimation on opacity {
                                    running: pairedRow.isBusy
                                    loops: Animation.Infinite
                                    onRunningChanged: { if (!running) pairedDot.opacity = 1.0 }
                                    NumberAnimation { from: 1.0; to: 0.2; duration: 480; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.2; to: 1.0; duration: 480; easing.type: Easing.InOutSine }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: {
                                    const d = pairedRow.modelData
                                    if (pairedRow.isDisconnecting)
                                        return "Disconnecting..."
                                    if (pairedRow.isConnecting)
                                        return "Connecting..."
                                    if (d.connected && d.batteryAvailable) {
                                        const b = d.battery > 1 ? Math.round(d.battery) : Math.round(d.battery * 100)
                                        return "Connected · " + b + "%"
                                    }
                                    return d.connected ? "Connected" : "Saved"
                                }
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: (pairedRow.isConnected || pairedRow.isConnecting) ? Colors.primary : Colors.textMuted
                            }
                        }
                    }
                }

                // Spacer between Paired and Discovered sections
                Item {
                    width: 1
                    height: 6
                    visible: view.btPairedDevices.length > 0
                }

                // Section 2: Newly Scanned / Available Devices
                Text {
                    text: "AVAILABLE" + (view.btScannedDevices.length > 0 ? (" (" + view.btScannedDevices.length + ")") : "")
                    leftPadding: 6
                    topPadding: 2
                    bottomPadding: 2
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 10
                    font.letterSpacing: 0.8
                    color: Colors.textMuted
                }

                Text {
                    visible: view.btScannedDevices.length === 0
                    width: btContentCol.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: (view.btAdapter?.discovering ?? false) ? "Searching for nearby devices..." : "No nearby devices found"
                    font.family: "Rubik"
                    font.pixelSize: 11
                    color: Colors.textMuted
                }

                Repeater {
                    model: view.btScannedDevices

                    delegate: Rectangle {
                        id: scanRow
                        required property var modelData
                        width: btContentCol.width
                        height: 42
                        radius: 12
                        color: scanHover.hovered ? Colors.surfaceAlt : "transparent"
                        border.width: 1
                        border.color: scanHover.hovered ? Colors.border : Qt.rgba(Colors.border.r, Colors.border.g, Colors.border.b, 0.4)
                        Behavior on color { ColorAnimation { duration: 140 } }

                        HoverHandler { id: scanHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const d = scanRow.modelData
                                if (d.pairing)
                                    d.cancelPair()
                                else
                                    view.pairBtDevice(d)
                            }
                        }

                        Text {
                            id: scanIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\ue1a8"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            color: scanHover.hovered ? Colors.primary : Colors.textMuted
                        }

                        Text {
                            anchors.left: scanIcon.right
                            anchors.leftMargin: 10
                            anchors.right: scanPairPill.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: scanRow.modelData.deviceName || scanRow.modelData.name || scanRow.modelData.address
                            font.family: "Rubik"
                            font.weight: Font.Normal
                            font.pixelSize: 13
                            color: Colors.text
                        }

                        Rectangle {
                            id: scanPairPill
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: scanPairLabel.implicitWidth + 14
                            height: 22
                            radius: 11
                            color: scanRow.modelData.pairing
                                   ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                                   : Colors.surfaceAlt
                            border.width: 1
                            border.color: scanRow.modelData.pairing || scanHover.hovered ? Colors.primary : Colors.border

                            Text {
                                id: scanPairLabel
                                anchors.centerIn: parent
                                text: scanRow.modelData.pairing ? "Pairing..." : "Pair"
                                font.family: "Rubik"
                                font.weight: Font.Medium
                                font.pixelSize: 10
                                color: scanRow.modelData.pairing || scanHover.hovered ? Colors.primary : Colors.secondary
                            }
                        }
                    }
                }
            }
        }
    }

    // Sub-page: Screen Recording Options (gpu-screen-recorder)
    Item {
        id: recordPage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.mainW
        opacity: view.page === "record" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "record" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: view.page === "record" ? 220 : 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

        Item {
            id: recHeader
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
                    color: recBackHover.hovered ? Colors.surfaceAlt : "transparent"
                    HoverHandler { id: recBackHover }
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
                    text: "Screen Record"
                    font.family: "Gabarito"
                    font.weight: Font.ExtraBold
                    font.pixelSize: 16
                    color: Colors.secondary
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: recBadgeRow.implicitWidth + 14
                height: 22
                radius: 11
                color: view.recordingActive
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.18)
                       : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.75)
                border.width: 1
                border.color: view.recordingActive ? Qt.rgba(0.953, 0.545, 0.659, 0.55) : Colors.border

                Row {
                    id: recBadgeRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        visible: view.recordingActive
                        color: "#f38ba8"
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.recordingActive ? ("REC · " + view.formatDuration(view.recordElapsedSec)) : "60 fps · MP4"
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 10
                        color: view.recordingActive ? "#f38ba8" : Colors.textMuted
                    }
                }
            }
        }

        Column {
            anchors.top: recHeader.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 10

            // Option 1: Microphone (With Mic / Without Mic)
            Item {
                id: micOptTrack
                width: parent.width
                height: 44

                readonly property real halfW: (width - 8) / 2
                readonly property int choiceIdx: view.recordMicAudio ? 0 : 1

                Row {
                    anchors.fill: parent
                    spacing: 8

                    Rectangle {
                        width: micOptTrack.halfW
                        height: 44
                        radius: 14
                        color: Colors.surfaceAlt
                        border.width: 1
                        border.color: Colors.border
                    }
                    Rectangle {
                        width: micOptTrack.halfW
                        height: 44
                        radius: 14
                        color: Colors.surfaceAlt
                        border.width: 1
                        border.color: Colors.border
                    }
                }

                Rectangle {
                    x: micOptTrack.choiceIdx * (micOptTrack.halfW + 8)
                    y: 0
                    width: micOptTrack.halfW
                    height: 44
                    radius: 14
                    color: view.recordMicAudio
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                           : Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.12)
                    border.width: 1
                    border.color: view.recordMicAudio ? Colors.primary : Colors.secondary
                    Behavior on x { enabled: view.active && view.page === "record"; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on border.color { ColorAnimation { duration: 160 } }
                }

                Row {
                    anchors.fill: parent
                    spacing: 8

                    Repeater {
                        model: [
                            { withAudio: true,  label: "With Mic",    icon: "\ue029" },
                            { withAudio: false, label: "Without Mic", icon: "\ue02b" }
                        ]

                        delegate: Item {
                            id: micOptItem
                            required property var modelData
                            readonly property bool activeChoice: view.recordMicAudio === modelData.withAudio
                            width: micOptTrack.halfW
                            height: 44

                            MouseArea {
                                anchors.fill: parent
                                enabled: !view.recordingActive
                                cursorShape: view.recordingActive ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                                onClicked: view.setRecordAudio(view.recordDesktopAudio, micOptItem.modelData.withAudio)
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 7
                                scale: micOptItem.activeChoice ? 1.04 : 1.0
                                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: micOptItem.modelData.icon
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 18
                                    font.variableAxes: ({ "FILL": micOptItem.activeChoice ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                                    color: micOptItem.activeChoice
                                           ? (micOptItem.modelData.withAudio ? Colors.primary : Colors.secondary)
                                           : Colors.textMuted
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: micOptItem.modelData.label
                                    font.family: "Rubik"
                                    font.weight: micOptItem.activeChoice ? Font.Medium : Font.Normal
                                    font.pixelSize: 12
                                    color: micOptItem.activeChoice ? Colors.text : Colors.textMuted
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                            }
                        }
                    }
                }
            }

            // Option 2: Desktop Audio (With Desktop Audio / Without Desktop Audio)
            Item {
                id: sysOptTrack
                width: parent.width
                height: 44

                readonly property real halfW: (width - 8) / 2
                readonly property int choiceIdx: view.recordDesktopAudio ? 0 : 1

                Row {
                    anchors.fill: parent
                    spacing: 8

                    Rectangle {
                        width: sysOptTrack.halfW
                        height: 44
                        radius: 14
                        color: Colors.surfaceAlt
                        border.width: 1
                        border.color: Colors.border
                    }
                    Rectangle {
                        width: sysOptTrack.halfW
                        height: 44
                        radius: 14
                        color: Colors.surfaceAlt
                        border.width: 1
                        border.color: Colors.border
                    }
                }

                Rectangle {
                    x: sysOptTrack.choiceIdx * (sysOptTrack.halfW + 8)
                    y: 0
                    width: sysOptTrack.halfW
                    height: 44
                    radius: 14
                    color: view.recordDesktopAudio
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                           : Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.12)
                    border.width: 1
                    border.color: view.recordDesktopAudio ? Colors.primary : Colors.secondary
                    Behavior on x { enabled: view.active && view.page === "record"; NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on border.color { ColorAnimation { duration: 160 } }
                }

                Row {
                    anchors.fill: parent
                    spacing: 8

                    Repeater {
                        model: [
                            { withAudio: true,  label: "With Desktop Audio",    icon: "\ue050" },
                            { withAudio: false, label: "Without Desktop Audio", icon: "\ue04f" }
                        ]

                        delegate: Item {
                            id: sysOptItem
                            required property var modelData
                            readonly property bool activeChoice: view.recordDesktopAudio === modelData.withAudio
                            width: sysOptTrack.halfW
                            height: 44

                            MouseArea {
                                anchors.fill: parent
                                enabled: !view.recordingActive
                                cursorShape: view.recordingActive ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                                onClicked: view.setRecordAudio(sysOptItem.modelData.withAudio, view.recordMicAudio)
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                scale: sysOptItem.activeChoice ? 1.04 : 1.0
                                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: sysOptItem.modelData.icon
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 18
                                    font.variableAxes: ({ "FILL": sysOptItem.activeChoice ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                                    color: sysOptItem.activeChoice
                                           ? (sysOptItem.modelData.withAudio ? Colors.primary : Colors.secondary)
                                           : Colors.textMuted
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: sysOptItem.modelData.label
                                    font.family: "Rubik"
                                    font.weight: sysOptItem.activeChoice ? Font.Medium : Font.Normal
                                    font.pixelSize: 11
                                    color: sysOptItem.activeChoice ? Colors.text : Colors.textMuted
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                            }
                        }
                    }
                }
            }

            // Start / Stop Recording Action Button
            Rectangle {
                id: recActionBtn
                width: parent.width
                height: 44
                radius: 15
                readonly property color btnAccent: view.recordingActive ? "#f38ba8" : Colors.primary
                color: Qt.rgba(btnAccent.r, btnAccent.g, btnAccent.b, recActionHover.hovered ? 0.28 : 0.18)
                border.width: 1
                border.color: btnAccent
                scale: recActionMouse.pressed ? 0.98 : (recActionHover.hovered ? 1.01 : 1.0)
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                HoverHandler { id: recActionHover }
                MouseArea {
                    id: recActionMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (view.recordingActive)
                            view.stopRecording()
                        else
                            view.startRecording(view.recordDesktopAudio, view.recordMicAudio)
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.recordingActive ? "\ue047" : "\ue837"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 19
                        font.variableAxes: ({ "FILL": 1, "GRAD": 0, "opsz": 24, "wght": 600 })
                        color: view.recordingActive ? "#f38ba8" : Colors.primary
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property string summary: {
                            if (view.recordDesktopAudio && view.recordMicAudio) return "Desktop + Mic"
                            if (view.recordDesktopAudio) return "Desktop audio"
                            if (view.recordMicAudio) return "Mic only"
                            return "No audio"
                        }
                        text: view.recordingActive
                              ? ("Stop Recording · " + view.formatDuration(view.recordElapsedSec))
                              : ("Start Recording · " + summary)
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 13
                        color: view.recordingActive ? "#f38ba8" : Colors.text
                    }
                }
            }
        }
    }
}
