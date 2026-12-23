pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    readonly property real cardW: 580
    readonly property real cardH: 178
    readonly property real tileGap: 8
    readonly property real tileH: 112
    readonly property int maxSamples: 24

    // Live telemetry state + rolling sample histories for scrolling graphs
    property real cpuFrac: 0.0
    property int cpuTempC: 0
    property int cpuCores: 0
    property real prevCpuTotal: -1
    property real prevCpuIdle: -1

    property real ramFrac: 0.0
    property real ramUsedGb: 0.0
    property real ramTotalGb: 0.0

    property real diskFrac: 0.0
    property real diskUsedGb: 0.0
    property real diskTotalGb: 0.0

    property string netIface: "—"
    property real netDownBps: 0.0
    property real netUpBps: 0.0
    property real prevNetRx: -1
    property real prevNetTx: -1
    property real prevSampleMs: -1

    property string uptimeText: "—"

    property var cpuHist: []
    property var ramHist: []
    property var diskHist: []
    property var netHist: []
    property int sampleTick: 0
    property real scrollProg: 1.0

    NumberAnimation {
        id: graphScrollAnim
        target: view
        property: "scrollProg"
        from: 0.0
        to: 1.0
        duration: 940
        easing.type: Easing.Linear
    }

    function pushHist(arr, val: real): var {
        const clamped = Math.max(0.0, Math.min(1.0, val))
        const next = arr.slice()
        if (next.length === 0) {
            for (let i = 0; i < view.maxSamples; i++)
                next.push(clamped)
        } else {
            next.push(clamped)
            while (next.length > view.maxSamples + 1)
                next.shift()
        }
        return next
    }

    readonly property color cpuAccent: view.cpuFrac >= 0.85 ? "#f38ba8" : (view.cpuFrac >= 0.65 ? "#fab387" : Colors.primary)
    readonly property color ramAccent: view.ramFrac >= 0.85 ? "#f38ba8" : (view.ramFrac >= 0.70 ? "#fab387" : "#cba6f7")
    readonly property color diskAccent: view.diskFrac >= 0.90 ? "#f38ba8" : Colors.secondary
    readonly property color netAccent: "#a6e3a1"

    // Log-ish curve so light browsing and fast downloads both breathe visibly
    readonly property real netBarFrac: {
        const mbps = view.netDownBps / (1024 * 1024)
        if (mbps <= 0.001)
            return 0.0
        return Math.max(0.04, Math.min(1.0, Math.log(1 + mbps * 2) / Math.log(1 + 20)))
    }

    function formatRate(bps: real): string {
        if (bps >= 1024 * 1024)
            return (bps / (1024 * 1024)).toFixed(1) + " MB/s"
        if (bps >= 1024)
            return Math.round(bps / 1024) + " KB/s"
        return Math.round(Math.max(0, bps)) + " B/s"
    }

    function formatUptime(sec: real): string {
        const total = Math.max(0, Math.floor(sec))
        const d = Math.floor(total / 86400)
        const h = Math.floor((total % 86400) / 3600)
        const m = Math.floor((total % 3600) / 60)
        if (d > 0)
            return d + "d " + h + "h"
        if (h > 0)
            return h + "h " + m + "m"
        return m + "m"
    }

    function sample(): void {
        if (!statsProc.running)
            statsProc.running = true
    }

    function focusDefault(): void {
        view.forceActiveFocus()
        view.sample()
    }

    onActiveChanged: {
        if (view.active) {
            // Take an immediate baseline reading, then a fast follow-up so CPU/Net deltas populate right away.
            view.sample()
            quickDeltaTimer.restart()
        } else {
            quickDeltaTimer.stop()
        }
    }

    Keys.onEscapePressed: view.requestClose()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_R) {
            view.sample()
            event.accepted = true
        }
    }

    Timer {
        id: quickDeltaTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (view.active)
                view.sample()
        }
    }

    Timer {
        id: pollTimer
        interval: 1000
        repeat: true
        running: view.active
        onTriggered: view.sample()
    }

    Process {
        id: statsProc
        command: [
            "sh", "-c",
            "head -n 1 /proc/stat; "
            + "awk '/^MemTotal:/{t=$2}/^MemAvailable:/{a=$2}END{print t,a}' /proc/meminfo; "
            + "awk 'NR>2 && $1 !~ /^lo:/{gsub(/:/,\"\",$1); r+=$2; s+=$10; if(!iface) iface=$1}END{print (iface?iface:\"—\"), r+0, s+0}' /proc/net/dev; "
            + "cut -d' ' -f1 /proc/uptime; "
            + "df -B1 / | awk 'NR==2{print $2,$3}'; "
            + "temp=0; for z in /sys/class/thermal/thermal_zone*; do t=$(cat \"$z/type\" 2>/dev/null); if [ \"$t\" = \"x86_pkg_temp\" ] || [ \"$t\" = \"TCPU\" ] || [ \"$t\" = \"acpitz\" ]; then v=$(cat \"$z/temp\" 2>/dev/null); if [ -n \"$v\" ] && [ \"$v\" -gt 1000 ]; then temp=\"$v\"; break; fi; fi; done; echo \"$temp\"; "
            + "nproc"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                if (lines.length < 7)
                    return

                const nowMs = Date.now()
                const dtSec = view.prevSampleMs > 0 ? Math.max(0.1, (nowMs - view.prevSampleMs) / 1000.0) : 1.0
                view.prevSampleMs = nowMs

                // 0: CPU
                const cpuParts = lines[0].trim().split(/\s+/)
                if (cpuParts.length >= 5) {
                    let total = 0
                    for (let i = 1; i < cpuParts.length; i++)
                        total += parseFloat(cpuParts[i]) || 0
                    const idle = (parseFloat(cpuParts[4]) || 0) + (parseFloat(cpuParts[5]) || 0)
                    if (view.prevCpuTotal >= 0) {
                        const dTotal = total - view.prevCpuTotal
                        const dIdle = idle - view.prevCpuIdle
                        if (dTotal > 0)
                            view.cpuFrac = Math.max(0.0, Math.min(1.0, (dTotal - dIdle) / dTotal))
                    }
                    view.prevCpuTotal = total
                    view.prevCpuIdle = idle
                }

                // 1: RAM (KB)
                const memParts = lines[1].trim().split(/\s+/)
                if (memParts.length >= 2) {
                    const totKb = parseFloat(memParts[0]) || 0
                    const availKb = parseFloat(memParts[1]) || 0
                    if (totKb > 0) {
                        const usedKb = Math.max(0, totKb - availKb)
                        view.ramTotalGb = totKb / (1024 * 1024)
                        view.ramUsedGb = usedKb / (1024 * 1024)
                        view.ramFrac = Math.max(0.0, Math.min(1.0, usedKb / totKb))
                    }
                }

                // 2: Net (bytes)
                const netParts = lines[2].trim().split(/\s+/)
                if (netParts.length >= 3) {
                    view.netIface = netParts[0] || "—"
                    const rx = parseFloat(netParts[1]) || 0
                    const tx = parseFloat(netParts[2]) || 0
                    if (view.prevNetRx >= 0 && rx >= view.prevNetRx && tx >= view.prevNetTx) {
                        view.netDownBps = (rx - view.prevNetRx) / dtSec
                        view.netUpBps = (tx - view.prevNetTx) / dtSec
                    }
                    view.prevNetRx = rx
                    view.prevNetTx = tx
                }

                // 3: Uptime (seconds)
                const upSec = parseFloat(lines[3].trim()) || 0
                view.uptimeText = view.formatUptime(upSec)

                // 4: Disk (bytes)
                const diskParts = lines[4].trim().split(/\s+/)
                if (diskParts.length >= 2) {
                    const dTot = parseFloat(diskParts[0]) || 0
                    const dUsed = parseFloat(diskParts[1]) || 0
                    if (dTot > 0) {
                        view.diskTotalGb = dTot / (1024 * 1024 * 1024)
                        view.diskUsedGb = dUsed / (1024 * 1024 * 1024)
                        view.diskFrac = Math.max(0.0, Math.min(1.0, dUsed / dTot))
                    }
                }

                // 5: CPU Temp (millidegrees C)
                const rawTemp = parseFloat(lines[5].trim()) || 0
                view.cpuTempC = rawTemp > 1000 ? Math.round(rawTemp / 1000) : Math.round(rawTemp)

                // 6: Cores
                view.cpuCores = parseInt(lines[6].trim()) || 0

                // Push new samples and trigger smooth scroll + fade glide
                view.cpuHist = view.pushHist(view.cpuHist, view.cpuFrac)
                view.ramHist = view.pushHist(view.ramHist, view.ramFrac)
                view.diskHist = view.pushHist(view.diskHist, view.diskFrac)
                view.netHist = view.pushHist(view.netHist, view.netBarFrac)
                view.sampleTick++
                if (view.active) {
                    graphScrollAnim.restart()
                } else {
                    graphScrollAnim.stop()
                    view.scrollProg = 1.0
                }
            }
        }
    }

    // Header
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 26

        MouseArea {
            anchors.fill: parent
            z: -1
            cursorShape: Qt.PointingHandCursor
            onClicked: view.requestClose()
        }

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Resources"
            font.family: "Gabarito"
            font.weight: Font.ExtraBold
            font.pixelSize: 16
            color: Colors.secondary
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "up " + view.uptimeText
                font.family: "Rubik"
                font.weight: Font.Medium
                font.pixelSize: 11
                color: Colors.textMuted
            }

            Rectangle {
                id: liveDot
                width: 7
                height: 7
                radius: 3.5
                anchors.verticalCenter: parent.verticalCenter
                color: Colors.primary

                SequentialAnimation on opacity {
                    running: view.active
                    loops: Animation.Infinite
                    onRunningChanged: { if (!running) liveDot.opacity = 1.0 }
                    NumberAnimation { from: 1.0; to: 0.25; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    // Horizontal row of 4 live metric tiles
    Row {
        id: tileRow
        anchors.top: headerRow.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: view.tileH
        spacing: view.tileGap

        readonly property real tileW: (width - view.tileGap * 3) / 4

        // Static count model so the 4 cards & canvases are NEVER destroyed/recreated on updates.
        Repeater {
            model: 4

            delegate: Rectangle {
                id: statTile
                required property int index

                readonly property string tileLabel: {
                    if (index === 0) return "CPU"
                    if (index === 1) return "RAM"
                    if (index === 2) return "Disk"
                    return "Net · " + view.netIface
                }
                readonly property string tileIcon: {
                    if (index === 0) return "\ue322"
                    if (index === 1) return "\ue1db"
                    if (index === 2) return "\ue2c7"
                    return "\ue63e"
                }
                readonly property string tileValue: {
                    if (index === 0) return Math.round(view.cpuFrac * 100) + "%"
                    if (index === 1) return Math.round(view.ramFrac * 100) + "%"
                    if (index === 2) return Math.round(view.diskFrac * 100) + "%"
                    return view.formatRate(view.netDownBps)
                }
                readonly property string tileSub: {
                    if (index === 0) return (view.cpuTempC > 0 ? view.cpuTempC + "°C" : "—") + (view.cpuCores > 0 ? " · " + view.cpuCores + "C" : "")
                    if (index === 1) return view.ramTotalGb > 0 ? (view.ramUsedGb.toFixed(1) + " / " + view.ramTotalGb.toFixed(0) + " GB") : "—"
                    if (index === 2) return view.diskTotalGb > 0 ? (Math.round(view.diskUsedGb) + " / " + Math.round(view.diskTotalGb) + " GB") : "—"
                    return "↑ " + view.formatRate(view.netUpBps)
                }
                readonly property var tileHist: {
                    if (index === 0) return view.cpuHist
                    if (index === 1) return view.ramHist
                    if (index === 2) return view.diskHist
                    return view.netHist
                }
                readonly property color tileAccent: {
                    if (index === 0) return view.cpuAccent
                    if (index === 1) return view.ramAccent
                    if (index === 2) return view.diskAccent
                    return view.netAccent
                }

                width: tileRow.tileW
                height: view.tileH
                radius: 16
                clip: true
                color: tileHover.hovered
                       ? Qt.rgba(statTile.tileAccent.r, statTile.tileAccent.g, statTile.tileAccent.b, 0.14)
                       : Colors.surfaceAlt
                border.width: 1
                border.color: tileHover.hovered
                              ? Qt.rgba(statTile.tileAccent.r, statTile.tileAccent.g, statTile.tileAccent.b, 0.50)
                              : Colors.border
                Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

                HoverHandler { id: tileHover }

                Column {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 10
                    anchors.leftMargin: 11
                    anchors.rightMargin: 11
                    spacing: 1

                    Row {
                        width: parent.width
                        spacing: 5

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: statTile.tileIcon
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 14
                            font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                            color: statTile.tileAccent
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }

                        Text {
                            width: parent.width - 19
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: statTile.tileLabel
                            font.family: "Rubik"
                            font.weight: Font.Medium
                            font.pixelSize: 11
                            color: Colors.textMuted
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            anchors.baseline: subText.baseline
                            text: statTile.tileValue
                            font.family: "Gabarito"
                            font.weight: Font.ExtraBold
                            font.pixelSize: 17
                            color: Colors.text
                        }

                        Text {
                            id: subText
                            width: Math.max(0, parent.width - x)
                            elide: Text.ElideRight
                            text: statTile.tileSub
                            font.family: "Rubik"
                            font.pixelSize: 10
                            color: Colors.textMuted
                        }
                    }
                }

                // Crisp X–Y coordinate graph with subtle grid, axes, and scrolling fading curve
                Item {
                    id: plotBox
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.bottomMargin: 9
                    height: 48

                    Canvas {
                        id: sparkCanvas
                        anchors.fill: parent

                        readonly property var samples: statTile.tileHist
                        readonly property color lineColor: statTile.tileAccent
                        readonly property color gridColor: Colors.textMuted
                        readonly property real prog: view.scrollProg
                        readonly property int tick: view.sampleTick

                        onProgChanged: { if (view.active) requestPaint() }
                        onTickChanged: requestPaint()
                        onLineColorChanged: requestPaint()
                        onGridColorChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d")
                            const w = width
                            const h = height
                            ctx.clearRect(0, 0, w, h)
                            if (w <= 8 || h <= 8)
                                return

                            const axL = 2
                            const axT = 4
                            const axR = w - 4
                            const axB = h - 2
                            const plotW = axR - axL
                            const plotH = axB - axT

                            const gr = Math.round(gridColor.r * 255)
                            const gg = Math.round(gridColor.g * 255)
                            const gb = Math.round(gridColor.b * 255)

                            // Faint horizontal gridlines (100%, 50%)
                            ctx.strokeStyle = "rgba(" + gr + "," + gg + "," + gb + ",0.12)"
                            ctx.lineWidth = 1
                            ctx.beginPath()
                            ctx.moveTo(axL, axT + 0.5)
                            ctx.lineTo(axR, axT + 0.5)
                            ctx.moveTo(axL, axT + plotH * 0.5 + 0.5)
                            ctx.lineTo(axR, axT + plotH * 0.5 + 0.5)
                            ctx.stroke()

                            // Vertical grid ticks (every 6 samples)
                            ctx.beginPath()
                            for (let k = 1; k < 4; k++) {
                                const gx = Math.round(axL + (plotW * k) / 4) + 0.5
                                ctx.moveTo(gx, axT)
                                ctx.lineTo(gx, axB)
                            }
                            ctx.stroke()

                            // Crisp Y-axis (left) and X-axis (bottom)
                            ctx.strokeStyle = "rgba(" + gr + "," + gg + "," + gb + ",0.32)"
                            ctx.lineWidth = 1
                            ctx.beginPath()
                            ctx.moveTo(axL + 0.5, axT)
                            ctx.lineTo(axL + 0.5, axB + 0.5)
                            ctx.lineTo(axR, axB + 0.5)
                            ctx.stroke()

                            const data = samples
                            if (!data || data.length < 2)
                                return

                            const n = data.length
                            const stepX = plotW / Math.max(1, view.maxSamples - 1)
                            const shiftX = (n > view.maxSamples) ? (prog * stepX) : 0

                            ctx.save()
                            ctx.beginPath()
                            ctx.rect(axL + 1, 0, plotW + 4, axB)
                            ctx.clip()

                            function ptX(i) {
                                return axR - (n - 1 - i) * stepX + (n > view.maxSamples ? (stepX - shiftX) : 0)
                            }
                            function ptY(i) {
                                const v = Math.max(0.0, Math.min(1.0, data[i]))
                                return axT + plotH * (1.0 - v)
                            }

                            const pts = []
                            for (let i = 0; i < n; i++)
                                pts.push({ x: ptX(i), y: ptY(i) })

                            function traceCurve() {
                                ctx.moveTo(pts[0].x, pts[0].y)
                                for (let i = 0; i < pts.length - 1; i++) {
                                    const xc = (pts[i].x + pts[i + 1].x) * 0.5
                                    const yc = (pts[i].y + pts[i + 1].y) * 0.5
                                    ctx.quadraticCurveTo(pts[i].x, pts[i].y, xc, yc)
                                }
                                const last = pts[pts.length - 1]
                                ctx.lineTo(last.x, last.y)
                            }

                            const r = Math.round(lineColor.r * 255)
                            const g = Math.round(lineColor.g * 255)
                            const b = Math.round(lineColor.b * 255)
                            const lastPt = pts[pts.length - 1]
                            const firstPt = pts[0]

                            // Area fill fading smoothly toward the older Y-axis edge
                            ctx.beginPath()
                            traceCurve()
                            ctx.lineTo(lastPt.x, axB)
                            ctx.lineTo(firstPt.x, axB)
                            ctx.closePath()
                            const fillGrad = ctx.createLinearGradient(axL, 0, axR, 0)
                            fillGrad.addColorStop(0.0, "rgba(" + r + "," + g + "," + b + ",0.00)")
                            fillGrad.addColorStop(0.45, "rgba(" + r + "," + g + "," + b + ",0.08)")
                            fillGrad.addColorStop(1.0, "rgba(" + r + "," + g + "," + b + ",0.26)")
                            ctx.fillStyle = fillGrad
                            ctx.fill()

                            // Glowing curve fading smoothly from older (left) to live (right)
                            ctx.beginPath()
                            traceCurve()
                            const strokeGrad = ctx.createLinearGradient(axL, 0, axR, 0)
                            strokeGrad.addColorStop(0.0, "rgba(" + r + "," + g + "," + b + ",0.00)")
                            strokeGrad.addColorStop(0.30, "rgba(" + r + "," + g + "," + b + ",0.40)")
                            strokeGrad.addColorStop(1.0, "rgba(" + r + "," + g + "," + b + ",1.00)")
                            ctx.strokeStyle = strokeGrad
                            ctx.lineWidth = 2.0
                            ctx.lineJoin = "round"
                            ctx.lineCap = "round"
                            ctx.stroke()

                            ctx.restore()

                            // Leading live point on the right edge of the X–Y plot
                            const dotX = Math.max(axL + 2, Math.min(axR, lastPt.x))
                            const dotY = lastPt.y
                            ctx.beginPath()
                            ctx.arc(dotX, dotY, 4.2, 0, Math.PI * 2)
                            ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",0.28)"
                            ctx.fill()
                            ctx.beginPath()
                            ctx.arc(dotX, dotY, 2.1, 0, Math.PI * 2)
                            ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",1.0)"
                            ctx.fill()
                        }
                    }
                }
            }
        }
    }
}
