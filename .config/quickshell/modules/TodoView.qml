pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    // "tasks" | "reminders"
    property string tab: "tasks"
    property bool showTaskReminderPicker: false
    property int editingTaskIndex: -1
    property string selectedPreset: "15m"
    property real nowMs: Date.now()

    readonly property real cardW: 420
    readonly property real headerH: 52
    readonly property real pomoH: view.tab === "reminders" ? 124 : 0
    readonly property real addRowH: 48
    readonly property real pickerH: (view.tab === "reminders" || view.showTaskReminderPicker || view.editingTaskIndex >= 0) ? 40 : 0
    readonly property real maxListH: view.tab === "reminders" ? 184 : 236
    readonly property real listCount: view.tab === "tasks" ? taskModel.count : reminderModel.count
    readonly property real idealListH: view.listCount === 0
        ? 52
        : Math.min(view.maxListH, view.listCount * 46 - 4)
    readonly property real footerH: 34
    readonly property real cardH: view.headerH + view.pomoH + view.addRowH + view.pickerH + 8 + view.idealListH + 10 + view.footerH

    // Pomodoro + Live Clock state (editable durations persisted in todo.json)
    // "focus" | "short" | "long"
    property string pomoPhase: "focus"
    property bool pomoRunning: false
    property int pomoCompleted: 0
    property int focusMins: 25
    property int shortBreakMins: 5
    property int longBreakMins: 15
    property int pomoTotalSec: 25 * 60
    property int pomoRemainingSec: 25 * 60
    property string clockHm: "00:00"
    property string clockSec: "00"
    property string clockDate: ""

    readonly property int currentPhaseMins: {
        if (view.pomoPhase === "short") return view.shortBreakMins
        if (view.pomoPhase === "long") return view.longBreakMins
        return view.focusMins
    }

    readonly property color pomoAccent: {
        if (view.pomoPhase === "short") return "#a6e3a1"
        if (view.pomoPhase === "long") return "#fab387"
        return Colors.primary
    }
    readonly property string pomoPhaseLabel: {
        if (view.pomoPhase === "short") return "BREAK"
        if (view.pomoPhase === "long") return "LONG"
        return "FOCUS"
    }
    readonly property real pomoProgress: view.pomoTotalSec > 0
        ? Math.max(0.0, Math.min(1.0, 1.0 - (view.pomoRemainingSec / view.pomoTotalSec)))
        : 0.0

    property real pomoAnimProgress: view.pomoProgress
    Behavior on pomoAnimProgress {
        NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
    }

    function updateClockStrings(): void {
        const d = new Date()
        const hh = d.getHours()
        const mm = d.getMinutes()
        const ss = d.getSeconds()
        view.clockHm = (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm
        view.clockSec = (ss < 10 ? "0" : "") + ss
        const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        view.clockDate = days[d.getDay()] + ", " + d.getDate() + " " + months[d.getMonth()]
    }

    function formatCountdown(sec: int): string {
        const s = Math.max(0, sec)
        const m = Math.floor(s / 60)
        const r = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r
    }

    function phaseMins(phase: string): int {
        if (phase === "short") return view.shortBreakMins
        if (phase === "long") return view.longBreakMins
        return view.focusMins
    }

    function setPomoPhase(phase: string): void {
        view.pomoRunning = false
        view.pomoPhase = phase
        const mins = view.phaseMins(phase)
        view.pomoTotalSec = mins * 60
        view.pomoRemainingSec = mins * 60
    }

    function setCurrentPhaseMinutes(rawMins: int): void {
        const mins = Math.max(1, Math.min(180, Math.round(rawMins)))
        if (view.pomoPhase === "short")
            view.shortBreakMins = mins
        else if (view.pomoPhase === "long")
            view.longBreakMins = mins
        else
            view.focusMins = mins

        const nextTotal = mins * 60
        if (!view.pomoRunning) {
            view.pomoTotalSec = nextTotal
            view.pomoRemainingSec = nextTotal
        } else {
            const delta = nextTotal - view.pomoTotalSec
            view.pomoTotalSec = nextTotal
            view.pomoRemainingSec = Math.max(1, Math.min(nextTotal, view.pomoRemainingSec + delta))
        }
        view.saveState()
    }

    function stepCurrentPhaseMinutes(delta: int): void {
        view.setCurrentPhaseMinutes(view.currentPhaseMins + delta)
    }

    function togglePomo(): void {
        if (view.pomoRemainingSec <= 0) {
            view.pomoRemainingSec = view.pomoTotalSec
        }
        view.pomoRunning = !view.pomoRunning
    }

    function resetPomo(): void {
        view.pomoRunning = false
        view.pomoRemainingSec = view.pomoTotalSec
    }

    function advancePomoPhase(): void {
        view.pomoRunning = false
        if (view.pomoPhase === "focus") {
            view.pomoCompleted++
            if (view.pomoCompleted % 4 === 0) {
                view.notify("Focus complete", "4 rounds done! Time for a " + view.longBreakMins + "m long break.")
                view.setPomoPhase("long")
            } else {
                view.notify("Focus complete", "Great round! Time for a " + view.shortBreakMins + "m short break.")
                view.setPomoPhase("short")
            }
        } else {
            view.notify("Break complete", "Ready for your next " + view.focusMins + "m focus session?")
            view.setPomoPhase("focus")
        }
    }

    Timer {
        id: pomoTickTimer
        interval: 1000
        repeat: true
        running: view.pomoRunning
        onTriggered: {
            if (view.pomoRemainingSec > 1) {
                view.pomoRemainingSec--
            } else {
                view.pomoRemainingSec = 0
                view.advancePomoPhase()
            }
        }
    }

    Timer {
        id: liveClockTimer
        interval: 1000
        repeat: true
        running: view.active && view.tab === "reminders"
        onTriggered: view.updateClockStrings()
    }

    readonly property string dataPath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "")
        + "/dotfiles/.config/quickshell/todolist/todo.json"

    readonly property var presets: ["5m", "15m", "30m", "1h", "3h"]

    readonly property int pendingTaskCount: {
        let c = 0
        for (let i = 0; i < taskModel.count; i++) {
            if (!taskModel.get(i).done)
                c++
        }
        return c
    }

    readonly property int completedTaskCount: {
        let c = 0
        for (let i = 0; i < taskModel.count; i++) {
            if (taskModel.get(i).done)
                c++
        }
        return c
    }

    readonly property int pendingReminderCount: {
        let c = 0
        for (let i = 0; i < reminderModel.count; i++) {
            if (!reminderModel.get(i).notified)
                c++
        }
        return c
    }

    ListModel { id: taskModel }
    ListModel { id: reminderModel }

    property bool loaded: false

    function parseDueTime(raw: string): real {
        const s = String(raw ?? "").trim().toLowerCase()
        if (s.length === 0)
            return 0
        const now = Date.now()

        // Relative duration: 30s, 15m, 2h, 1h30m, 1d, or plain minutes (e.g. "10")
        const durMatch = s.match(/^(?:(\d+)\s*d)?\s*(?:(\d+)\s*h)?\s*(?:(\d+)\s*m)?\s*(?:(\d+)\s*s)?$/)
        if (durMatch && (durMatch[1] || durMatch[2] || durMatch[3] || durMatch[4])) {
            const d = parseInt(durMatch[1] || "0")
            const h = parseInt(durMatch[2] || "0")
            const m = parseInt(durMatch[3] || "0")
            const sec = parseInt(durMatch[4] || "0")
            const ms = (d * 86400 + h * 3600 + m * 60 + sec) * 1000
            if (ms > 0)
                return now + ms
        }
        if (/^\d+$/.test(s)) {
            const mins = parseInt(s)
            if (mins > 0)
                return now + mins * 60 * 1000
        }

        // 24h clock time: HH:MM (schedules tomorrow if already passed today)
        const clockMatch = s.match(/^(\d{1,2}):(\d{2})$/)
        if (clockMatch) {
            const hh = parseInt(clockMatch[1])
            const mm = parseInt(clockMatch[2])
            if (hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59) {
                const target = new Date(now)
                target.setHours(hh, mm, 0, 0)
                if (target.getTime() <= now)
                    target.setDate(target.getDate() + 1)
                return target.getTime()
            }
        }
        return 0
    }

    function formatDue(dueAt: real, notified: bool): string {
        if (!dueAt || dueAt <= 0)
            return ""
        if (notified)
            return "Fired"
        const diffSec = Math.round((dueAt - view.nowMs) / 1000)
        if (diffSec <= 0)
            return "Due"
        if (diffSec < 60)
            return "in " + diffSec + "s"
        const mins = Math.round(diffSec / 60)
        if (mins < 60)
            return "in " + mins + "m"
        const dt = new Date(dueAt)
        const hh = dt.getHours()
        const mm = dt.getMinutes()
        const clock = (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm
        if (diffSec < 86400)
            return clock
        return Math.round(diffSec / 86400) + "d · " + clock
    }

    function nextId(): string {
        return String(Date.now()) + "-" + String(Math.floor(Math.random() * 100000))
    }

    function serializeState(): string {
        const tasks = []
        for (let i = 0; i < taskModel.count; i++) {
            const t = taskModel.get(i)
            tasks.push({
                id: t.id,
                text: t.text,
                done: t.done,
                dueAt: t.dueAt,
                notified: t.notified
            })
        }
        const reminders = []
        for (let i = 0; i < reminderModel.count; i++) {
            const r = reminderModel.get(i)
            reminders.push({
                id: r.id,
                text: r.text,
                dueAt: r.dueAt,
                notified: r.notified
            })
        }
        return JSON.stringify({
            tasks: tasks,
            reminders: reminders,
            pomo: {
                focus: view.focusMins,
                short: view.shortBreakMins,
                long: view.longBreakMins
            }
        }, null, 2)
    }

    function saveState(): void {
        if (!view.loaded)
            return
        saveProc.command = [
            "sh", "-c",
            'mkdir -p "$(dirname "$1")" && printf "%s\n" "$2" > "$1"',
            "--",
            view.dataPath,
            view.serializeState()
        ]
        saveProc.running = false
        saveProc.running = true
        view.scheduleSoonCheck()
    }

    function loadState(raw: string): void {
        taskModel.clear()
        reminderModel.clear()
        try {
            const parsed = JSON.parse(raw)
            if (parsed && Array.isArray(parsed.tasks)) {
                for (let i = 0; i < parsed.tasks.length; i++) {
                    const t = parsed.tasks[i]
                    if (!t || !t.text) continue
                    taskModel.append({
                        id: String(t.id ?? view.nextId()),
                        text: String(t.text),
                        done: Boolean(t.done),
                        dueAt: Number(t.dueAt ?? 0),
                        notified: Boolean(t.notified)
                    })
                }
            }
            if (parsed && Array.isArray(parsed.reminders)) {
                for (let i = 0; i < parsed.reminders.length; i++) {
                    const r = parsed.reminders[i]
                    if (!r || !r.text) continue
                    reminderModel.append({
                        id: String(r.id ?? view.nextId()),
                        text: String(r.text),
                        dueAt: Number(r.dueAt ?? 0),
                        notified: Boolean(r.notified)
                    })
                }
            }
            if (parsed && parsed.pomo && typeof parsed.pomo === "object") {
                const fm = parseInt(parsed.pomo.focus)
                const sm = parseInt(parsed.pomo.short)
                const lm = parseInt(parsed.pomo.long)
                if (!isNaN(fm)) view.focusMins = Math.max(1, Math.min(180, fm))
                if (!isNaN(sm)) view.shortBreakMins = Math.max(1, Math.min(180, sm))
                if (!isNaN(lm)) view.longBreakMins = Math.max(1, Math.min(180, lm))
                if (!view.pomoRunning) {
                    const m = view.phaseMins(view.pomoPhase)
                    view.pomoTotalSec = m * 60
                    view.pomoRemainingSec = m * 60
                }
            }
        } catch (e) {}
        view.loaded = true
        view.checkReminders()
        view.scheduleSoonCheck()
    }

    function notify(title: string, body: string): void {
        notifyQueue.push({ title: title, body: body })
        view.flushNotify()
    }

    property var notifyQueue: []

    function flushNotify(): void {
        if (notifyProc.running || view.notifyQueue.length === 0)
            return
        const q = view.notifyQueue.slice()
        const item = q.shift()
        view.notifyQueue = q
        notifyProc.command = ["notify-send", "-a", "Todo Reminder", "-u", "normal", item.title, item.body]
        notifyProc.running = true
    }

    function checkReminders(): void {
        const now = Date.now()
        view.nowMs = now
        let dirty = false

        for (let i = 0; i < taskModel.count; i++) {
            const t = taskModel.get(i)
            if (!t.done && t.dueAt > 0 && !t.notified && now >= t.dueAt) {
                taskModel.setProperty(i, "notified", true)
                view.notify("Task reminder", t.text)
                dirty = true
            }
        }
        for (let j = 0; j < reminderModel.count; j++) {
            const r = reminderModel.get(j)
            if (r.dueAt > 0 && !r.notified && now >= r.dueAt) {
                reminderModel.setProperty(j, "notified", true)
                view.notify("Reminder", r.text)
                dirty = true
            }
        }
        if (dirty)
            view.saveState()
    }

    function scheduleSoonCheck(): void {
        const now = Date.now()
        let nextDue = Infinity
        for (let i = 0; i < taskModel.count; i++) {
            const t = taskModel.get(i)
            if (!t.done && t.dueAt > now && !t.notified)
                nextDue = Math.min(nextDue, t.dueAt)
        }
        for (let j = 0; j < reminderModel.count; j++) {
            const r = reminderModel.get(j)
            if (r.dueAt > now && !r.notified)
                nextDue = Math.min(nextDue, r.dueAt)
        }
        if (nextDue < Infinity && nextDue - now <= 60000) {
            soonCheckTimer.interval = Math.max(250, Math.round(nextDue - now) + 50)
            soonCheckTimer.restart()
        }
    }

    function activeDueInputMs(): real {
        const custom = customTimeInput.text.trim()
        if (custom.length > 0)
            return view.parseDueTime(custom)
        return view.parseDueTime(view.selectedPreset)
    }

    function submitAdd(): void {
        const txt = mainInput.text.trim()
        if (txt.length === 0) {
            // If editing an existing task's reminder, pressing Enter applies the reminder
            if (view.editingTaskIndex >= 0 && view.editingTaskIndex < taskModel.count) {
                const due = view.activeDueInputMs()
                if (due > 0) {
                    taskModel.setProperty(view.editingTaskIndex, "dueAt", due)
                    taskModel.setProperty(view.editingTaskIndex, "notified", false)
                    view.saveState()
                }
                view.editingTaskIndex = -1
                customTimeInput.text = ""
            }
            return
        }

        if (view.tab === "reminders") {
            const due = view.activeDueInputMs() || view.parseDueTime("15m")
            reminderModel.insert(0, {
                id: view.nextId(),
                text: txt,
                dueAt: due,
                notified: false
            })
            mainInput.text = ""
            customTimeInput.text = ""
            view.saveState()
        } else {
            const due = view.showTaskReminderPicker ? view.activeDueInputMs() : 0
            taskModel.insert(0, {
                id: view.nextId(),
                text: txt,
                done: false,
                dueAt: due,
                notified: false
            })
            mainInput.text = ""
            customTimeInput.text = ""
            view.showTaskReminderPicker = false
            view.saveState()
        }
    }

    function toggleTaskDone(idx: int): void {
        if (idx < 0 || idx >= taskModel.count)
            return
        const nextDone = !taskModel.get(idx).done
        taskModel.setProperty(idx, "done", nextDone)
        view.saveState()
    }

    function deleteTask(idx: int): void {
        if (idx < 0 || idx >= taskModel.count)
            return
        if (view.editingTaskIndex === idx)
            view.editingTaskIndex = -1
        else if (view.editingTaskIndex > idx)
            view.editingTaskIndex--
        taskModel.remove(idx)
        view.saveState()
    }

    function clearCompleted(): void {
        for (let i = taskModel.count - 1; i >= 0; i--) {
            if (taskModel.get(i).done)
                taskModel.remove(i)
        }
        view.editingTaskIndex = -1
        view.saveState()
    }

    function setTaskReminder(idx: int, dueMs: real): void {
        if (idx < 0 || idx >= taskModel.count)
            return
        taskModel.setProperty(idx, "dueAt", dueMs)
        taskModel.setProperty(idx, "notified", false)
        view.editingTaskIndex = -1
        customTimeInput.text = ""
        view.saveState()
    }

    function deleteReminder(idx: int): void {
        if (idx < 0 || idx >= reminderModel.count)
            return
        reminderModel.remove(idx)
        view.saveState()
    }

    function focusDefault(): void {
        view.nowMs = Date.now()
        mainInput.forceActiveFocus()
    }

    onActiveChanged: {
        if (view.active) {
            view.nowMs = Date.now()
        } else {
            view.editingTaskIndex = -1
            view.showTaskReminderPicker = false
        }
    }

    Process {
        id: loadProc
        command: ["sh", "-c", 'cat "$1" 2>/dev/null || echo "{}"', "--", view.dataPath]
        stdout: StdioCollector {
            onStreamFinished: view.loadState(text)
        }
    }

    Process {
        id: saveProc
    }

    Process {
        id: notifyProc
        onExited: view.flushNotify()
    }

    Timer {
        id: reminderTickTimer
        interval: 15000
        repeat: true
        running: true
        onTriggered: view.checkReminders()
    }

    Timer {
        id: soonCheckTimer
        repeat: false
        onTriggered: {
            view.checkReminders()
            view.scheduleSoonCheck()
        }
    }

    Timer {
        id: uiClockTimer
        interval: 5000
        repeat: true
        running: view.active
        onTriggered: view.nowMs = Date.now()
    }

    Component.onCompleted: {
        view.updateClockStrings()
        loadProc.running = true
    }

    Keys.onEscapePressed: {
        if (view.editingTaskIndex >= 0 || view.showTaskReminderPicker) {
            view.editingTaskIndex = -1
            view.showTaskReminderPicker = false
            mainInput.forceActiveFocus()
        } else {
            view.requestClose()
        }
    }

    // Header: Title + pending count + Control Center-style sliding tab switcher
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 28

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Todo"
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.secondary
            }

            Rectangle {
                visible: view.pendingTaskCount > 0 || view.pendingReminderCount > 0
                anchors.verticalCenter: parent.verticalCenter
                height: 18
                width: badgeTxt.implicitWidth + 10
                radius: 9
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)

                Text {
                    id: badgeTxt
                    anchors.centerIn: parent
                    text: view.tab === "tasks" ? view.pendingTaskCount : view.pendingReminderCount
                    font.family: "Gabarito"
                    font.weight: Font.Bold
                    font.pixelSize: 10
                    color: Colors.primary
                }
            }
        }

        // Segmented 2-tab switch with smooth sliding pill
        Rectangle {
            id: tabTrack
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 170
            height: 28
            radius: 14
            color: Colors.surfaceAlt
            border.width: 1
            border.color: Colors.border

            readonly property real segW: (width - 6) / 2

            Rectangle {
                id: tabPill
                x: view.tab === "tasks" ? 3 : (3 + tabTrack.segW)
                anchors.verticalCenter: parent.verticalCenter
                width: tabTrack.segW
                height: 22
                radius: 11
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                border.width: 1
                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.55)

                Behavior on x {
                    enabled: view.active
                    NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 0.7 }
                }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 3

                Item {
                    width: tabTrack.segW
                    height: parent.height
                    Text {
                        anchors.centerIn: parent
                        text: "Tasks"
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 11
                        color: view.tab === "tasks" ? Colors.primary : Colors.textMuted
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.tab = "tasks"
                            mainInput.forceActiveFocus()
                        }
                    }
                }

                Item {
                    width: tabTrack.segW
                    height: parent.height
                    Text {
                        anchors.centerIn: parent
                        text: "Reminders"
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 11
                        color: view.tab === "reminders" ? Colors.primary : Colors.textMuted
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.tab = "reminders"
                            view.editingTaskIndex = -1
                            mainInput.forceActiveFocus()
                        }
                    }
                }
            }
        }
    }

    // Collapsible Clock + Pomodoro card (shown on the Reminders tab)
    Item {
        id: pomoWrap
        anchors.top: pickerWrap.bottom
        anchors.topMargin: view.tab === "reminders" ? 8 : 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: view.tab === "reminders" ? 116 : 0
        clip: true
        opacity: view.tab === "reminders" ? 1 : 0
        visible: opacity > 0

        Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.InOutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Colors.surfaceAlt
            border.width: 1
            border.color: view.pomoRunning
                          ? Qt.rgba(view.pomoAccent.r, view.pomoAccent.g, view.pomoAccent.b, 0.45)
                          : Colors.border
            Behavior on border.color { ColorAnimation { duration: 200 } }

            // Left: Circular Pomodoro ring & countdown (clickable to start/pause)
            Item {
                id: ringBox
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 92
                height: 92

                Canvas {
                    id: pomoRing
                    anchors.fill: parent
                    readonly property real prog: view.pomoAnimProgress
                    readonly property color accent: view.pomoAccent
                    readonly property bool running: view.pomoRunning
                    onProgChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onRunningChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d")
                        const w = width
                        const h = height
                        ctx.clearRect(0, 0, w, h)
                        const cx = w / 2
                        const cy = h / 2
                        const rad = Math.min(w, h) / 2 - 6
                        const r = Math.round(accent.r * 255)
                        const g = Math.round(accent.g * 255)
                        const b = Math.round(accent.b * 255)

                        // Background track ring
                        ctx.beginPath()
                        ctx.arc(cx, cy, rad, 0, Math.PI * 2)
                        ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",0.16)"
                        ctx.lineWidth = 6
                        ctx.stroke()

                        // Progress arc sweeping clockwise from 12 o'clock
                        const startA = -Math.PI / 2
                        const endA = startA + Math.PI * 2 * Math.max(0.0, Math.min(1.0, prog))
                        if (prog > 0.002) {
                            ctx.beginPath()
                            ctx.arc(cx, cy, rad, startA, endA)
                            ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",1.0)"
                            ctx.lineWidth = 6
                            ctx.lineCap = "round"
                            ctx.stroke()
                        }

                        // Subtle tick marks (12, 3, 6, 9) like a clock dial
                        ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",0.35)"
                        for (let i = 0; i < 4; i++) {
                            const a = i * Math.PI / 2 - Math.PI / 2
                            const tx = cx + Math.cos(a) * (rad - 10)
                            const ty = cy + Math.sin(a) * (rad - 10)
                            ctx.beginPath()
                            ctx.arc(tx, ty, 1.3, 0, Math.PI * 2)
                            ctx.fill()
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: view.formatCountdown(view.pomoRemainingSec)
                        font.family: "Gabarito"
                        font.weight: Font.ExtraBold
                        font.pixelSize: 19
                        color: Colors.text
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: view.pomoPhaseLabel
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 9
                        font.letterSpacing: 1.0
                        color: view.pomoAccent
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.togglePomo()
                    onWheel: (wheel) => {
                        const step = (wheel.modifiers & Qt.ShiftModifier) ? 5 : 1
                        view.stepCurrentPhaseMinutes(wheel.angleDelta.y > 0 ? step : -step)
                    }
                }
            }

            // Right: Live clock, phase selector chips, Start/Pause & Reset, round dots
            Column {
                anchors.left: ringBox.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                // Live digital clock + date + cycle dots
                Item {
                    width: parent.width
                    height: 26

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            anchors.baseline: secTxt.baseline
                            text: view.clockHm
                            font.family: "Gabarito"
                            font.weight: Font.ExtraBold
                            font.pixelSize: 22
                            color: Colors.secondary
                        }
                        Text {
                            id: secTxt
                            text: ":" + view.clockSec
                            font.family: "Gabarito"
                            font.weight: Font.Bold
                            font.pixelSize: 13
                            color: Colors.textMuted
                            opacity: 0.75
                        }
                    }

                    Column {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        Text {
                            anchors.right: parent.right
                            text: view.clockDate
                            font.family: "Rubik"
                            font.weight: Font.Medium
                            font.pixelSize: 10
                            color: Colors.textMuted
                        }

                        // 4 round dots for current Pomodoro cycle
                        Row {
                            anchors.right: parent.right
                            spacing: 4
                            Repeater {
                                model: 4
                                delegate: Rectangle {
                                    required property int index
                                    readonly property bool filled: index < (view.pomoCompleted % 4) || (view.pomoCompleted > 0 && view.pomoCompleted % 4 === 0 && view.pomoPhase === "long")
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: filled ? view.pomoAccent : Qt.rgba(Colors.textMuted.r, Colors.textMuted.g, Colors.textMuted.b, 0.25)
                                    Behavior on color { ColorAnimation { duration: 180 } }
                                }
                            }
                        }
                    }
                }

                // Phase chips: Focus / Break / Long (show live editable durations)
                Row {
                    width: parent.width
                    spacing: 5

                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            id: pChip
                            required property int index
                            readonly property string phaseId: index === 0 ? "focus" : (index === 1 ? "short" : "long")
                            readonly property string chipLabel: {
                                if (index === 0) return "Focus " + view.focusMins + "m"
                                if (index === 1) return "Break " + view.shortBreakMins + "m"
                                return "Long " + view.longBreakMins + "m"
                            }
                            readonly property color chipAccent: index === 0 ? Colors.primary : (index === 1 ? "#a6e3a1" : "#fab387")
                            readonly property bool active: view.pomoPhase === pChip.phaseId
                            height: 22
                            width: (parent.width - 10) / 3
                            radius: 11
                            color: pChip.active
                                   ? Qt.rgba(pChip.chipAccent.r, pChip.chipAccent.g, pChip.chipAccent.b, 0.20)
                                   : Colors.background
                            border.width: 1
                            border.color: pChip.active ? pChip.chipAccent : Colors.border
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: pChip.chipLabel
                                font.family: "Gabarito"
                                font.weight: Font.Bold
                                font.pixelSize: 10
                                color: pChip.active ? pChip.chipAccent : Colors.textMuted
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.setPomoPhase(pChip.phaseId)
                            }
                        }
                    }
                }

                // Editable duration stepper (- [min] +) + Start/Pause + Reset
                Row {
                    width: parent.width
                    spacing: 5

                    // Duration stepper pill
                    Rectangle {
                        id: durStepper
                        height: 28
                        width: 90
                        radius: 14
                        color: Colors.background
                        border.width: 1
                        border.color: durInput.activeFocus ? view.pomoAccent : Colors.border
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 2

                            Rectangle {
                                width: 24
                                height: parent.height
                                radius: 12
                                color: minusHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                HoverHandler { id: minusHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.stepCurrentPhaseMinutes(view.currentPhaseMins <= 5 ? -1 : -5)
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "−"
                                    font.family: "Gabarito"
                                    font.weight: Font.Bold
                                    font.pixelSize: 14
                                    color: minusHover.hovered ? view.pomoAccent : Colors.textMuted
                                }
                            }

                            Item {
                                width: parent.width - 48
                                height: parent.height

                                TextInput {
                                    id: durInput
                                    anchors.fill: parent
                                    horizontalAlignment: TextInput.AlignHCenter
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: "Gabarito"
                                    font.weight: Font.Bold
                                    font.pixelSize: 11
                                    color: Colors.text
                                    selectByMouse: true
                                    validator: IntValidator { bottom: 1; top: 180 }
                                    text: view.currentPhaseMins + "m"
                                    Connections {
                                        target: view
                                        function onCurrentPhaseMinsChanged(): void {
                                            if (!durInput.activeFocus)
                                                durInput.text = view.currentPhaseMins + "m"
                                        }
                                    }
                                    onActiveFocusChanged: {
                                        if (activeFocus) {
                                            text = String(view.currentPhaseMins)
                                            selectAll()
                                        } else {
                                            const v = parseInt(text)
                                            if (!isNaN(v) && v >= 1 && v <= 180)
                                                view.setCurrentPhaseMinutes(v)
                                            text = view.currentPhaseMins + "m"
                                        }
                                    }
                                    Keys.onReturnPressed: {
                                        const v = parseInt(text)
                                        if (!isNaN(v) && v >= 1 && v <= 180)
                                            view.setCurrentPhaseMinutes(v)
                                        focus = false
                                        mainInput.forceActiveFocus()
                                    }
                                    Keys.onEnterPressed: {
                                        const v = parseInt(text)
                                        if (!isNaN(v) && v >= 1 && v <= 180)
                                            view.setCurrentPhaseMinutes(v)
                                        focus = false
                                        mainInput.forceActiveFocus()
                                    }
                                    Keys.onEscapePressed: {
                                        text = view.currentPhaseMins + "m"
                                        focus = false
                                        mainInput.forceActiveFocus()
                                    }
                                }
                            }

                            Rectangle {
                                width: 24
                                height: parent.height
                                radius: 12
                                color: plusHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                HoverHandler { id: plusHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.stepCurrentPhaseMinutes(view.currentPhaseMins < 5 ? 1 : 5)
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "+"
                                    font.family: "Gabarito"
                                    font.weight: Font.Bold
                                    font.pixelSize: 13
                                    color: plusHover.hovered ? view.pomoAccent : Colors.textMuted
                                }
                            }
                        }
                    }

                    Rectangle {
                        height: 28
                        width: parent.width - durStepper.width - 28 - 10
                        radius: 14
                        color: Qt.rgba(view.pomoAccent.r, view.pomoAccent.g, view.pomoAccent.b, startHover.hovered ? 0.30 : 0.20)
                        border.width: 1
                        border.color: view.pomoAccent
                        scale: startMouse.pressed ? 0.98 : 1.0
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 180 } }
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        HoverHandler { id: startHover }
                        MouseArea {
                            id: startMouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.togglePomo()
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.pomoRunning ? "\ue034" : "\ue037"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 16
                                font.variableAxes: ({ "FILL": 1, "GRAD": 0, "opsz": 20, "wght": 600 })
                                color: view.pomoAccent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.pomoRunning ? "Pause" : (view.pomoRemainingSec < view.pomoTotalSec ? "Resume" : "Start")
                                font.family: "Gabarito"
                                font.weight: Font.Bold
                                font.pixelSize: 11
                                color: Colors.text
                            }
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: resetHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : Colors.background
                        border.width: 1
                        border.color: resetHover.hovered ? Colors.secondary : Colors.border
                        Behavior on color { ColorAnimation { duration: 140 } }

                        HoverHandler { id: resetHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.resetPomo()
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "\ue5d5"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            color: resetHover.hovered ? Colors.secondary : Colors.textMuted
                        }
                    }
                }
            }
        }
    }

    // Quick-add input row
    Rectangle {
        id: addBox
        anchors.top: headerRow.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 36
        radius: 12
        color: Colors.surfaceAlt
        border.width: 1
        border.color: mainInput.activeFocus ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.55) : Colors.border
        Behavior on border.color { ColorAnimation { duration: 150 } }

        TextInput {
            id: mainInput
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: addActions.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            font.family: "Rubik"
            font.weight: Font.Medium
            font.pixelSize: 13
            color: Colors.text
            selectionColor: Colors.primary
            selectedTextColor: Colors.onprimary
            rightPadding: 10
            clip: true
            cursorVisible: false
            cursorDelegate: Item {}

            onTextChanged: { if (view.active) todoCursor.pulse() }
            onCursorPositionChanged: { if (view.active) todoCursor.pulse() }
            Keys.onReturnPressed: view.submitAdd()
            Keys.onEnterPressed: view.submitAdd()
            Keys.onEscapePressed: {
                if (view.editingTaskIndex >= 0 || view.showTaskReminderPicker) {
                    view.editingTaskIndex = -1
                    view.showTaskReminderPicker = false
                } else {
                    view.requestClose()
                }
            }

            // Expanding block cursor matching LauncherView
            Item {
                id: todoCursor
                z: -1
                anchors.fill: parent
                visible: view.active && mainInput.activeFocus

                readonly property real targetX: mainInput.cursorRectangle.x
                property real leadX: targetX
                property real trailX: targetX
                property bool isTyping: false
                property bool popActive: false

                Behavior on leadX { enabled: view.active; NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
                Behavior on trailX { enabled: view.active; NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }

                function pulse(): void {
                    todoCursor.isTyping = true
                    todoCursor.popActive = true
                    tPopTimer.restart()
                    tIdleTimer.restart()
                }

                Timer { id: tPopTimer; interval: 95; repeat: false; onTriggered: todoCursor.popActive = false }
                Timer { id: tIdleTimer; interval: 480; repeat: false; onTriggered: todoCursor.isTyping = false }

                Rectangle {
                    id: tCursorRect
                    readonly property real span: Math.abs(todoCursor.leadX - todoCursor.trailX)
                    x: Math.min(todoCursor.leadX, todoCursor.trailX) + 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(7, span + (todoCursor.popActive ? 9 : 7))
                    height: todoCursor.popActive ? 19 : 17
                    radius: 3.5
                    color: Colors.primary
                    opacity: 0.90
                    Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                    SequentialAnimation on opacity {
                        running: todoCursor.visible && !todoCursor.isTyping
                        loops: Animation.Infinite
                        onRunningChanged: { if (!running) tCursorRect.opacity = 0.90 }
                        NumberAnimation { from: 0.90; to: 0.22; duration: 540; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.22; to: 0.90; duration: 540; easing.type: Easing.InOutSine }
                    }
                }
            }

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: view.tab === "reminders" ? "Remind me to..." : "Add a task..."
                font.family: "Rubik"
                font.pixelSize: 13
                color: Colors.textMuted
                opacity: 0.55
                visible: mainInput.text.length === 0
            }
        }

        Row {
            id: addActions
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            // Alarm toggle for attaching a reminder while creating a task
            Rectangle {
                visible: view.tab === "tasks"
                width: 26
                height: 26
                radius: 8
                color: view.showTaskReminderPicker
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                       : (alarmToggleHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                Behavior on color { ColorAnimation { duration: 140 } }
                HoverHandler { id: alarmToggleHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        view.editingTaskIndex = -1
                        view.showTaskReminderPicker = !view.showTaskReminderPicker
                    }
                }
                Text {
                    anchors.centerIn: parent
                    text: "\ue855"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 16
                    font.variableAxes: ({ "FILL": view.showTaskReminderPicker ? 1 : 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                    color: view.showTaskReminderPicker ? Colors.primary : Colors.textMuted
                }
            }

            // Add button
            Rectangle {
                width: 26
                height: 26
                radius: 8
                color: mainInput.text.trim().length > 0
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.24)
                       : "transparent"
                Behavior on color { ColorAnimation { duration: 140 } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.submitAdd()
                }
                Text {
                    anchors.centerIn: parent
                    text: "\ue145"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 18
                    color: mainInput.text.trim().length > 0 ? Colors.primary : Colors.textMuted
                }
            }
        }
    }

    // Collapsible reminder preset & custom time picker row
    Item {
        id: pickerWrap
        anchors.top: addBox.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: view.pickerH
        clip: true
        opacity: view.pickerH > 0 ? 1 : 0
        visible: opacity > 0

        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.InOutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Row {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2
            spacing: 5

            Repeater {
                model: view.presets
                delegate: Rectangle {
                    id: chip
                    required property string modelData
                    readonly property bool chosen: customTimeInput.text.trim().length === 0 && view.selectedPreset === chip.modelData
                    height: 24
                    width: chipLbl.implicitWidth + 14
                    radius: 12
                    color: chip.chosen
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                           : Colors.surfaceAlt
                    border.width: 1
                    border.color: chip.chosen ? Colors.primary : Colors.border
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    Text {
                        id: chipLbl
                        anchors.centerIn: parent
                        text: "+" + chip.modelData
                        font.family: "Gabarito"
                        font.weight: Font.Bold
                        font.pixelSize: 10
                        color: chip.chosen ? Colors.primary : Colors.textMuted
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.selectedPreset = chip.modelData
                            customTimeInput.text = ""
                            if (view.editingTaskIndex >= 0)
                                view.setTaskReminder(view.editingTaskIndex, view.parseDueTime(chip.modelData))
                        }
                    }
                }
            }

            // Custom time box (e.g. "10m", "2h", "18:30")
            Rectangle {
                height: 24
                width: Math.max(54, parent.width - 5 * 38 - 25)
                anchors.verticalCenter: parent.verticalCenter
                radius: 12
                color: Colors.background
                border.width: 1
                border.color: customTimeInput.activeFocus ? Colors.primary : Colors.border

                TextInput {
                    id: customTimeInput
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "Rubik"
                    font.pixelSize: 11
                    color: Colors.text
                    clip: true
                    Keys.onReturnPressed: {
                        if (view.editingTaskIndex >= 0) {
                            const due = view.activeDueInputMs()
                            if (due > 0) view.setTaskReminder(view.editingTaskIndex, due)
                        } else {
                            view.submitAdd()
                        }
                    }
                    Keys.onEnterPressed: {
                        if (view.editingTaskIndex >= 0) {
                            const due = view.activeDueInputMs()
                            if (due > 0) view.setTaskReminder(view.editingTaskIndex, due)
                        } else {
                            view.submitAdd()
                        }
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "HH:MM / 10m"
                        font.family: "Rubik"
                        font.pixelSize: 10
                        color: Colors.textMuted
                        opacity: 0.5
                        visible: customTimeInput.text.length === 0
                    }
                }
            }
        }
    }

    // List Area (Tasks / Reminders)
    Item {
        id: listWrap
        anchors.top: pomoWrap.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerRow.top
        anchors.bottomMargin: 8
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        clip: true

        // Empty state
        Text {
            anchors.centerIn: parent
            visible: view.listCount === 0
            text: view.tab === "tasks" ? "No tasks yet — add one above" : "No reminders scheduled"
            font.family: "Rubik"
            font.pixelSize: 12
            color: Colors.textMuted
            opacity: 0.65
        }

        // Tasks List
        ListView {
            id: taskList
            anchors.fill: parent
            visible: view.tab === "tasks" && taskModel.count > 0
            spacing: 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: taskModel

            delegate: Rectangle {
                id: taskRow
                required property int index
                required property string text
                required property bool done
                required property real dueAt
                required property bool notified

                readonly property bool isEditing: view.editingTaskIndex === taskRow.index
                readonly property bool isOverdue: !taskRow.done && taskRow.dueAt > 0 && taskRow.dueAt <= view.nowMs

                width: taskList.width
                height: 42
                radius: 12
                color: taskRow.isEditing
                       ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                       : (rowHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45))
                border.width: 1
                border.color: taskRow.isEditing
                              ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.5)
                              : (rowHover.hovered ? Colors.border : "transparent")
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                HoverHandler { id: rowHover }

                // Check circle
                Rectangle {
                    id: checkBtn
                    anchors.left: parent.left
                    anchors.leftMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    width: 19
                    height: 19
                    radius: 9.5
                    color: taskRow.done ? Colors.primary : "transparent"
                    border.width: 1.5
                    border.color: taskRow.done ? Colors.primary : (checkHover.hovered ? Colors.primary : Colors.textMuted)
                    scale: checkHover.hovered ? 1.08 : 1.0
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    HoverHandler { id: checkHover }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.toggleTaskDone(taskRow.index)
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "\ue5ca"
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 13
                        color: Colors.onprimary
                        opacity: taskRow.done ? 1 : 0
                        scale: taskRow.done ? 1.0 : 0.4
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                    }
                }

                // Task text
                Text {
                    id: taskLbl
                    anchors.left: checkBtn.right
                    anchors.leftMargin: 10
                    anchors.right: taskRight.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: taskRow.text
                    font.family: "Rubik"
                    font.weight: taskRow.done ? Font.Normal : Font.Medium
                    font.pixelSize: 13
                    font.strikeout: taskRow.done
                    color: taskRow.done ? Colors.textMuted : Colors.text
                    opacity: taskRow.done ? 0.55 : 1.0
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }

                // Right side: due badge + hover alarm/delete buttons
                Row {
                    id: taskRight
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Rectangle {
                        visible: taskRow.dueAt > 0 && !taskRow.done
                        anchors.verticalCenter: parent.verticalCenter
                        height: 20
                        width: dueLbl.implicitWidth + 10
                        radius: 10
                        color: taskRow.isOverdue
                               ? Qt.rgba(0.953, 0.545, 0.659, 0.16)
                               : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)

                        Text {
                            id: dueLbl
                            anchors.centerIn: parent
                            text: view.formatDue(taskRow.dueAt, taskRow.notified)
                            font.family: "Rubik"
                            font.weight: Font.Medium
                            font.pixelSize: 10
                            color: taskRow.isOverdue ? "#f38ba8" : Colors.primary
                        }
                    }

                    // Set/clear task reminder
                    Rectangle {
                        visible: rowHover.hovered || taskRow.isEditing
                        width: 24
                        height: 24
                        radius: 8
                        color: tAlarmHover.hovered ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20) : "transparent"
                        HoverHandler { id: tAlarmHover }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton && taskRow.dueAt > 0) {
                                    view.setTaskReminder(taskRow.index, 0)
                                } else {
                                    view.showTaskReminderPicker = false
                                    view.editingTaskIndex = (view.editingTaskIndex === taskRow.index ? -1 : taskRow.index)
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: taskRow.dueAt > 0 ? "\ue856" : "\ue855"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            color: taskRow.dueAt > 0 || taskRow.isEditing ? Colors.primary : Colors.textMuted
                        }
                    }

                    // Delete task
                    Rectangle {
                        visible: rowHover.hovered
                        width: 24
                        height: 24
                        radius: 8
                        color: tDelHover.hovered ? Qt.rgba(0.953, 0.545, 0.659, 0.18) : "transparent"
                        HoverHandler { id: tDelHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.deleteTask(taskRow.index)
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "\ue5cd"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            color: tDelHover.hovered ? "#f38ba8" : Colors.textMuted
                        }
                    }
                }
            }
        }

        // Reminders List
        ListView {
            id: remList
            anchors.fill: parent
            visible: view.tab === "reminders" && reminderModel.count > 0
            spacing: 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: reminderModel

            delegate: Rectangle {
                id: remRow
                required property int index
                required property string text
                required property real dueAt
                required property bool notified

                width: remList.width
                height: 42
                radius: 12
                color: remHover.hovered ? Colors.surfaceAlt : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.45)
                border.width: 1
                border.color: remRow.notified ? "transparent" : (remHover.hovered ? Colors.border : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.25))
                Behavior on color { ColorAnimation { duration: 140 } }

                HoverHandler { id: remHover }

                Text {
                    id: remIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: remRow.notified ? "\ue7f6" : "\ue7f4"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 17
                    font.variableAxes: ({ "FILL": remRow.notified ? 0 : 1, "GRAD": 0, "opsz": 20, "wght": 600 })
                    color: remRow.notified ? Colors.textMuted : Colors.primary
                }

                Text {
                    anchors.left: remIcon.right
                    anchors.leftMargin: 10
                    anchors.right: remRight.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: remRow.text
                    font.family: "Rubik"
                    font.weight: remRow.notified ? Font.Normal : Font.Medium
                    font.pixelSize: 13
                    color: remRow.notified ? Colors.textMuted : Colors.text
                    opacity: remRow.notified ? 0.6 : 1.0
                }

                Row {
                    id: remRight
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 20
                        width: remDueLbl.implicitWidth + 10
                        radius: 10
                        color: remRow.notified
                               ? Qt.rgba(1, 1, 1, 0.06)
                               : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                        Text {
                            id: remDueLbl
                            anchors.centerIn: parent
                            text: view.formatDue(remRow.dueAt, remRow.notified)
                            font.family: "Rubik"
                            font.weight: Font.Medium
                            font.pixelSize: 10
                            color: remRow.notified ? Colors.textMuted : Colors.primary
                        }
                    }

                    Rectangle {
                        visible: remHover.hovered
                        width: 24
                        height: 24
                        radius: 8
                        color: rDelHover.hovered ? Qt.rgba(0.953, 0.545, 0.659, 0.18) : "transparent"
                        HoverHandler { id: rDelHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.deleteReminder(remRow.index)
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "\ue5cd"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            color: rDelHover.hovered ? "#f38ba8" : Colors.textMuted
                        }
                    }
                }
            }
        }
    }

    // Footer
    Item {
        id: footerRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.bottomMargin: 10
        height: 18

        Text {
            visible: view.tab === "tasks" && view.completedTaskCount > 0
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Clear completed (" + view.completedTaskCount + ")"
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 11
            color: clearHover.hovered ? "#f38ba8" : Colors.textMuted
            Behavior on color { ColorAnimation { duration: 140 } }
            HoverHandler { id: clearHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: view.clearCompleted()
            }
        }

        Text {
            visible: view.tab === "reminders" || view.editingTaskIndex >= 0
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: view.editingTaskIndex >= 0 ? "Pick time · Right-click bell to clear" : "e.g. 5m, 1h30m, or 18:30"
            font.family: "Rubik"
            font.pixelSize: 10
            color: Colors.textMuted
            opacity: 0.7
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "Esc close"
            font.family: "Gabarito"
            font.weight: Font.Bold
            font.pixelSize: 11
            color: Colors.textMuted
            opacity: 0.65
        }
    }
}
