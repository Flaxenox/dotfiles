pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Widgets
import ".."

Item {
    id: view

    required property bool active
    property bool caffeineEnabled: false
    property bool nightLightEnabled: false
    property bool recordingActive: false
    property int recordElapsedSec: 0
    property bool recordDesktopAudio: true
    property bool recordMicAudio: false
    property var appIconMap: ({})
    property int selectedIndex: 0
    property int recSourceIndex: 0
    property var openWindows: []

    signal requestClose()
    signal requestLock()
    signal requestPowerMenu()
    signal requestWifiPassword(var net)
    signal toggleCaffeine()
    signal toggleNightLight()
    signal setRecordAudio(bool desktopAudio, bool micAudio)
    signal startRecording(bool desktopAudio, bool micAudio, string recMode, string windowAddr)
    signal stopRecording()
    signal requestScreenshot(string mode)

    // "main" | "wifi" | "bluetooth" | "record" | "recordSource" | "recordWindow"
    property string page: "main"

    readonly property real mainW: 520
    readonly property real subW: 420
    readonly property real cardW: view.page === "main" ? view.mainW : view.subW
    readonly property real cardH: {
        if (view.page === "main")
            return 132
        if (view.page === "record")
            return 112
        if (view.page === "recordSource")
            return 132
        if (view.page === "recordWindow") {
            const winHeadH = 14 + 28 + 10
            const winBodyH = view.openWindows.length === 0 ? 48 : Math.max(48, winListCol.implicitHeight)
            return Math.min(Math.max(124, winHeadH + winBodyH + 14), 380)
        }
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

    property int wifiSelectedIndex: 0
    property int wifiActionIndex: -1
    property int btSelectedIndex: 0
    property int btActionIndex: -1
    property int recControlIndex: 2
    property int winSelectedIndex: 0

    readonly property var wifiNavItems: view.savedWifiNetworks.concat(view.availableWifiNetworks)
    readonly property var btNavItems: view.btPairedDevices.concat(view.btScannedDevices)

    function resolveWindowIcon(cls: string): string {
        const map = view.appIconMap || ({})
        const c = String(cls ?? "").trim()
        if (!c)
            return ""
        const bare = c.replace(/^.*\./, "").toLowerCase()
        const hit = map[c] || map[c.toLowerCase()] || map[bare]
        if (hit)
            return hit
        const found = Quickshell.iconPath(c, true)
        if (found)
            return found
        if (bare && bare !== c.toLowerCase()) {
            const foundBare = Quickshell.iconPath(bare, true)
            if (foundBare)
                return foundBare
        }
        return ""
    }

    function refreshOpenWindows(): void {
        if (!winListProc.running)
            winListProc.running = true
    }

    function triggerRecordSource(idx: int): void {
        view.recSourceIndex = idx
        if (idx === 0) {
            view.startRecording(view.recordDesktopAudio, view.recordMicAudio, "full", "")
        } else if (idx === 1) {
            view.startRecording(view.recordDesktopAudio, view.recordMicAudio, "region", "")
        } else if (idx === 2) {
            view.refreshOpenWindows()
            view.page = "recordWindow"
        }
    }

    Process {
        id: winListProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const raw = JSON.parse(text)
                    const activeWs = Hyprland.focusedWorkspace?.id ?? -1
                    const items = []
                    for (let i = 0; i < raw.length; i++) {
                        const c = raw[i]
                        if (!c || !c.mapped || c.hidden)
                            continue
                        const addr = String(c.address ?? "")
                        if (!addr)
                            continue
                        const wsObj = c.workspace || ({})
                        const wsId = Number(wsObj.id ?? 0)
                        const wsName = String(wsObj.name ?? (wsId > 0 ? String(wsId) : ""))
                        const cls = String(c.class ?? c.initialClass ?? "")
                        const title = String(c.title ?? "").trim() || cls || "Window"
                        items.push({
                            address: addr,
                            appClass: cls,
                            title: title,
                            wsId: wsId,
                            wsName: wsName,
                            onActiveWs: wsId === activeWs
                        })
                    }
                    items.sort((a, b) => {
                        if (a.onActiveWs !== b.onActiveWs)
                            return a.onActiveWs ? -1 : 1
                        if (a.wsId !== b.wsId)
                            return a.wsId - b.wsId
                        return a.title.localeCompare(b.title)
                    })
                    view.openWindows = items
                } catch (e) {
                    view.openWindows = []
                }
            }
        }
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
    property string pendingBtAction: "" // "connect" | "disconnect" | "pair" | ""
    property string pendingBtPairAddr: ""
    property string btActionKind: "" // "connect" | "disconnect" | "pair" | "forget"
    property string btErrorAddr: ""
    property int btRetryCount: 0
    property int btWaitStopTries: 0
    property var btPendingDevice: null
    property bool btAutoConnectSilent: false
    property bool btWasEnabled: false
    property bool btStartupAutoDone: false
    property string expandedBtAddr: ""
    property string expandedWifiName: ""
    property var wifiAutoConnectMap: ({})

    Process {
        id: wifiAutoProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE,AUTOCONNECT", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = ({})
                const lines = String(text ?? "").split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim()
                    if (!line)
                        continue
                    // Fields are colon-delimited; escaped colons in SSIDs appear as \:
                    const parts = line.split(/(?<!\\):/)
                    if (parts.length < 3)
                        continue
                    const name = parts[0].replace(/\\:/g, ":")
                    const type = parts[1]
                    const auto = parts[2]
                    if (type === "802-11-wireless")
                        map[name] = (auto === "yes")
                }
                view.wifiAutoConnectMap = map
            }
        }
    }

    Process {
        id: wifiForgetProc
        onExited: {
            view.refreshWifiAutoConnect()
            view.requestWifiScan()
        }
    }

    Process {
        id: wifiAutoSetProc
        onExited: view.refreshWifiAutoConnect()
    }

    function refreshWifiAutoConnect(): void {
        if (!wifiAutoProc.running)
            wifiAutoProc.running = true
    }

    function isWifiAutoConnect(name: string): bool {
        if (!name || !(name in view.wifiAutoConnectMap))
            return true
        return view.wifiAutoConnectMap[name] === true
    }

    function forgetWifiNetwork(name: string): void {
        if (!name)
            return
        if (view.expandedWifiName === name)
            view.expandedWifiName = ""
        wifiForgetProc.command = ["nmcli", "connection", "delete", "id", name]
        wifiForgetProc.running = false
        wifiForgetProc.running = true
    }

    function toggleWifiAutoConnect(name: string): void {
        if (!name)
            return
        const nextVal = !view.isWifiAutoConnect(name)
        const updated = Object.assign({}, view.wifiAutoConnectMap)
        updated[name] = nextVal
        view.wifiAutoConnectMap = updated
        wifiAutoSetProc.command = [
            "nmcli", "connection", "modify", "id", name,
            "connection.autoconnect", nextVal ? "yes" : "no"
        ]
        wifiAutoSetProc.running = false
        wifiAutoSetProc.running = true
    }

    function forgetBtDevice(d): void {
        if (!d)
            return
        const addr = String(d.address ?? "")
        if (!addr)
            return
        if (view.expandedBtAddr === addr) {
            view.expandedBtAddr = ""
            view.btActionIndex = -1
        }
        btWaitStopTimer.stop()
        btRetryTimer.stop()
        btScanResumeTimer.stop()
        btKeepScanTimer.stop()
        btAutoConnectTimer.stop()
        btErrorClearTimer.stop()
        if (view.pendingBtPairAddr === addr)
            view.pendingBtPairAddr = ""
        if (view.btErrorAddr === addr)
            view.btErrorAddr = ""
        if (view.btAdapter && view.btAdapter.discovering)
            view.btAdapter.discovering = false
        view.btAutoConnectSilent = false
        view.btRetryCount = 0
        view.pendingBtAddr = addr
        view.pendingBtAction = "forget"
        view.btActionKind = "forget"
        view.btPendingDevice = d
        btPendingTimer.restart()
        // Disconnect first so BlueZ/Realtek doesn't leave an orphaned ACL link
        // ("br-connection-already-connected") after RemoveDevice.
        btActionProc.command = [
            "/bin/sh", "-c",
            "addr=\"$1\"; timeout 5 bluetoothctl disconnect \"$addr\" >/dev/null 2>&1 || true; sleep 0.25; timeout 6 bluetoothctl remove \"$addr\" >/dev/null 2>&1 || true",
            "qs-bt-forget",
            addr
        ]
        btActionProc.running = false
        btActionProc.running = true
    }

    Timer {
        id: btForgetRescanTimer
        interval: 450
        repeat: false
        onTriggered: view.syncBtDiscovery()
    }

    Timer {
        id: btAutoConnectTimer
        interval: 1200
        repeat: false
        onTriggered: view.tryAutoConnectBt()
    }

    function tryAutoConnectBt(): void {
        if (!view.btAdapter || !view.btAdapter.enabled)
            return
        if (view.pendingBtAction !== "" || btActionProc.running || btWaitStopTimer.running)
            return
        const list = view.btPairedDevices
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].connected)
                return
        }
        for (let i = 0; i < list.length; i++) {
            const dev = list[i]
            if (dev && (dev.paired || dev.bonded) && dev.trusted && !dev.connected) {
                view.connectBtDevice(dev, true)
                return
            }
        }
    }

    Timer {
        id: btPendingTimer
        interval: 32000
        repeat: false
        onTriggered: {
            btWaitStopTimer.stop()
            btRetryTimer.stop()
            view.pendingBtAddr = ""
            view.pendingBtAction = ""
            view.pendingBtPairAddr = ""
            view.btActionKind = ""
            view.btPendingDevice = null
            view.btRetryCount = 0
            view.syncBtDiscovery()
        }
    }

    Timer {
        id: btErrorClearTimer
        interval: 3500
        repeat: false
        onTriggered: view.btErrorAddr = ""
    }

    Timer {
        id: btScanResumeTimer
        interval: 2200
        repeat: false
        onTriggered: view.syncBtDiscovery()
    }

    Timer {
        id: btRetryTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (view.pendingBtAction === "connect" && view.pendingBtAddr !== "")
                view.startBtConnectProcess(view.pendingBtAddr)
        }
    }

    // Wait for BlueZ to finish stopping discovery before calling Connect/Pair;
    // issuing Connect while StopDiscovery is still in flight causes Realtek BT
    // adapters to abort AVDTP/A2DP setup.
    Timer {
        id: btWaitStopTimer
        interval: 60
        repeat: true
        onTriggered: {
            view.btWaitStopTries++
            const stillScanning = view.btAdapter?.discovering ?? false
            if (stillScanning && view.btWaitStopTries < 10)
                return
            stop()
            const kind = view.btActionKind
            const addr = view.pendingBtAddr
            const dev = view.btPendingDevice
            if (kind === "connect" && addr !== "") {
                view.startBtConnectProcess(addr)
            } else if (kind === "pair" && addr !== "") {
                view.startBtPairProcess(addr)
            }
        }
    }

    Process {
        id: btActionProc
        onExited: (exitCode) => {
            const kind = view.btActionKind
            const addr = view.pendingBtAddr
            if (kind === "" || addr === "")
                return
            if (kind === "connect") {
                if (exitCode === 0) {
                    view.pendingBtAddr = ""
                    view.pendingBtAction = ""
                    view.pendingBtPairAddr = ""
                    view.btActionKind = ""
                    view.btPendingDevice = null
                    view.btRetryCount = 0
                    view.btAutoConnectSilent = false
                    view.btErrorAddr = ""
                    btPendingTimer.stop()
                    btRetryTimer.stop()
                    // Give PipeWire/A2DP a moment to settle before resuming inquiry scan.
                    btScanResumeTimer.restart()
                } else if (!view.btAutoConnectSilent && view.btRetryCount < 1 && addr !== "") {
                    view.btRetryCount++
                    btRetryTimer.restart()
                } else {
                    const silent = view.btAutoConnectSilent
                    view.pendingBtAddr = ""
                    view.pendingBtAction = ""
                    view.pendingBtPairAddr = ""
                    view.btActionKind = ""
                    view.btPendingDevice = null
                    view.btRetryCount = 0
                    view.btAutoConnectSilent = false
                    btPendingTimer.stop()
                    if (!silent) {
                        view.btErrorAddr = addr
                        btErrorClearTimer.restart()
                    }
                    view.syncBtDiscovery()
                }
            } else if (kind === "pair") {
                view.pendingBtAddr = ""
                view.pendingBtAction = ""
                view.pendingBtPairAddr = ""
                view.btActionKind = ""
                view.btPendingDevice = null
                view.btRetryCount = 0
                view.btAutoConnectSilent = false
                btPendingTimer.stop()
                if (exitCode === 0) {
                    view.btErrorAddr = ""
                    btScanResumeTimer.restart()
                } else {
                    view.btErrorAddr = addr
                    btErrorClearTimer.restart()
                    view.syncBtDiscovery()
                }
            } else if (kind === "forget") {
                view.pendingBtAddr = ""
                view.pendingBtAction = ""
                view.pendingBtPairAddr = ""
                view.btActionKind = ""
                view.btPendingDevice = null
                view.btRetryCount = 0
                view.btAutoConnectSilent = false
                btPendingTimer.stop()
                btForgetRescanTimer.restart()
            } else if (kind === "disconnect") {
                view.pendingBtAddr = ""
                view.pendingBtAction = ""
                view.btActionKind = ""
                view.btPendingDevice = null
                view.btRetryCount = 0
                view.btAutoConnectSilent = false
                btPendingTimer.stop()
                view.syncBtDiscovery()
            }
        }
    }

    function startBtConnectProcess(addr: string): void {
        if (!addr)
            return
        view.btActionKind = "connect"
        // Use GNU `timeout` (NOT `bluetoothctl --timeout`, which waits the
        // entire timeout duration even after connect finishes). If BlueZ
        // reports a stale "br-connection-already-connected" link, bounce it once.
        btActionProc.command = [
            "/bin/sh", "-c",
            "addr=\"$1\"; out=$(timeout 12 bluetoothctl connect \"$addr\" 2>&1); rc=$?; if [ $rc -ne 0 ] && printf '%s' \"$out\" | grep -q 'already-connected'; then timeout 4 bluetoothctl disconnect \"$addr\" >/dev/null 2>&1 || true; sleep 0.3; timeout 12 bluetoothctl connect \"$addr\"; exit $?; fi; exit $rc",
            "qs-bt-connect",
            addr
        ]
        btActionProc.running = false
        btActionProc.running = true
    }

    function startBtPairProcess(addr: string): void {
        if (!addr)
            return
        view.btActionKind = "pair"
        // Register a NoInputNoOutput agent for JustWorks pairing, then persist
        // Trusted=yes AFTER pairing succeeds (so auto-connect works by default)
        // and connect immediately.
        btActionProc.command = [
            "/bin/sh", "-c",
            "addr=\"$1\"; if ! bluetoothctl info \"$addr\" 2>/dev/null | grep -q 'Paired: yes'; then timeout 18 bluetoothctl --agent NoInputNoOutput pair \"$addr\" || exit $?; sleep 0.35; fi; timeout 5 bluetoothctl trust \"$addr\" >/dev/null 2>&1 || true; timeout 12 bluetoothctl connect \"$addr\"",
            "qs-bt-pair",
            addr
        ]
        btActionProc.running = false
        btActionProc.running = true
    }

    function connectBtDevice(d, silent): void {
        if (!d)
            return
        const addr = String(d.address ?? "")
        if (!addr)
            return
        // Avoid aborting an in-flight connect on duplicate clicks.
        if (view.pendingBtAction === "connect" && view.pendingBtAddr === addr
            && (btActionProc.running || btWaitStopTimer.running || btRetryTimer.running))
            return
        btRetryTimer.stop()
        btScanResumeTimer.stop()
        btKeepScanTimer.stop()
        btForgetRescanTimer.stop()
        btAutoConnectTimer.stop()
        view.btErrorAddr = ""
        view.btRetryCount = 0
        view.btAutoConnectSilent = silent === true
        view.pendingBtAddr = addr
        view.pendingBtAction = "connect"
        view.btActionKind = "connect"
        view.btPendingDevice = d
        btPendingTimer.restart()
        if (view.btAdapter && view.btAdapter.discovering) {
            view.btAdapter.discovering = false
            view.btWaitStopTries = 0
            btWaitStopTimer.restart()
        } else {
            view.startBtConnectProcess(addr)
        }
    }

    function disconnectBtDevice(d): void {
        if (!d)
            return
        const addr = String(d.address ?? "")
        if (!addr)
            return
        if (view.pendingBtAction === "disconnect" && view.pendingBtAddr === addr && btActionProc.running)
            return
        btWaitStopTimer.stop()
        btRetryTimer.stop()
        btScanResumeTimer.stop()
        btForgetRescanTimer.stop()
        view.btErrorAddr = ""
        view.btRetryCount = 0
        view.pendingBtAddr = addr
        view.pendingBtAction = "disconnect"
        view.btActionKind = "disconnect"
        view.btPendingDevice = d
        btPendingTimer.restart()
        btActionProc.command = ["timeout", "8", "bluetoothctl", "disconnect", addr]
        btActionProc.running = false
        btActionProc.running = true
    }

    function pairBtDevice(d): void {
        if (!d)
            return
        const addr = String(d.address ?? "")
        if (!addr)
            return
        if (view.btAdapter && !view.btAdapter.pairable)
            view.btAdapter.pairable = true
        btRetryTimer.stop()
        btScanResumeTimer.stop()
        btKeepScanTimer.stop()
        btForgetRescanTimer.stop()
        view.btErrorAddr = ""
        view.btRetryCount = 0
        view.pendingBtPairAddr = addr
        view.pendingBtAddr = addr
        view.pendingBtAction = "pair"
        view.btActionKind = "pair"
        view.btPendingDevice = d
        btPendingTimer.restart()
        // If already paired, connect directly; otherwise pair first and let
        // btPairConnectTimer / pairedRow.Component.onCompleted trigger connect.
        if (d.paired || d.bonded) {
            view.pendingBtPairAddr = ""
            if (!d.trusted)
                d.trusted = true
            view.connectBtDevice(d)
            return
        }
        if (!d.trusted)
            d.trusted = true
        if (view.btAdapter && view.btAdapter.discovering) {
            view.btAdapter.discovering = false
            view.btWaitStopTries = 0
            btWaitStopTimer.restart()
        } else {
            view.startBtPairProcess(addr)
        }
    }

    function syncBtDiscovery(): void {
        if (!view.btAdapter)
            return
        const onBtPage = view.active && view.page === "bluetooth" && view.btAdapter.enabled
        if (onBtPage && !view.btAdapter.pairable)
            view.btAdapter.pairable = true
        const busy = view.pendingBtAction !== "" || btWaitStopTimer.running
                     || btRetryTimer.running || btScanResumeTimer.running
                     || btForgetRescanTimer.running || btActionProc.running
        const wantScan = onBtPage && !busy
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
            const nowOn = view.btAdapter?.enabled ?? false
            const turnedOn = nowOn && !view.btWasEnabled
            view.btWasEnabled = nowOn
            if (!nowOn)
                btAutoConnectTimer.stop()
            view.syncBtDiscovery()
            if (turnedOn)
                btAutoConnectTimer.restart()
        }
        function onDiscoveringChanged(): void {
            const busy = view.pendingBtAction !== "" || btWaitStopTimer.running
                         || btRetryTimer.running || btScanResumeTimer.running
                         || btForgetRescanTimer.running || btActionProc.running
            if (view.active && view.page === "bluetooth" && view.btAdapter?.enabled
                && !busy && !view.btAdapter.discovering)
                btKeepScanTimer.restart()
        }
    }

    onBtAdapterChanged: {
        const nowOn = view.btAdapter?.enabled ?? false
        view.btWasEnabled = nowOn
        if (nowOn && !view.btStartupAutoDone) {
            view.btStartupAutoDone = true
            btAutoConnectTimer.restart()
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
        view.recSourceIndex = 0
        view.recControlIndex = 2
        view.wifiSelectedIndex = 0
        view.wifiActionIndex = -1
        view.btSelectedIndex = 0
        view.btActionIndex = -1
        view.winSelectedIndex = 0
        view.expandedBtAddr = ""
        view.expandedWifiName = ""
        view.btErrorAddr = ""
    }

    function ensureVisible(flick, item): void {
        if (!flick || !item || flick.height <= 0)
            return
        const p = item.mapToItem(flick.contentItem, 0, 0)
        const top = p.y
        const bottom = top + item.height
        const margin = 6
        if (top - margin < flick.contentY)
            flick.contentY = Math.max(0, top - margin)
        else if (bottom + margin > flick.contentY + flick.height)
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), bottom + margin - flick.height)
    }

    function openSelectedPopout(): void {
        if (view.selectedIndex === 0)
            view.page = "wifi"
        else if (view.selectedIndex === 1)
            view.page = "bluetooth"
        else if (view.selectedIndex === 3 && !view.recordingActive)
            view.page = "record"
    }

    function goBack(): void {
        if (view.page === "wifi" && view.expandedWifiName !== "") {
            view.expandedWifiName = ""
            view.wifiActionIndex = -1
            return
        }
        if (view.page === "bluetooth" && view.expandedBtAddr !== "") {
            view.expandedBtAddr = ""
            view.btActionIndex = -1
            return
        }
        if (view.page === "recordWindow") {
            view.page = "recordSource"
            view.forceActiveFocus()
        } else if (view.page === "recordSource") {
            view.page = "record"
            view.forceActiveFocus()
        } else if (view.page !== "main") {
            view.page = "main"
            view.forceActiveFocus()
        } else {
            view.requestClose()
        }
    }

    function triggerWifiSelected(): void {
        const list = view.wifiNavItems
        if (!Networking.wifiEnabled || list.length === 0)
            return
        const idx = Math.max(0, Math.min(list.length - 1, view.wifiSelectedIndex))
        const n = list[idx]
        if (!n)
            return
        const isSaved = idx < view.savedWifiNetworks.length
        if (isSaved && view.expandedWifiName === String(n.name ?? "") && view.wifiActionIndex >= 0) {
            if (view.wifiActionIndex === 0) {
                view.expandedWifiName = ""
                view.wifiActionIndex = -1
                if (n.connected) view.beginWifiAction(n, "disconnect")
                else view.beginWifiAction(n, "connect")
            } else if (view.wifiActionIndex === 1) {
                view.wifiActionIndex = -1
                view.forgetWifiNetwork(String(n.name ?? ""))
            } else if (view.wifiActionIndex === 2) {
                view.toggleWifiAutoConnect(String(n.name ?? ""))
            }
            return
        }
        if (isSaved) {
            view.expandedWifiName = ""
            view.wifiActionIndex = -1
            if (n.connected) view.beginWifiAction(n, "disconnect")
            else view.beginWifiAction(n, "connect")
        } else {
            if (n.security === WifiSecurityType.Open)
                view.beginWifiAction(n, "connect")
            else
                view.requestWifiPassword(n)
        }
    }

    function triggerBtSelected(): void {
        const list = view.btNavItems
        if (!(view.btAdapter?.enabled ?? false) || list.length === 0)
            return
        const idx = Math.max(0, Math.min(list.length - 1, view.btSelectedIndex))
        const d = list[idx]
        if (!d)
            return
        const isPaired = idx < view.btPairedDevices.length
        if (isPaired && view.expandedBtAddr === String(d.address ?? "") && view.btActionIndex >= 0) {
            if (view.btActionIndex === 0) {
                view.expandedBtAddr = ""
                view.btActionIndex = -1
                if (d.connected) view.disconnectBtDevice(d)
                else view.connectBtDevice(d)
            } else if (view.btActionIndex === 1) {
                view.btActionIndex = -1
                view.forgetBtDevice(d)
            } else if (view.btActionIndex === 2) {
                d.trusted = !d.trusted
            }
            return
        }
        if (isPaired) {
            view.expandedBtAddr = ""
            view.btActionIndex = -1
            if (d.connected) view.disconnectBtDevice(d)
            else view.connectBtDevice(d)
        } else {
            if (d.pairing) d.cancelPair()
            else view.pairBtDevice(d)
        }
    }

    function triggerRecControl(): void {
        if (view.recControlIndex === 0) {
            if (!view.recordingActive)
                view.setRecordAudio(view.recordDesktopAudio, !view.recordMicAudio)
        } else if (view.recControlIndex === 1) {
            if (!view.recordingActive)
                view.setRecordAudio(!view.recordDesktopAudio, view.recordMicAudio)
        } else {
            if (view.recordingActive) {
                view.stopRecording()
            } else {
                view.recSourceIndex = 0
                view.page = "recordSource"
            }
        }
    }

    function triggerWindowSelected(): void {
        if (view.openWindows.length === 0)
            return
        const idx = Math.max(0, Math.min(view.openWindows.length - 1, view.winSelectedIndex))
        const w = view.openWindows[idx]
        if (w)
            view.startRecording(view.recordDesktopAudio, view.recordMicAudio, "window", w.address)
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    onActiveChanged: {
        view.syncWifiScan()
        view.syncBtDiscovery()
        if (view.active)
            view.refreshWifiAutoConnect()
    }

    onPageChanged: {
        view.syncWifiScan()
        view.syncBtDiscovery()
        if (view.page === "wifi") {
            view.wifiSelectedIndex = 0
            view.wifiActionIndex = -1
            view.refreshWifiAutoConnect()
        } else {
            view.expandedWifiName = ""
            view.wifiActionIndex = -1
        }
        if (view.page === "bluetooth") {
            view.btSelectedIndex = 0
            view.btActionIndex = -1
        } else {
            view.expandedBtAddr = ""
            view.btActionIndex = -1
            view.btErrorAddr = ""
        }
        if (view.page === "record")
            view.recControlIndex = 2
        if (view.page === "recordWindow") {
            view.winSelectedIndex = 0
            view.refreshOpenWindows()
        }
    }

    function handleReturn(): void {
        if (view.page === "main")
            view.triggerTile(view.selectedIndex)
        else if (view.page === "wifi")
            view.triggerWifiSelected()
        else if (view.page === "bluetooth")
            view.triggerBtSelected()
        else if (view.page === "record")
            view.triggerRecControl()
        else if (view.page === "recordSource")
            view.triggerRecordSource(view.recSourceIndex)
        else if (view.page === "recordWindow")
            view.triggerWindowSelected()
    }

    function handleUp(): void {
        if (view.page === "wifi") {
            const count = view.wifiNavItems.length
            if (count > 0) {
                view.expandedWifiName = ""
                view.wifiActionIndex = -1
                view.wifiSelectedIndex = (Math.max(0, Math.min(count - 1, view.wifiSelectedIndex)) - 1 + count) % count
            }
        } else if (view.page === "bluetooth") {
            const count = view.btNavItems.length
            if (count > 0) {
                view.expandedBtAddr = ""
                view.btActionIndex = -1
                view.btSelectedIndex = (Math.max(0, Math.min(count - 1, view.btSelectedIndex)) - 1 + count) % count
            }
        } else if (view.page === "recordWindow") {
            const count = view.openWindows.length
            if (count > 0)
                view.winSelectedIndex = (Math.max(0, Math.min(count - 1, view.winSelectedIndex)) - 1 + count) % count
        } else if (view.page === "record" || view.page === "recordSource") {
            view.goBack()
        }
    }

    function handleDown(): void {
        if (view.page === "main") {
            view.openSelectedPopout()
        } else if (view.page === "wifi") {
            const count = view.wifiNavItems.length
            if (count > 0) {
                view.expandedWifiName = ""
                view.wifiActionIndex = -1
                view.wifiSelectedIndex = (Math.max(0, Math.min(count - 1, view.wifiSelectedIndex)) + 1) % count
            }
        } else if (view.page === "bluetooth") {
            const count = view.btNavItems.length
            if (count > 0) {
                view.expandedBtAddr = ""
                view.btActionIndex = -1
                view.btSelectedIndex = (Math.max(0, Math.min(count - 1, view.btSelectedIndex)) + 1) % count
            }
        } else if (view.page === "recordWindow") {
            const count = view.openWindows.length
            if (count > 0)
                view.winSelectedIndex = (Math.max(0, Math.min(count - 1, view.winSelectedIndex)) + 1) % count
        } else if (view.page === "record" && view.recControlIndex === 2 && !view.recordingActive) {
            view.recSourceIndex = 0
            view.page = "recordSource"
        } else if (view.page === "recordSource" && view.recSourceIndex === 2) {
            view.triggerRecordSource(2)
        }
    }

    function handleLeft(): void {
        if (view.page === "main") {
            view.moveSelection(-1)
        } else if (view.page === "record") {
            view.recControlIndex = (view.recControlIndex + 2) % 3
        } else if (view.page === "recordSource") {
            view.recSourceIndex = (view.recSourceIndex + 2) % 3
        } else if (view.page === "wifi") {
            if (view.expandedWifiName !== "") {
                if (view.wifiActionIndex > 0)
                    view.wifiActionIndex--
                else {
                    view.expandedWifiName = ""
                    view.wifiActionIndex = -1
                }
            } else {
                view.goBack()
            }
        } else if (view.page === "bluetooth") {
            if (view.expandedBtAddr !== "") {
                if (view.btActionIndex > 0)
                    view.btActionIndex--
                else {
                    view.expandedBtAddr = ""
                    view.btActionIndex = -1
                }
            } else {
                view.goBack()
            }
        } else if (view.page === "recordWindow") {
            view.goBack()
        }
    }

    function handleRight(): void {
        if (view.page === "main") {
            view.moveSelection(1)
        } else if (view.page === "record") {
            view.recControlIndex = (view.recControlIndex + 1) % 3
        } else if (view.page === "recordSource") {
            view.recSourceIndex = (view.recSourceIndex + 1) % 3
        } else if (view.page === "wifi") {
            if (!Networking.wifiEnabled || view.savedWifiNetworks.length === 0)
                return
            const idx = Math.max(0, Math.min(view.wifiNavItems.length - 1, view.wifiSelectedIndex))
            if (idx >= view.savedWifiNetworks.length)
                return
            const n = view.savedWifiNetworks[idx]
            const name = String(n.name ?? "")
            if (view.expandedWifiName !== name) {
                view.expandedWifiName = name
                view.wifiActionIndex = 0
            } else {
                view.wifiActionIndex = (view.wifiActionIndex + 1) % 3
            }
        } else if (view.page === "bluetooth") {
            if (!(view.btAdapter?.enabled ?? false) || view.btPairedDevices.length === 0)
                return
            const idx = Math.max(0, Math.min(view.btNavItems.length - 1, view.btSelectedIndex))
            if (idx >= view.btPairedDevices.length)
                return
            const d = view.btPairedDevices[idx]
            const addr = String(d.address ?? "")
            if (view.expandedBtAddr !== addr) {
                view.expandedBtAddr = addr
                view.btActionIndex = 0
            } else {
                view.btActionIndex = (view.btActionIndex + 1) % 3
            }
        }
    }

    Keys.onLeftPressed: view.handleLeft()
    Keys.onRightPressed: view.handleRight()
    Keys.onUpPressed: view.handleUp()
    Keys.onDownPressed: view.handleDown()
    Keys.onReturnPressed: view.handleReturn()
    Keys.onEnterPressed: view.handleReturn()
    Keys.onSpacePressed: view.handleReturn()
    Keys.onEscapePressed: view.goBack()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Backspace) {
            view.goBack()
            event.accepted = true
        } else if (event.key === Qt.Key_H) {
            view.handleLeft()
            event.accepted = true
        } else if (event.key === Qt.Key_L) {
            view.handleRight()
            event.accepted = true
        } else if (event.key === Qt.Key_J) {
            view.handleDown()
            event.accepted = true
        } else if (event.key === Qt.Key_K) {
            view.handleUp()
            event.accepted = true
        } else if (event.key === Qt.Key_Tab) {
            view.handleRight()
            event.accepted = true
        } else if (event.key === Qt.Key_R) {
            if (view.page === "wifi") { view.requestWifiScan(); event.accepted = true }
            else if (view.page === "bluetooth") { view.syncBtDiscovery(); event.accepted = true }
            else if (view.page === "recordWindow") { view.refreshOpenWindows(); event.accepted = true }
        } else if (view.page === "recordSource" && event.key >= Qt.Key_1 && event.key <= Qt.Key_3) {
            view.triggerRecordSource(event.key - Qt.Key_1)
            event.accepted = true
        } else if (view.page === "main" && event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
            view.triggerTile(event.key - Qt.Key_1)
            event.accepted = true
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

                // Caffeine toggle (blocks idle / auto-lock & shows steaming cup on pill)
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: view.caffeineEnabled
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, caffBtnHover.hovered ? 0.28 : 0.18)
                           : (caffBtnHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55))
                    border.width: 1
                    border.color: view.caffeineEnabled
                                  ? Colors.primary
                                  : (caffBtnHover.hovered ? Colors.primary : Colors.border)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    HoverHandler { id: caffBtnHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.toggleCaffeine()
                    }
                    CaffeineIcon {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        active: view.caffeineEnabled
                        animateSteam: view.active
                        iconSize: 15
                        color: view.caffeineEnabled ? Colors.primary : (caffBtnHover.hovered ? Colors.primary : Colors.secondary)
                    }
                }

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
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 66

            readonly property real tileGap: 8
            readonly property real tileW: (width - tileGap * 4) / 5
            readonly property real tileH: 66
            function indexAtX(px: real): int {
                return Math.max(0, Math.min(4, Math.floor(px / (tileTrack.tileW + tileTrack.tileGap))))
            }

            // Track-level hover handler ensures leaving/re-entering the panel (or
            // crossing gaps and arrow buttons) always snaps selection back to the cursor.
            HoverHandler {
                id: tileTrackHover
                enabled: view.active && view.page === "main"
                onHoveredChanged: {
                    if (hovered) {
                        const idx = tileTrack.indexAtX(point.position.x)
                        if (view.selectedIndex !== idx)
                            view.selectedIndex = idx
                    }
                }
                onPointChanged: {
                    if (hovered) {
                        const idx = tileTrack.indexAtX(point.position.x)
                        if (view.selectedIndex !== idx)
                            view.selectedIndex = idx
                    }
                }
            }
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

                Behavior on x { enabled: view.active && view.page === "main"; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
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

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.selectedIndex = 0
                        onPositionChanged: {
                            if (view.selectedIndex !== 0)
                                view.selectedIndex = 0
                        }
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

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.selectedIndex = 1
                        onPositionChanged: {
                            if (view.selectedIndex !== 1)
                                view.selectedIndex = 1
                        }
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

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.selectedIndex = 2
                        onPositionChanged: {
                            if (view.selectedIndex !== 2)
                                view.selectedIndex = 2
                        }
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

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.selectedIndex = 3
                        onPositionChanged: {
                            if (view.selectedIndex !== 3)
                                view.selectedIndex = 3
                        }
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
                                visible: recordTile.isOn
                                text: view.formatDuration(view.recordElapsedSec)
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: recordTile.accent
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

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.selectedIndex = 4
                        onPositionChanged: {
                            if (view.selectedIndex !== 4)
                                view.selectedIndex = 4
                        }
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
                        required property int index
                        required property var modelData
                        readonly property string netName: String(savedNetRow.modelData.name ?? "")
                        readonly property bool isConnected: savedNetRow.modelData.connected
                        readonly property bool isAuto: view.isWifiAutoConnect(savedNetRow.netName)
                        readonly property bool isExpanded: view.expandedWifiName === savedNetRow.netName
                        readonly property bool isKbSelected: view.active && view.page === "wifi" && view.wifiSelectedIndex === savedNetRow.index
                        readonly property bool isConnecting: savedNetRow.modelData.state === ConnectionState.Connecting
                            || (savedNetRow.modelData.stateChanging && !savedNetRow.isConnected)
                            || (view.pendingAction === "connect" && view.pendingNetName === savedNetRow.netName && !savedNetRow.isConnected)
                        readonly property bool isDisconnecting: savedNetRow.modelData.state === ConnectionState.Disconnecting
                            || (savedNetRow.modelData.stateChanging && savedNetRow.isConnected)
                            || (view.pendingAction === "disconnect" && view.pendingNetName === savedNetRow.netName && savedNetRow.isConnected)
                        readonly property bool isBusy: savedNetRow.isConnecting || savedNetRow.isDisconnecting

                        onIsKbSelectedChanged: {
                            if (isKbSelected)
                                Qt.callLater(() => view.ensureVisible(wifiScroll, savedNetRow))
                        }

                        width: wifiContentCol.width
                        height: savedNetRow.isExpanded ? 74 : 42
                        radius: 12
                        clip: true
                        color: savedNetRow.isConnected
                               ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, savedNetRow.isKbSelected ? 0.20 : 0.14)
                               : (savedNetRow.isConnecting
                                   ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                                   : ((savedNetHover.hovered || savedNetRow.isExpanded || savedNetRow.isKbSelected) ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45)))
                        border.width: 1
                        border.color: (savedNetRow.isConnected || savedNetRow.isConnecting || savedNetRow.isExpanded || savedNetRow.isKbSelected)
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, (savedNetRow.isKbSelected || savedNetRow.isExpanded) ? 0.72 : (savedNetRow.isConnected ? 0.45 : 0.35))
                                      : Colors.border
                        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        Item {
                            id: savedNetHeader
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 42

                            HoverHandler { id: savedNetHover }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        view.expandedWifiName = savedNetRow.isExpanded ? "" : savedNetRow.netName
                                    } else {
                                        const n = savedNetRow.modelData
                                        view.expandedWifiName = ""
                                        if (n.connected)
                                            view.beginWifiAction(n, "disconnect")
                                        else
                                            view.beginWifiAction(n, "connect")
                                    }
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
                                text: savedNetRow.netName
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
                                    visible: !savedNetRow.isAuto && !savedNetRow.isBusy
                                    text: "\ue629"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 13
                                    color: "#fab387"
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

                        // Expanded action bar: compact icon pills
                        Row {
                            anchors.top: savedNetHeader.bottom
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            height: 26
                            spacing: 6
                            visible: savedNetRow.isExpanded

                            Rectangle {
                                width: 42
                                height: 26
                                radius: 9
                                readonly property bool kbFocus: savedNetRow.isExpanded && view.wifiActionIndex === 0
                                color: (wifiConnHover.hovered || kbFocus)
                                    ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.26)
                                    : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.55)
                                border.width: kbFocus ? 1 : 0
                                border.color: Colors.primary
                                HoverHandler { id: wifiConnHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const n = savedNetRow.modelData
                                        view.expandedWifiName = ""
                                        view.wifiActionIndex = -1
                                        if (n.connected)
                                            view.beginWifiAction(n, "disconnect")
                                        else
                                            view.beginWifiAction(n, "connect")
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: savedNetRow.isConnected ? "\ue16f" : "\ue157"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 16
                                    color: Colors.primary
                                }
                            }

                            Rectangle {
                                width: 42
                                height: 26
                                radius: 9
                                readonly property bool kbFocus: savedNetRow.isExpanded && view.wifiActionIndex === 1
                                color: (wifiForgetHover.hovered || kbFocus)
                                    ? Qt.rgba(0.953, 0.545, 0.659, 0.26)
                                    : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.55)
                                border.width: kbFocus ? 1 : 0
                                border.color: "#f38ba8"
                                HoverHandler { id: wifiForgetHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        view.wifiActionIndex = -1
                                        view.forgetWifiNetwork(savedNetRow.netName)
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "\ue872"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 16
                                    color: "#f38ba8"
                                }
                            }

                            Rectangle {
                                width: 42
                                height: 26
                                radius: 9
                                readonly property bool kbFocus: savedNetRow.isExpanded && view.wifiActionIndex === 2
                                color: !savedNetRow.isAuto
                                    ? Qt.rgba(0.980, 0.702, 0.529, (wifiAutoHover.hovered || kbFocus) ? 0.30 : 0.18)
                                    : ((wifiAutoHover.hovered || kbFocus)
                                        ? Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.22)
                                        : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.55))
                                border.width: kbFocus ? 1 : 0
                                border.color: !savedNetRow.isAuto ? "#fab387" : Colors.secondary
                                HoverHandler { id: wifiAutoHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.toggleWifiAutoConnect(savedNetRow.netName)
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: savedNetRow.isAuto ? "\ue629" : "\ue627"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 16
                                    color: !savedNetRow.isAuto ? "#fab387" : Colors.secondary
                                }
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
                        required property int index
                        required property var modelData
                        readonly property int navIdx: view.savedWifiNetworks.length + availNetRow.index
                        readonly property bool isKbSelected: view.active && view.page === "wifi" && view.wifiSelectedIndex === availNetRow.navIdx
                        readonly property bool isConnecting: availNetRow.modelData.state === ConnectionState.Connecting
                            || (availNetRow.modelData.stateChanging && !availNetRow.modelData.connected)
                            || (view.pendingAction === "connect" && view.pendingNetName === availNetRow.modelData.name && !availNetRow.modelData.connected)

                        onIsKbSelectedChanged: {
                            if (isKbSelected)
                                Qt.callLater(() => view.ensureVisible(wifiScroll, availNetRow))
                        }

                        width: wifiContentCol.width
                        height: 42
                        radius: 12
                        color: availNetRow.isConnecting
                               ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                               : ((availNetHover.hovered || availNetRow.isKbSelected) ? Colors.surfaceAlt : "transparent")
                        border.width: 1
                        border.color: (availNetRow.isConnecting || availNetRow.isKbSelected)
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, availNetRow.isKbSelected ? 0.72 : 0.35)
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
                        required property int index
                        required property var modelData
                        readonly property string devAddr: String(pairedRow.modelData.address ?? "")
                        readonly property bool isConnected: pairedRow.modelData.connected
                        readonly property bool isAuto: pairedRow.modelData.trusted
                        readonly property bool isExpanded: view.expandedBtAddr === pairedRow.devAddr
                        readonly property bool isKbSelected: view.active && view.page === "bluetooth" && view.btSelectedIndex === pairedRow.index
                        readonly property bool isConnecting: pairedRow.modelData.state === BluetoothDeviceState.Connecting
                            || ((view.pendingBtAction === "connect" || view.pendingBtAction === "pair") && view.pendingBtAddr === pairedRow.devAddr)
                        readonly property bool isDisconnecting: pairedRow.modelData.state === BluetoothDeviceState.Disconnecting
                            || (view.pendingBtAction === "disconnect" && view.pendingBtAddr === pairedRow.devAddr)
                        readonly property bool isError: view.btErrorAddr === pairedRow.devAddr && !pairedRow.isBusy && !pairedRow.isConnected
                        readonly property bool isBusy: pairedRow.isConnecting || pairedRow.isDisconnecting

                        onIsKbSelectedChanged: {
                            if (isKbSelected)
                                Qt.callLater(() => view.ensureVisible(btScroll, pairedRow))
                        }

                        width: btContentCol.width
                        height: pairedRow.isExpanded ? 74 : 42
                        radius: 12
                        clip: true
                        color: pairedRow.isConnected
                               ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, pairedRow.isKbSelected ? 0.20 : 0.14)
                               : (pairedRow.isConnecting
                                   ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.10)
                                   : ((pairedHover.hovered || pairedRow.isExpanded || pairedRow.isKbSelected) ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45)))
                        border.width: 1
                        border.color: (pairedRow.isConnected || pairedRow.isConnecting || pairedRow.isExpanded || pairedRow.isKbSelected)
                                      ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, (pairedRow.isKbSelected || pairedRow.isExpanded) ? 0.72 : (pairedRow.isConnected ? 0.45 : 0.35))
                                      : Colors.border
                        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        Item {
                            id: pairedHeader
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 42

                            HoverHandler { id: pairedHover }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        view.expandedBtAddr = pairedRow.isExpanded ? "" : pairedRow.devAddr
                                    } else {
                                        const d = pairedRow.modelData
                                        view.expandedBtAddr = ""
                                        if (d.connected)
                                            view.disconnectBtDevice(d)
                                        else
                                            view.connectBtDevice(d)
                                    }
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
                                    visible: !pairedRow.isAuto && !pairedRow.isBusy
                                    text: "\ue629"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 13
                                    color: "#fab387"
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: {
                                        const d = pairedRow.modelData
                                        if (pairedRow.isDisconnecting)
                                            return "Disconnecting..."
                                        if (pairedRow.isConnecting)
                                            return "Connecting..."
                                        if (pairedRow.isError)
                                            return "Failed"
                                        if (d.connected && d.batteryAvailable) {
                                            const b = d.battery > 1 ? Math.round(d.battery) : Math.round(d.battery * 100)
                                            return "Connected · " + b + "%"
                                        }
                                        if (d.connected)
                                            return "Connected"
                                        return "Saved"
                                    }
                                    font.family: "Rubik"
                                    font.pixelSize: 11
                                    color: pairedRow.isError
                                           ? "#f38ba8"
                                           : ((pairedRow.isConnected || pairedRow.isConnecting) ? Colors.primary : Colors.textMuted)
                                }
                            }
                        }

                        // Expanded action bar: compact icon pills
                        Row {
                            anchors.top: pairedHeader.bottom
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            height: 26
                            spacing: 6
                            visible: pairedRow.isExpanded

                            Rectangle {
                                width: 42
                                height: 26
                                radius: 9
                                readonly property bool kbFocus: pairedRow.isExpanded && view.btActionIndex === 0
                                color: (btConnHover.hovered || kbFocus)
                                    ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.26)
                                    : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.55)
                                border.width: kbFocus ? 1 : 0
                                border.color: Colors.primary
                                HoverHandler { id: btConnHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const d = pairedRow.modelData
                                        view.expandedBtAddr = ""
                                        view.btActionIndex = -1
                                        if (d.connected)
                                            view.disconnectBtDevice(d)
                                        else
                                            view.connectBtDevice(d)
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: pairedRow.isConnected ? "\ue16f" : "\ue157"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 16
                                    color: Colors.primary
                                }
                            }

                            Rectangle {
                                width: 42
                                height: 26
                                radius: 9
                                readonly property bool kbFocus: pairedRow.isExpanded && view.btActionIndex === 1
                                color: (btForgetHover.hovered || kbFocus)
                                    ? Qt.rgba(0.953, 0.545, 0.659, 0.26)
                                    : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.55)
                                border.width: kbFocus ? 1 : 0
                                border.color: "#f38ba8"
                                HoverHandler { id: btForgetHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        view.btActionIndex = -1
                                        view.forgetBtDevice(pairedRow.modelData)
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "\ue872"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 16
                                    color: "#f38ba8"
                                }
                            }

                            Rectangle {
                                width: 42
                                height: 26
                                radius: 9
                                readonly property bool kbFocus: pairedRow.isExpanded && view.btActionIndex === 2
                                color: !pairedRow.isAuto
                                    ? Qt.rgba(0.980, 0.702, 0.529, (btAutoHover.hovered || kbFocus) ? 0.30 : 0.18)
                                    : ((btAutoHover.hovered || kbFocus)
                                        ? Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.22)
                                        : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.55))
                                border.width: kbFocus ? 1 : 0
                                border.color: !pairedRow.isAuto ? "#fab387" : Colors.secondary
                                HoverHandler { id: btAutoHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        pairedRow.modelData.trusted = !pairedRow.modelData.trusted
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: pairedRow.isAuto ? "\ue629" : "\ue627"
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 16
                                    color: !pairedRow.isAuto ? "#fab387" : Colors.secondary
                                }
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
                        required property int index
                        required property var modelData
                        readonly property string devAddr: String(scanRow.modelData.address ?? "")
                        readonly property int navIdx: view.btPairedDevices.length + scanRow.index
                        readonly property bool isPairing: scanRow.modelData.pairing
                            || ((view.pendingBtAction === "pair" || view.pendingBtAction === "connect") && view.pendingBtAddr === scanRow.devAddr)
                        readonly property bool isError: view.btErrorAddr === scanRow.devAddr && !scanRow.isPairing
                        readonly property bool isKbSelected: view.active && view.page === "bluetooth" && view.btSelectedIndex === scanRow.navIdx

                        onIsKbSelectedChanged: {
                            if (isKbSelected)
                                Qt.callLater(() => view.ensureVisible(btScroll, scanRow))
                        }

                        width: btContentCol.width
                        height: 42
                        radius: 12
                        color: (scanHover.hovered || scanRow.isKbSelected) ? Colors.surfaceAlt : "transparent"
                        border.width: 1
                        border.color: scanRow.isError
                                      ? "#f38ba8"
                                      : (scanRow.isKbSelected
                                          ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.72)
                                          : (scanHover.hovered ? Colors.border : Qt.rgba(Colors.border.r, Colors.border.g, Colors.border.b, 0.4)))
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        HoverHandler { id: scanHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const d = scanRow.modelData
                                if (scanRow.isPairing) {
                                    if (d.pairing)
                                        d.cancelPair()
                                    if (btActionProc.running && view.pendingBtAddr === scanRow.devAddr) {
                                        view.pendingBtAddr = ""
                                        view.pendingBtAction = ""
                                        view.pendingBtPairAddr = ""
                                        view.btActionKind = ""
                                        btPendingTimer.stop()
                                        btWaitStopTimer.stop()
                                        btActionProc.running = false
                                        view.syncBtDiscovery()
                                    }
                                } else {
                                    view.pairBtDevice(d)
                                }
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
                            color: (scanRow.isPairing || scanHover.hovered) ? Colors.primary : Colors.textMuted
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
                            color: scanRow.isError
                                   ? Qt.rgba(0.953, 0.545, 0.659, 0.18)
                                   : (scanRow.isPairing
                                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                                       : Colors.surfaceAlt)
                            border.width: 1
                            border.color: scanRow.isError
                                          ? "#f38ba8"
                                          : ((scanRow.isPairing || scanHover.hovered) ? Colors.primary : Colors.border)

                            Text {
                                id: scanPairLabel
                                anchors.centerIn: parent
                                text: scanRow.isPairing ? "Pairing..." : (scanRow.isError ? "Retry" : "Pair")
                                font.family: "Rubik"
                                font.weight: Font.Medium
                                font.pixelSize: 10
                                color: scanRow.isError
                                       ? "#f38ba8"
                                       : ((scanRow.isPairing || scanHover.hovered) ? Colors.primary : Colors.secondary)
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
        width: view.subW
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

        Row {
            id: recControlsRow
            anchors.top: recHeader.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 42
            spacing: 8

            // Option 1: Microphone (compact icon toggle)
            Item {
                id: micOptTrack
                width: 96
                height: 42

                readonly property real halfW: (width - 4) / 2
                readonly property int choiceIdx: view.recordMicAudio ? 0 : 1
                readonly property bool kbSelected: view.active && view.page === "record" && view.recControlIndex === 0

                Rectangle {
                    anchors.fill: parent
                    radius: 13
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: micOptTrack.kbSelected ? Colors.primary : Colors.border
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                }

                Rectangle {
                    x: micOptTrack.choiceIdx * (micOptTrack.halfW + 4) + 2
                    y: 2
                    width: micOptTrack.halfW - 2
                    height: 38
                    radius: 11
                    color: view.recordMicAudio
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                           : Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.14)
                    border.width: 1
                    border.color: view.recordMicAudio ? Colors.primary : Colors.secondary
                    Behavior on x { enabled: view.active && view.page === "record"; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on border.color { ColorAnimation { duration: 160 } }
                }

                Row {
                    anchors.fill: parent
                    spacing: 4

                    Repeater {
                        model: [
                            { withAudio: true,  icon: "\ue029" },
                            { withAudio: false, icon: "\ue02b" }
                        ]

                        delegate: Item {
                            id: micOptItem
                            required property var modelData
                            readonly property bool activeChoice: view.recordMicAudio === modelData.withAudio
                            width: micOptTrack.halfW
                            height: 42

                            HoverHandler { id: micOptHover }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !view.recordingActive
                                cursorShape: view.recordingActive ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                                onEntered: view.recControlIndex = 0
                                onClicked: view.setRecordAudio(view.recordDesktopAudio, micOptItem.modelData.withAudio)
                            }

                            Text {
                                anchors.centerIn: parent
                                scale: micOptItem.activeChoice ? 1.06 : (micOptHover.hovered && !view.recordingActive ? 1.05 : 1.0)
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                text: micOptItem.modelData.icon
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 19
                                font.variableAxes: ({ "FILL": micOptItem.activeChoice ? 1 : 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                                color: micOptItem.activeChoice
                                       ? (micOptItem.modelData.withAudio ? Colors.primary : Colors.secondary)
                                       : Colors.textMuted
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }
                        }
                    }
                }
            }

            // Option 2: Desktop Audio (compact icon toggle)
            Item {
                id: sysOptTrack
                width: 96
                height: 42

                readonly property real halfW: (width - 4) / 2
                readonly property int choiceIdx: view.recordDesktopAudio ? 0 : 1
                readonly property bool kbSelected: view.active && view.page === "record" && view.recControlIndex === 1

                Rectangle {
                    anchors.fill: parent
                    radius: 13
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: sysOptTrack.kbSelected ? Colors.primary : Colors.border
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                }

                Rectangle {
                    x: sysOptTrack.choiceIdx * (sysOptTrack.halfW + 4) + 2
                    y: 2
                    width: sysOptTrack.halfW - 2
                    height: 38
                    radius: 11
                    color: view.recordDesktopAudio
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                           : Qt.rgba(Colors.secondary.r, Colors.secondary.g, Colors.secondary.b, 0.14)
                    border.width: 1
                    border.color: view.recordDesktopAudio ? Colors.primary : Colors.secondary
                    Behavior on x { enabled: view.active && view.page === "record"; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on border.color { ColorAnimation { duration: 160 } }
                }

                Row {
                    anchors.fill: parent
                    spacing: 4

                    Repeater {
                        model: [
                            { withAudio: true,  icon: "\ue050" },
                            { withAudio: false, icon: "\ue04f" }
                        ]

                        delegate: Item {
                            id: sysOptItem
                            required property var modelData
                            readonly property bool activeChoice: view.recordDesktopAudio === modelData.withAudio
                            width: sysOptTrack.halfW
                            height: 42

                            HoverHandler { id: sysOptHover }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !view.recordingActive
                                cursorShape: view.recordingActive ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                                onEntered: view.recControlIndex = 1
                                onClicked: view.setRecordAudio(sysOptItem.modelData.withAudio, view.recordMicAudio)
                            }

                            Text {
                                anchors.centerIn: parent
                                scale: sysOptItem.activeChoice ? 1.06 : (sysOptHover.hovered && !view.recordingActive ? 1.05 : 1.0)
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                text: sysOptItem.modelData.icon
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 19
                                font.variableAxes: ({ "FILL": sysOptItem.activeChoice ? 1 : 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                                color: sysOptItem.activeChoice
                                       ? (sysOptItem.modelData.withAudio ? Colors.primary : Colors.secondary)
                                       : Colors.textMuted
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }
                        }
                    }
                }
            }

            // Start / Stop Recording Action Button
            Rectangle {
                id: recActionBtn
                width: recControlsRow.width - 96 * 2 - 16
                height: 42
                radius: 13
                readonly property color btnAccent: view.recordingActive ? "#f38ba8" : Colors.primary
                readonly property bool kbSelected: view.active && view.page === "record" && view.recControlIndex === 2
                color: Qt.rgba(btnAccent.r, btnAccent.g, btnAccent.b, (recActionHover.hovered || kbSelected) ? 0.28 : 0.16)
                border.width: kbSelected ? 1.5 : 1
                border.color: btnAccent
                scale: recActionMouse.pressed ? 0.98 : ((recActionHover.hovered || kbSelected) ? 1.02 : 1.0)
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                HoverHandler { id: recActionHover }
                MouseArea {
                    id: recActionMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onEntered: view.recControlIndex = 2
                    onClicked: {
                        if (view.recordingActive) {
                            view.stopRecording()
                        } else {
                            view.recSourceIndex = 0
                            view.page = "recordSource"
                        }
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.recordingActive ? "\ue047" : "\ue837"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 18
                        font.variableAxes: ({ "FILL": 1, "GRAD": 0, "opsz": 24, "wght": 600 })
                        color: view.recordingActive ? "#f38ba8" : Colors.primary
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.recordingActive ? view.formatDuration(view.recordElapsedSec) : "Start"
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 13
                        color: view.recordingActive ? "#f38ba8" : Colors.text
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !view.recordingActive
                        spacing: 3

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.recordDesktopAudio ? "\ue050" : "\ue04f"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            font.variableAxes: ({ "FILL": view.recordDesktopAudio ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                            color: view.recordDesktopAudio ? Colors.primary : Colors.textMuted
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.recordMicAudio ? "\ue029" : "\ue02b"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            font.variableAxes: ({ "FILL": view.recordMicAudio ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                            color: view.recordMicAudio ? Colors.primary : Colors.textMuted
                        }
                    }
                }
            }
        }
    }

    // Sub-page: Choose Recording Source (Full Screen / Particular Area / Particular Window)
    Item {
        id: recSourcePage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.subW
        opacity: view.page === "recordSource" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "recordSource" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: view.page === "recordSource" ? 220 : 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

        Item {
            id: recSrcHeader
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
                    color: recSrcBackHover.hovered ? Colors.surfaceAlt : "transparent"
                    HoverHandler { id: recSrcBackHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.page = "record"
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
                    text: "Record Source"
                    font.family: "Gabarito"
                    font.weight: Font.ExtraBold
                    font.pixelSize: 16
                    color: Colors.secondary
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: recSrcBadge.implicitWidth + 14
                height: 22
                radius: 11
                color: Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.75)
                border.width: 1
                border.color: Colors.border

                Row {
                    id: recSrcBadge
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.recordDesktopAudio ? "\ue050" : "\ue04f"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 14
                        font.variableAxes: ({ "FILL": view.recordDesktopAudio ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                        color: view.recordDesktopAudio ? Colors.primary : Colors.textMuted
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.recordMicAudio ? "\ue029" : "\ue02b"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 14
                        font.variableAxes: ({ "FILL": view.recordMicAudio ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                        color: view.recordMicAudio ? Colors.primary : Colors.textMuted
                    }
                }
            }
        }

        Item {
            id: recSrcTrack
            anchors.top: recSrcHeader.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 64

            readonly property real tileGap: 8
            readonly property real tileW: (width - tileGap * 2) / 3
            function indexAtX(px: real): int {
                return Math.max(0, Math.min(2, Math.floor(px / (recSrcTrack.tileW + recSrcTrack.tileGap))))
            }

            HoverHandler {
                id: recSrcTrackHover
                enabled: view.active && view.page === "recordSource"
                onHoveredChanged: {
                    if (hovered) {
                        const idx = recSrcTrack.indexAtX(point.position.x)
                        if (view.recSourceIndex !== idx)
                            view.recSourceIndex = idx
                    }
                }
                onPointChanged: {
                    if (hovered) {
                        const idx = recSrcTrack.indexAtX(point.position.x)
                        if (view.recSourceIndex !== idx)
                            view.recSourceIndex = idx
                    }
                }
            }
            readonly property color selAccent: view.recSourceIndex === 0 ? Colors.primary : (view.recSourceIndex === 1 ? "#a6e3a1" : "#cba6f7")

            Row {
                anchors.fill: parent
                spacing: recSrcTrack.tileGap

                Repeater {
                    model: 3
                    delegate: Rectangle {
                        width: recSrcTrack.tileW
                        height: 64
                        radius: 14
                        color: Colors.surfaceAlt
                        border.width: 1
                        border.color: Colors.border
                    }
                }
            }

            Rectangle {
                x: view.recSourceIndex * (recSrcTrack.tileW + recSrcTrack.tileGap)
                y: 0
                width: recSrcTrack.tileW
                height: 64
                radius: 14
                color: Qt.rgba(recSrcTrack.selAccent.r, recSrcTrack.selAccent.g, recSrcTrack.selAccent.b, 0.16)
                border.width: 1
                border.color: Qt.rgba(recSrcTrack.selAccent.r, recSrcTrack.selAccent.g, recSrcTrack.selAccent.b, 0.65)
                Behavior on x { enabled: view.active && view.page === "recordSource"; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.fill: parent
                spacing: recSrcTrack.tileGap

                Repeater {
                    model: [
                        { label: "Full Screen", icon: "\ue30c", accent: "#98ccf9" },
                        { label: "Select Area", icon: "\ue3be", accent: "#a6e3a1" },
                        { label: "Window",      icon: "\ue6fa", accent: "#cba6f7" }
                    ]

                    delegate: Item {
                        id: srcTile
                        required property int index
                        required property var modelData
                        readonly property bool selected: view.recSourceIndex === index
                        readonly property color accent: index === 0 ? Colors.primary : modelData.accent
                        width: recSrcTrack.tileW
                        height: 64

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: view.recSourceIndex = srcTile.index
                            onPositionChanged: {
                                if (view.recSourceIndex !== srcTile.index)
                                    view.recSourceIndex = srcTile.index
                            }
                            onClicked: view.triggerRecordSource(srcTile.index)
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            scale: srcTile.selected ? 1.05 : 1.0
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: srcTile.modelData.icon
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 24
                                font.variableAxes: ({ "FILL": srcTile.selected ? 1 : 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                                color: srcTile.selected ? srcTile.accent : Colors.secondary
                                Behavior on color { ColorAnimation { duration: 160 } }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: srcTile.modelData.label
                                font.family: "Rubik"
                                font.weight: srcTile.selected ? Font.Medium : Font.Normal
                                font.pixelSize: 12
                                color: srcTile.selected ? srcTile.accent : Colors.text
                                Behavior on color { ColorAnimation { duration: 160 } }
                            }
                        }
                    }
                }
            }
        }
    }

    // Sub-page: Select a Particular Window to Record
    Item {
        id: recWindowPage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.subW
        opacity: view.page === "recordWindow" ? 1 : 0
        visible: opacity > 0
        scale: view.page === "recordWindow" ? 1.0 : 0.96
        Behavior on opacity { NumberAnimation { duration: view.page === "recordWindow" ? 220 : 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

        Item {
            id: recWinHeader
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
                    color: recWinBackHover.hovered ? Colors.surfaceAlt : "transparent"
                    HoverHandler { id: recWinBackHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.page = "recordSource"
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
                    text: "Select Window"
                    font.family: "Gabarito"
                    font.weight: Font.ExtraBold
                    font.pixelSize: 16
                    color: Colors.secondary
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    color: recWinRefreshHover.hovered ? Colors.surfaceAlt : "transparent"
                    HoverHandler { id: recWinRefreshHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.refreshOpenWindows()
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "\ue5d5"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 16
                        color: recWinRefreshHover.hovered ? Colors.primary : Colors.textMuted
                    }
                }

                Rectangle {
                    width: winCountLbl.implicitWidth + 12
                    height: 22
                    radius: 11
                    color: Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.75)
                    border.width: 1
                    border.color: Colors.border

                    Text {
                        id: winCountLbl
                        anchors.centerIn: parent
                        text: String(view.openWindows.length)
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 10
                        color: Colors.secondary
                    }
                }
            }
        }

        Text {
            visible: view.openWindows.length === 0
            anchors.top: recWinHeader.bottom
            anchors.topMargin: 20
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No open windows found"
            font.family: "Rubik"
            font.pixelSize: 12
            color: Colors.textMuted
        }

        Flickable {
            id: winScroll
            visible: view.openWindows.length > 0
            anchors.top: recWinHeader.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            clip: true
            contentWidth: width
            contentHeight: winListCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: winListCol
                width: winScroll.width
                spacing: 5

                Repeater {
                    model: view.openWindows

                    delegate: Rectangle {
                        id: winRow
                        required property int index
                        required property var modelData
                        readonly property string iconSrc: view.resolveWindowIcon(modelData.appClass)
                        readonly property bool isKbSelected: view.active && view.page === "recordWindow" && view.winSelectedIndex === winRow.index

                        onIsKbSelectedChanged: {
                            if (isKbSelected)
                                Qt.callLater(() => view.ensureVisible(winScroll, winRow))
                        }

                        width: winListCol.width
                        height: 46
                        radius: 12
                        color: (winRowHover.hovered || winRow.isKbSelected)
                               ? Colors.surfaceAlt
                               : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45)
                        border.width: 1
                        border.color: (winRowHover.hovered || winRow.isKbSelected) ? "#cba6f7" : Colors.border
                        Behavior on color { ColorAnimation { duration: 130 } }
                        Behavior on border.color { ColorAnimation { duration: 130 } }

                        HoverHandler { id: winRowHover }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: view.winSelectedIndex = winRow.index
                            onClicked: view.startRecording(view.recordDesktopAudio, view.recordMicAudio, "window", winRow.modelData.address)
                        }

                        Item {
                            id: winIconWrap
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24

                            IconImage {
                                id: winIconImg
                                anchors.fill: parent
                                visible: winRow.iconSrc !== "" && winIconImg.status !== Image.Error
                                asynchronous: true
                                source: winRow.iconSrc
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !winIconImg.visible
                                text: "\ue6fa"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 18
                                color: winRowHover.hovered ? "#cba6f7" : Colors.secondary
                            }
                        }

                        Column {
                            anchors.left: winIconWrap.right
                            anchors.leftMargin: 10
                            anchors.right: wsBadge.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: winRow.modelData.title
                                font.family: "Rubik"
                                font.weight: Font.Medium
                                font.pixelSize: 12
                                color: winRowHover.hovered ? Colors.text : Colors.secondary
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: winRow.modelData.appClass || "Window"
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: Colors.textMuted
                            }
                        }

                        Rectangle {
                            id: wsBadge
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: wsBadgeTxt.implicitWidth + 12
                            height: 20
                            radius: 10
                            color: winRow.modelData.onActiveWs
                                   ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                                   : Qt.rgba(Colors.background.r, Colors.background.g, Colors.background.b, 0.65)
                            border.width: 1
                            border.color: winRow.modelData.onActiveWs ? Colors.primary : Colors.border

                            Text {
                                id: wsBadgeTxt
                                anchors.centerIn: parent
                                text: winRow.modelData.wsName ? ("WS " + winRow.modelData.wsName) : "WS"
                                font.family: "Gabarito"
                                font.weight: Font.Bold
                                font.pixelSize: 10
                                color: winRow.modelData.onActiveWs ? Colors.primary : Colors.textMuted
                            }
                        }
                    }
                }
            }
        }
    }
}
