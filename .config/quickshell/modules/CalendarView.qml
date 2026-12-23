pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    readonly property real cardW: 336
    readonly property real cardH: 320
    readonly property real cellW: 42
    readonly property real cellH: 34

    SystemClock {
        id: clock
        precision: SystemClock.Hours
    }

    readonly property int todayYear: clock.date.getFullYear()
    readonly property int todayMonth: clock.date.getMonth()
    readonly property int todayDay: clock.date.getDate()

    property int displayYear: view.todayYear
    property int displayMonth: view.todayMonth
    property int selectedDay: view.todayDay
    property bool hasCustomSelection: false

    // Shared state consumed by CalendarEventsPopout sibling in IslandOverlay
    property var events: []
    property bool hasIcs: false
    property int icsCount: 0
    property bool eventsOpen: false
    property string eventDateKey: ""
    property string drawerSide: "bottom" // "left" | "right" | "bottom"
    property int eventRow: 3
    property bool addFormOpen: false
    property bool icsFormOpen: false
    property bool syncing: false

    property real wheelAccum: 0
    property real gridSlideX: 0
    property real gridOpacity: 1

    readonly property bool isCurrentMonth: view.displayYear === view.todayYear && view.displayMonth === view.todayMonth

    readonly property string ctlScript:
        "s=\"$HOME/.config/quickshell/scripts/calendar-events.py\"; [ -f \"$s\" ] || s=\"$HOME/dotfiles/.config/quickshell/scripts/calendar-events.py\"; exec python3 \"$s\" \"$@\""

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var shortMonths: [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]
    readonly property var fullWeekDays: [
        "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"
    ]
    readonly property var weekDays: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

    readonly property var eventsByDate: {
        const map = ({})
        const list = view.events || []
        for (let i = 0; i < list.length; i++) {
            const ev = list[i]
            const key = String(ev.date || "")
            if (!key)
                continue
            if (!map[key])
                map[key] = []
            map[key].push(ev)
        }
        return map
    }

    readonly property var selectedDayEvents: {
        if (!view.eventDateKey)
            return []
        return view.eventsByDate[view.eventDateKey] || []
    }

    readonly property string selectedDateLabel: {
        if (!view.eventDateKey)
            return ""
        const parts = view.eventDateKey.split("-")
        if (parts.length !== 3)
            return view.eventDateKey
        const y = Number(parts[0])
        const m = Number(parts[1]) - 1
        const d = Number(parts[2])
        const dt = new Date(y, m, d)
        return view.fullWeekDays[dt.getDay()].substring(0, 3) + ", " + view.shortMonths[m] + " " + d
    }

    readonly property var calendarCells: {
        const y = view.displayYear
        const m = view.displayMonth
        const firstDayOfWeek = new Date(y, m, 1).getDay()
        const daysInMonth = new Date(y, m + 1, 0).getDate()
        const daysInPrevMonth = new Date(y, m, 0).getDate()

        const cells = []
        for (let i = 0; i < 42; i++) {
            const offset = i - firstDayOfWeek
            if (offset < 0) {
                const pm = m === 0 ? 11 : m - 1
                const py = m === 0 ? y - 1 : y
                cells.push({
                    year: py,
                    month: pm,
                    day: daysInPrevMonth + offset + 1,
                    inMonth: false,
                    col: i % 7,
                    row: Math.floor(i / 7)
                })
            } else if (offset >= daysInMonth) {
                const nm = m === 11 ? 0 : m + 1
                const ny = m === 11 ? y + 1 : y
                cells.push({
                    year: ny,
                    month: nm,
                    day: offset - daysInMonth + 1,
                    inMonth: false,
                    col: i % 7,
                    row: Math.floor(i / 7)
                })
            } else {
                cells.push({
                    year: y,
                    month: m,
                    day: offset + 1,
                    inMonth: true,
                    col: i % 7,
                    row: Math.floor(i / 7)
                })
            }
        }
        return cells
    }

    function sideForCol(col: int): string {
        if (col <= 1)
            return "left"
        if (col >= 5)
            return "right"
        return "bottom"
    }

    function dateKey(y: int, mZeroBased: int, d: int): string {
        const mm = String(mZeroBased + 1).padStart(2, "0")
        const dd = String(d).padStart(2, "0")
        return String(y) + "-" + mm + "-" + dd
    }

    function runEventsCmd(args: var): void {
        const cmd = ["/bin/sh", "-c", view.ctlScript, "qs-cal"]
        for (let i = 0; i < args.length; i++)
            cmd.push(String(args[i]))
        eventsProc.command = cmd
        eventsProc.running = false
        eventsProc.running = true
    }

    function loadMonthEvents(): void {
        view.runEventsCmd(["list", view.displayYear, view.displayMonth + 1])
    }

    function syncIcsEvents(): void {
        view.syncing = true
        view.runEventsCmd(["sync", view.displayYear, view.displayMonth + 1])
    }

    function addLocalEvent(rawTitle: string, rawTime: string): void {
        const title = String(rawTitle || "").trim()
        const tm = String(rawTime || "").trim()
        if (!title || !view.eventDateKey)
            return
        view.addFormOpen = false
        view.runEventsCmd(["add", view.eventDateKey, title, tm])
        view.forceActiveFocus()
    }

    function deleteLocalEvent(evId: string): void {
        if (!evId)
            return
        view.runEventsCmd(["delete", evId, view.displayYear, view.displayMonth + 1])
    }

    function saveIcsUrl(rawUrl: string): void {
        const url = String(rawUrl || "").trim()
        view.icsFormOpen = false
        view.syncing = url.length > 0
        view.runEventsCmd(["set-ics", url, view.displayYear, view.displayMonth + 1])
        view.forceActiveFocus()
    }

    function closeEvents(): void {
        view.eventsOpen = false
        view.addFormOpen = false
        view.icsFormOpen = false
        view.forceActiveFocus()
    }

    function openEventsForDate(y: int, mZeroBased: int, d: int, col: int, row: int): void {
        const key = view.dateKey(y, mZeroBased, d)
        if (view.eventsOpen && view.eventDateKey === key) {
            view.closeEvents()
            return
        }
        view.drawerSide = view.sideForCol(col)
        view.eventRow = row
        view.eventDateKey = key
        view.eventsOpen = true
        view.addFormOpen = false
        view.icsFormOpen = false
    }

    function resetToToday(): void {
        view.displayYear = view.todayYear
        view.displayMonth = view.todayMonth
        view.selectedDay = view.todayDay
        view.hasCustomSelection = false
        view.eventsOpen = false
        view.drawerSide = "bottom"
        view.addFormOpen = false
        view.icsFormOpen = false
        view.eventDateKey = view.dateKey(view.todayYear, view.todayMonth, view.todayDay)
        view.wheelAccum = 0
        monthFlipAnim.stop()
        view.gridSlideX = 0
        view.gridOpacity = 1
        view.loadMonthEvents()
    }

    function focusDefault(): void {
        view.forceActiveFocus()
    }

    function playMonthSlide(dir: int): void {
        monthFlipAnim.stop()
        view.gridSlideX = dir > 0 ? 22 : -22
        view.gridOpacity = 0.25
        monthFlipAnim.start()
    }

    function stepMonth(delta: int): void {
        if (delta === 0)
            return
        let m = view.displayMonth + delta
        let y = view.displayYear
        while (m < 0) {
            m += 12
            y -= 1
        }
        while (m > 11) {
            m -= 12
            y += 1
        }
        view.displayYear = y
        view.displayMonth = m
        view.hasCustomSelection = false
        view.playMonthSlide(delta)
        view.loadMonthEvents()
    }

    function jumpToToday(): void {
        if (view.isCurrentMonth && view.selectedDay === view.todayDay) {
            view.hasCustomSelection = false
            if (view.eventsOpen) {
                view.eventDateKey = view.dateKey(view.todayYear, view.todayMonth, view.todayDay)
                const dow = new Date(view.todayYear, view.todayMonth, view.todayDay).getDay()
                const firstDow = new Date(view.todayYear, view.todayMonth, 1).getDay()
                view.drawerSide = view.sideForCol(dow)
                view.eventRow = Math.floor((firstDow + view.todayDay - 1) / 7)
            }
            return
        }
        const wasFuture = (view.displayYear > view.todayYear)
            || (view.displayYear === view.todayYear && view.displayMonth > view.todayMonth)
        view.displayYear = view.todayYear
        view.displayMonth = view.todayMonth
        view.selectedDay = view.todayDay
        view.hasCustomSelection = false
        if (view.eventsOpen) {
            view.eventDateKey = view.dateKey(view.todayYear, view.todayMonth, view.todayDay)
            const dow = new Date(view.todayYear, view.todayMonth, view.todayDay).getDay()
            const firstDow = new Date(view.todayYear, view.todayMonth, 1).getDay()
            view.drawerSide = view.sideForCol(dow)
            view.eventRow = Math.floor((firstDow + view.todayDay - 1) / 7)
        }
        view.playMonthSlide(wasFuture ? -1 : 1)
        view.loadMonthEvents()
    }

    function handleWheel(wheel): void {
        const dx = wheel.angleDelta.x
        const dy = wheel.angleDelta.y
        const primary = Math.abs(dy) >= Math.abs(dx) ? dy : dx
        view.wheelAccum += primary
        if (Math.abs(view.wheelAccum) >= 90) {
            view.stepMonth(view.wheelAccum > 0 ? -1 : 1)
            view.wheelAccum = 0
        }
    }

    Process {
        id: eventsProc
        stdout: StdioCollector {
            onStreamFinished: {
                view.syncing = false
                try {
                    const parsed = JSON.parse(text)
                    if (parsed && Array.isArray(parsed.events))
                        view.events = parsed.events
                    view.hasIcs = !!parsed.hasIcs
                    view.icsCount = Number(parsed.icsCount || 0)
                } catch (e) {}
            }
        }
    }

    ParallelAnimation {
        id: monthFlipAnim
        NumberAnimation {
            target: view
            property: "gridSlideX"
            to: 0
            duration: 240
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: view
            property: "gridOpacity"
            to: 1.0
            duration: 190
            easing.type: Easing.OutCubic
        }
    }

    Keys.onLeftPressed: view.stepMonth(-1)
    Keys.onRightPressed: view.stepMonth(1)
    Keys.onEscapePressed: {
        if (view.eventsOpen)
            view.closeEvents()
        else
            view.requestClose()
    }
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_H || event.key === Qt.Key_PageUp) {
            view.stepMonth(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_L || event.key === Qt.Key_PageDown) {
            view.stepMonth(1)
            event.accepted = true
        } else if (event.key === Qt.Key_T || event.key === Qt.Key_Home) {
            view.jumpToToday()
            event.accepted = true
        }
    }

    // Header: Month Year + Today chip + Prev/Next arrows + Esc hint
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 15
        anchors.leftMargin: 18
        anchors.rightMargin: 16
        height: 26

        MouseArea {
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: view.requestClose()
        }

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.monthNames[view.displayMonth] + " " + view.displayYear
                font.family: "Gabarito"
                font.weight: Font.ExtraBold
                font.pixelSize: 16
                color: Colors.secondary
            }

            Rectangle {
                id: todayChip
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool showChip: !view.isCurrentMonth || (view.hasCustomSelection && view.selectedDay !== view.todayDay)
                width: todayChipText.implicitWidth + 14
                height: 20
                radius: 10
                opacity: showChip ? 1.0 : 0.0
                scale: showChip ? 1.0 : 0.85
                visible: opacity > 0
                color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, todayChipHover.hovered ? 0.28 : 0.16)
                border.width: 1
                border.color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.55)
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale   { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on color   { ColorAnimation { duration: 140 } }

                HoverHandler { id: todayChipHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.jumpToToday()
                }

                Text {
                    id: todayChipText
                    anchors.centerIn: parent
                    text: "Today"
                    font.family: "Rubik"
                    font.weight: Font.Medium
                    font.pixelSize: 10
                    color: Colors.primary
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            Repeater {
                model: [
                    { delta: -1, icon: "\ue5cb" },
                    { delta:  1, icon: "\ue5cc" }
                ]

                delegate: Rectangle {
                    id: navBtn
                    required property var modelData
                    width: 24
                    height: 24
                    radius: 12
                    color: navHover.hovered
                           ? Colors.surfaceAlt
                           : Qt.rgba(Colors.surfaceAlt.r, Colors.surfaceAlt.g, Colors.surfaceAlt.b, 0.55)
                    border.width: 1
                    border.color: navHover.hovered ? Colors.primary : Colors.border
                    scale: navMouse.pressed ? 0.92 : 1.0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                    HoverHandler { id: navHover }
                    MouseArea {
                        id: navMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.stepMonth(navBtn.modelData.delta)
                    }

                    Text {
                        anchors.centerIn: parent
                        text: navBtn.modelData.icon
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 16
                        font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                        color: navHover.hovered ? Colors.primary : Colors.secondary
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 3
                text: "Esc"
                font.family: "Rubik"
                font.pixelSize: 11
                color: Colors.textMuted
            }
        }
    }

    // Weekday headers
    Row {
        id: weekRow
        anchors.top: headerRow.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 0

        Repeater {
            model: view.weekDays

            delegate: Item {
                id: weekCell
                required property int index
                required property string modelData
                width: view.cellW
                height: 20

                Text {
                    anchors.centerIn: parent
                    text: weekCell.modelData
                    font.family: "Gabarito"
                    font.weight: Font.DemiBold
                    font.pixelSize: 11
                    color: (weekCell.index === 0 || weekCell.index === 6)
                           ? Qt.rgba(Colors.textMuted.r, Colors.textMuted.g, Colors.textMuted.b, 0.65)
                           : Colors.textMuted
                }
            }
        }
    }

    // Smooth sliding 6x7 day grid
    Item {
        id: gridContainer
        anchors.top: weekRow.bottom
        anchors.topMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: view.cellW * 7
        height: view.cellH * 6
        clip: true

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: (wheel) => view.handleWheel(wheel)
        }

        Grid {
            id: dayGrid
            columns: 7
            rows: 6
            x: view.gridSlideX
            opacity: view.gridOpacity

            Repeater {
                model: view.calendarCells

                delegate: Item {
                    id: dayCell
                    required property var modelData
                    readonly property string cellKey: view.dateKey(modelData.year, modelData.month, modelData.day)
                    readonly property var dayEvs: view.eventsByDate[cellKey] || []
                    readonly property bool isToday:
                        modelData.year === view.todayYear
                        && modelData.month === view.todayMonth
                        && modelData.day === view.todayDay
                    readonly property bool isSelected:
                        view.hasCustomSelection
                        && modelData.inMonth
                        && modelData.day === view.selectedDay
                    readonly property bool isEventFocused: view.eventsOpen && view.eventDateKey === cellKey
                    readonly property bool isWeekend: modelData.col === 0 || modelData.col === 6

                    width: view.cellW
                    height: view.cellH

                    Rectangle {
                        anchors.centerIn: parent
                        width: 32
                        height: 30
                        radius: 10
                        color: {
                            if (dayCell.isToday)
                                return Colors.primary
                            if (dayCell.isEventFocused || dayCell.isSelected)
                                return Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22)
                            if (dayHover.hovered)
                                return Colors.surfaceAlt
                            return "transparent"
                        }
                        border.width: (dayCell.isEventFocused || dayCell.isSelected) && !dayCell.isToday ? 1 : (dayHover.hovered && !dayCell.isToday ? 1 : 0)
                        border.color: (dayCell.isEventFocused || dayCell.isSelected) ? Colors.primary : Colors.border
                        scale: dayMouse.pressed ? 0.90 : (dayHover.hovered && !dayCell.isToday ? 1.04 : 1.0)
                        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                    }

                    HoverHandler { id: dayHover }
                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            if (!dayCell.modelData.inMonth) {
                                const cur = view.displayYear * 12 + view.displayMonth
                                const nxt = dayCell.modelData.year * 12 + dayCell.modelData.month
                                view.displayYear = dayCell.modelData.year
                                view.displayMonth = dayCell.modelData.month
                                view.selectedDay = dayCell.modelData.day
                                view.hasCustomSelection = true
                                view.playMonthSlide(nxt > cur ? 1 : -1)
                                view.loadMonthEvents()
                            } else {
                                view.selectedDay = dayCell.modelData.day
                                view.hasCustomSelection = !dayCell.isToday
                            }

                            if (mouse.button === Qt.RightButton) {
                                view.openEventsForDate(
                                    dayCell.modelData.year,
                                    dayCell.modelData.month,
                                    dayCell.modelData.day,
                                    dayCell.modelData.col,
                                    dayCell.modelData.row
                                )
                            } else if (view.eventsOpen) {
                                view.drawerSide = view.sideForCol(dayCell.modelData.col)
                                view.eventRow = dayCell.modelData.row
                                view.eventDateKey = view.dateKey(dayCell.modelData.year, dayCell.modelData.month, dayCell.modelData.day)
                                view.addFormOpen = false
                                view.icsFormOpen = false
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: dayCell.dayEvs.length > 0 ? -2 : 0
                        text: dayCell.modelData.day
                        font.family: "Rubik"
                        font.weight: dayCell.isToday ? Font.Bold : ((dayCell.isSelected || dayCell.isEventFocused) ? Font.Medium : Font.Normal)
                        font.pixelSize: 12
                        color: {
                            if (dayCell.isToday)
                                return Colors.onprimary
                            if (dayCell.isEventFocused || dayCell.isSelected)
                                return Colors.primary
                            if (!dayCell.modelData.inMonth)
                                return Qt.rgba(Colors.textMuted.r, Colors.textMuted.g, Colors.textMuted.b, 0.32)
                            if (dayCell.isWeekend)
                                return Colors.secondary
                            return Colors.text
                        }
                        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        spacing: 2
                        visible: dayCell.dayEvs.length > 0

                        Repeater {
                            model: Math.min(3, dayCell.dayEvs.length)
                            delegate: Rectangle {
                                id: evDot
                                required property int index
                                width: 4
                                height: 4
                                radius: 2
                                color: dayCell.isToday
                                    ? Colors.onprimary
                                    : String((dayCell.dayEvs[evDot.index] && dayCell.dayEvs[evDot.index].color) || Colors.primary)
                                opacity: dayCell.modelData.inMonth ? 0.95 : 0.4
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        anchors.top: gridContainer.bottom
        anchors.topMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: view.eventsOpen ? 0.45 : 0.65
        text: "Right-click a date for events"
        font.family: "Rubik"
        font.pixelSize: 10
        color: Colors.textMuted
    }
}
