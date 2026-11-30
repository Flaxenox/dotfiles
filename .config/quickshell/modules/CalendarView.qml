pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ".."

Item {
    id: view

    required property bool active
    signal requestClose()

    readonly property real cardW: 320
    readonly property real cardH: 306
    readonly property real cellW: 40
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

    property real wheelAccum: 0
    property real gridSlideX: 0
    property real gridOpacity: 1

    readonly property bool isCurrentMonth: view.displayYear === view.todayYear && view.displayMonth === view.todayMonth

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var weekDays: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

    readonly property var calendarCells: {
        const y = view.displayYear
        const m = view.displayMonth
        const firstDayOfWeek = new Date(y, m, 1).getDay() // 0 = Sun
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
                    col: i % 7
                })
            } else if (offset >= daysInMonth) {
                const nm = m === 11 ? 0 : m + 1
                const ny = m === 11 ? y + 1 : y
                cells.push({
                    year: ny,
                    month: nm,
                    day: offset - daysInMonth + 1,
                    inMonth: false,
                    col: i % 7
                })
            } else {
                cells.push({
                    year: y,
                    month: m,
                    day: offset + 1,
                    inMonth: true,
                    col: i % 7
                })
            }
        }
        return cells
    }

    function resetToToday(): void {
        view.displayYear = view.todayYear
        view.displayMonth = view.todayMonth
        view.selectedDay = view.todayDay
        view.hasCustomSelection = false
        view.wheelAccum = 0
        monthFlipAnim.stop()
        view.gridSlideX = 0
        view.gridOpacity = 1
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
    }

    function jumpToToday(): void {
        if (view.isCurrentMonth && view.selectedDay === view.todayDay) {
            view.hasCustomSelection = false
            return
        }
        const wasFuture = (view.displayYear > view.todayYear)
            || (view.displayYear === view.todayYear && view.displayMonth > view.todayMonth)
        view.displayYear = view.todayYear
        view.displayMonth = view.todayMonth
        view.selectedDay = view.todayDay
        view.hasCustomSelection = false
        view.playMonthSlide(wasFuture ? -1 : 1)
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
    Keys.onEscapePressed: view.requestClose()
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

    // Right-clicking anywhere on the calendar closes it (mirrors pill right-click toggle)
    TapHandler {
        acceptedButtons: Qt.RightButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onTapped: view.requestClose()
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

        // Clicking empty header/title area also closes the calendar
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

            // Quick "Today" return pill when viewing another month or custom day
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

    // Smooth sliding 6x7 day grid (supports wheel scroll + day selection)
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
                    readonly property bool isToday:
                        modelData.year === view.todayYear
                        && modelData.month === view.todayMonth
                        && modelData.day === view.todayDay
                    readonly property bool isSelected:
                        view.hasCustomSelection
                        && modelData.inMonth
                        && modelData.day === view.selectedDay
                    readonly property bool isWeekend: modelData.col === 0 || modelData.col === 6

                    width: view.cellW
                    height: view.cellH

                    Rectangle {
                        anchors.centerIn: parent
                        width: 30
                        height: 28
                        radius: 10
                        color: {
                            if (dayCell.isToday)
                                return Colors.primary
                            if (dayCell.isSelected)
                                return Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.20)
                            if (dayHover.hovered)
                                return Colors.surfaceAlt
                            return "transparent"
                        }
                        border.width: dayCell.isSelected && !dayCell.isToday ? 1 : (dayHover.hovered && !dayCell.isToday ? 1 : 0)
                        border.color: dayCell.isSelected ? Colors.primary : Colors.border
                        scale: dayMouse.pressed ? 0.90 : (dayHover.hovered && !dayCell.isToday ? 1.04 : 1.0)
                        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                    }

                    HoverHandler { id: dayHover }
                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!dayCell.modelData.inMonth) {
                                const cur = view.displayYear * 12 + view.displayMonth
                                const nxt = dayCell.modelData.year * 12 + dayCell.modelData.month
                                view.displayYear = dayCell.modelData.year
                                view.displayMonth = dayCell.modelData.month
                                view.selectedDay = dayCell.modelData.day
                                view.hasCustomSelection = true
                                view.playMonthSlide(nxt > cur ? 1 : -1)
                            } else {
                                view.selectedDay = dayCell.modelData.day
                                view.hasCustomSelection = !dayCell.isToday
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: dayCell.modelData.day
                        font.family: "Rubik"
                        font.weight: dayCell.isToday ? Font.Bold : (dayCell.isSelected ? Font.Medium : Font.Normal)
                        font.pixelSize: 12
                        color: {
                            if (dayCell.isToday)
                                return Colors.onprimary
                            if (dayCell.isSelected)
                                return Colors.primary
                            if (!dayCell.modelData.inMonth)
                                return Qt.rgba(Colors.textMuted.r, Colors.textMuted.g, Colors.textMuted.b, 0.32)
                            if (dayCell.isWeekend)
                                return Colors.secondary
                            return Colors.text
                        }
                        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }
    }
}
