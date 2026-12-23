pragma ComponentBehavior: Bound
import QtQuick
import ".."

Item {
    id: pop

    required property var calView
    required property Item anchorCard
    required property bool calendarActive

    readonly property bool open: pop.calendarActive && pop.calView && pop.calView.eventsOpen
    readonly property string dateKey: (pop.calView && pop.calView.eventDateKey) || ""
    readonly property string side: (pop.calView && pop.calView.drawerSide) || "bottom"
    readonly property var evs: (pop.calView && pop.calView.selectedDayEvents) || []
    readonly property bool showAdd: !!(pop.calView && pop.calView.addFormOpen)
    readonly property bool showIcs: !!(pop.calView && pop.calView.icsFormOpen)
    readonly property bool hasIcs: !!(pop.calView && pop.calView.hasIcs)
    readonly property bool syncing: !!(pop.calView && pop.calView.syncing)
    readonly property int rowIdx: pop.calView ? Number(pop.calView.eventRow) : 3
    readonly property color bodyColor: "#1e2019"

    readonly property int pad: 10
    readonly property real filletR: 14
    readonly property real headerH: 24
    readonly property real formH: (pop.showAdd || pop.showIcs) ? 36 : 0
    readonly property real listH: {
        const n = pop.evs.length
        if (n === 0)
            return 38
        return Math.min(214, n * 42 + Math.max(0, n - 1) * 5)
    }

    property real fittedW: 210

    TextMetrics {
        id: titleM
        font.family: "Rubik"
        font.weight: Font.Medium
        font.pixelSize: 12
    }
    TextMetrics {
        id: subM
        font.family: "Rubik"
        font.pixelSize: 10
    }
    TextMetrics {
        id: headM
        font.family: "Gabarito"
        font.weight: Font.Bold
        font.pixelSize: 13
    }

    function recalcWidth(): void {
        let maxRow = 0
        const list = pop.evs
        for (let i = 0; i < list.length; i++) {
            const ev = list[i]
            titleM.text = String(ev.title || "")
            subM.text = (String(ev.time || "").length > 0 ? String(ev.time) : "All day")
                + (String(ev.note || "").length > 0 ? ("  ·  " + String(ev.note)) : "")
            const badgeW = String(ev.source || "") === "local" ? 28 : 44
            const rw = 16 + Math.max(titleM.advanceWidth, subM.advanceWidth) + 8 + badgeW + 8
            if (rw > maxRow)
                maxRow = rw
        }
        if (list.length === 0)
            maxRow = 152
        headM.text = (pop.calView && pop.calView.selectedDateLabel) || "Events"
        const minHead = 20 + headM.advanceWidth + (list.length > 0 ? 24 : 0) + (pop.hasIcs ? 98 : 74)
        const minForm = (pop.showAdd || pop.showIcs) ? 236 : 0
        const maxSide = pop.side === "bottom" ? (pop.anchorCard.width - 48) : 320
        pop.fittedW = Math.ceil(Math.max(176, Math.min(maxSide, Math.max(maxRow, minHead, minForm))) + pop.pad * 2)
    }

    onEvsChanged: pop.recalcWidth()
    onSideChanged: {
        pop.recalcWidth()
        if (pop.open)
            pop.replayGrow()
    }
    onDateKeyChanged: {
        pop.recalcWidth()
        eventsScroll.contentY = 0
        if (pop.open)
            pop.replayGrow()
    }
    onHasIcsChanged: pop.recalcWidth()
    onShowAddChanged: {
        pop.recalcWidth()
        if (pop.showAdd)
            Qt.callLater(() => addTitleInput.forceActiveFocus())
    }
    onShowIcsChanged: {
        pop.recalcWidth()
        if (pop.showIcs)
            Qt.callLater(() => icsUrlInput.forceActiveFocus())
    }
    onOpenChanged: {
        if (pop.open) {
            pop.recalcWidth()
            eventsScroll.contentY = 0
            pop.replayGrow()
        } else {
            growAnim.stop()
            shrinkAnim.restart()
        }
    }

    function replayGrow(): void {
        shrinkAnim.stop()
        growAnim.stop()
        pop.grow = 0.0
        growAnim.start()
    }

    NumberAnimation {
        id: growAnim
        target: pop
        property: "grow"
        from: 0.0
        to: 1.0
        duration: 210
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: shrinkAnim
        target: pop
        property: "grow"
        to: 0.0
        duration: 140
        easing.type: Easing.InCubic
    }

    readonly property real boxW: pop.fittedW
    readonly property real boxH: pop.pad + pop.headerH + 8 + (pop.formH > 0 ? (pop.formH + 7) : 0) + pop.listH + pop.pad
    readonly property real rowCenterY: 77 + pop.rowIdx * 34 + 17

    // Flush against the calendar edge (1px overlap merges borders cleanly)
    readonly property real targetX: {
        if (pop.side === "left")
            return pop.anchorCard.x - pop.boxW + 1
        if (pop.side === "right")
            return pop.anchorCard.x + pop.anchorCard.width - 1
        return pop.anchorCard.x + (pop.anchorCard.width - pop.boxW) / 2
    }
    readonly property real targetY: {
        if (pop.side === "bottom")
            return pop.anchorCard.y + pop.anchorCard.height - 1
        const desired = pop.anchorCard.y + pop.rowCenterY - pop.boxH / 2
        const minY = pop.anchorCard.y + 24
        const maxY = Math.max(minY, pop.anchorCard.y + pop.anchorCard.height - pop.boxH - 24)
        return Math.max(minY, Math.min(maxY, desired))
    }

    // Only draw concave corner fillets when they clear the calendar's rounded corner
    readonly property bool showTopSideFillet: (pop.side === "left" || pop.side === "right") && (pop.targetY - pop.anchorCard.y >= 24 + pop.filletR - 2)
    readonly property bool showBotSideFillet: (pop.side === "left" || pop.side === "right") && ((pop.anchorCard.y + pop.anchorCard.height) - (pop.targetY + pop.boxH) >= 24 + pop.filletR - 2)
    readonly property bool showLeftBotFillet: pop.side === "bottom" && (pop.targetX - pop.anchorCard.x >= 24 + pop.filletR - 2)
    readonly property bool showRightBotFillet: pop.side === "bottom" && ((pop.anchorCard.x + pop.anchorCard.width) - (pop.targetX + pop.boxW) >= 24 + pop.filletR - 2)

    // Smooth expansion out from the calendar edge (NO sliding across from side to side!)
    property real grow: 0.0

    x: pop.targetX
    y: pop.targetY
    width: pop.boxW
    height: pop.boxH
    visible: pop.grow > 0.01
    opacity: 1.0

    // Clip expanding arm smoothly along the growth axis from the calendar seam
    Item {
        id: armClip
        anchors.fill: parent
        clip: true

        readonly property real scaleW: (pop.side === "left" || pop.side === "right") ? pop.grow : 1.0
        readonly property real scaleH: pop.side === "bottom" ? pop.grow : 1.0

        // Arm background extending out from the calendar
        Item {
            id: armFrame
            width: pop.boxW * armClip.scaleW
            height: pop.boxH * armClip.scaleH
            x: pop.side === "left" ? (pop.boxW - width) : 0
            y: 0

            // Main arm fill with rounded outer corners only — exact same color as calendar card
            Rectangle {
                id: armBody
                anchors.fill: parent
                color: pop.bodyColor
                border.width: 1
                border.color: Colors.border
                topLeftRadius: pop.side === "left" ? 18 : 0
                bottomLeftRadius: (pop.side === "left" || pop.side === "bottom") ? 18 : 0
                topRightRadius: pop.side === "right" ? 18 : 0
                bottomRightRadius: (pop.side === "right" || pop.side === "bottom") ? 18 : 0
            }

            // Swallow clicks inside the arm so backdrop never closes the calendar
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: {}
            }

            // Content pinned to the outer edge as the arm grows
            Item {
                width: pop.boxW
                height: pop.boxH
                x: pop.side === "left" ? 0 : (parent.width - pop.boxW)
                y: pop.side === "bottom" ? (parent.height - pop.boxH) : 0
                opacity: Math.max(0, Math.min(1, (pop.grow - 0.25) / 0.75))

                // Header
                Item {
                    id: evHeader
                    anchors.top: parent.top
                    anchors.topMargin: pop.pad
                    anchors.left: parent.left
                    anchors.leftMargin: pop.pad
                    anchors.right: parent.right
                    anchors.rightMargin: pop.pad
                    height: pop.headerH

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\ue878"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 15
                            color: Colors.primary
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (pop.calView && pop.calView.selectedDateLabel) || ""
                            font.family: "Gabarito"
                            font.weight: Font.Bold
                            font.pixelSize: 13
                            color: Colors.text
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: pop.evs.length > 0
                            height: 16
                            width: cntLbl.implicitWidth + 9
                            radius: 8
                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                            Text {
                                id: cntLbl
                                anchors.centerIn: parent
                                text: String(pop.evs.length)
                                font.family: "Rubik"
                                font.weight: Font.Bold
                                font.pixelSize: 10
                                color: Colors.primary
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Rectangle {
                            width: 22; height: 22; radius: 7
                            color: pop.showAdd ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22) : (addHover.hovered ? Colors.surfaceAlt : "transparent")
                            border.width: pop.showAdd ? 1 : 0
                            border.color: Colors.primary
                            HoverHandler { id: addHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pop.calView.icsFormOpen = false
                                    pop.calView.addFormOpen = !pop.calView.addFormOpen
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\ue145"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 15
                                color: pop.showAdd ? Colors.primary : Colors.textMuted
                            }
                        }

                        Rectangle {
                            width: 22; height: 22; radius: 7
                            color: pop.showIcs ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.22) : (icsHover.hovered ? Colors.surfaceAlt : "transparent")
                            border.width: pop.showIcs ? 1 : 0
                            border.color: Colors.primary
                            HoverHandler { id: icsHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pop.calView.addFormOpen = false
                                    pop.calView.icsFormOpen = !pop.calView.icsFormOpen
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\ue157"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 14
                                color: (pop.showIcs || pop.hasIcs) ? Colors.primary : Colors.textMuted
                            }
                        }

                        Rectangle {
                            visible: pop.hasIcs
                            width: 22; height: 22; radius: 7
                            color: syncHover.hovered ? Colors.surfaceAlt : "transparent"
                            HoverHandler { id: syncHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pop.calView.syncIcsEvents()
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\ue627"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 14
                                color: pop.syncing ? Colors.primary : Colors.textMuted
                            }
                        }

                        Rectangle {
                            width: 22; height: 22; radius: 7
                            color: closeHover.hovered ? Colors.surfaceAlt : "transparent"
                            HoverHandler { id: closeHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pop.calView.closeEvents()
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\ue5cd"
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 14
                                color: Colors.textMuted
                            }
                        }
                    }
                }

                // Inline Quick Add Event form
                Rectangle {
                    id: addForm
                    anchors.top: evHeader.bottom
                    anchors.topMargin: 7
                    anchors.left: parent.left
                    anchors.leftMargin: pop.pad
                    anchors.right: parent.right
                    anchors.rightMargin: pop.pad
                    height: pop.showAdd ? 36 : 0
                    visible: pop.showAdd
                    radius: 10
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Row {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4

                        TextInput {
                            id: addTitleInput
                            width: parent.width - 102
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 5
                            font.family: "Rubik"
                            font.pixelSize: 11
                            color: Colors.text
                            clip: true
                            onAccepted: {
                                pop.calView.addLocalEvent(addTitleInput.text, addTimeInput.text)
                                addTitleInput.text = ""
                                addTimeInput.text = ""
                            }
                            Keys.onEscapePressed: pop.calView.closeEvents()

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: 5
                                visible: addTitleInput.text.length === 0
                                text: "Event title..."
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: Colors.textMuted
                                opacity: 0.6
                            }
                        }

                        Rectangle {
                            width: 1
                            height: 16
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colors.border
                        }

                        TextInput {
                            id: addTimeInput
                            width: 44
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            font.family: "Rubik"
                            font.pixelSize: 11
                            color: Colors.secondary
                            clip: true
                            onAccepted: {
                                pop.calView.addLocalEvent(addTitleInput.text, addTimeInput.text)
                                addTitleInput.text = ""
                                addTimeInput.text = ""
                            }
                            Keys.onEscapePressed: pop.calView.closeEvents()

                            Text {
                                anchors.centerIn: parent
                                visible: addTimeInput.text.length === 0
                                text: "HH:MM"
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: Colors.textMuted
                                opacity: 0.55
                            }
                        }

                        Rectangle {
                            width: 42
                            height: 24
                            radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colors.primary
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pop.calView.addLocalEvent(addTitleInput.text, addTimeInput.text)
                                    addTitleInput.text = ""
                                    addTimeInput.text = ""
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "Add"
                                font.family: "Rubik"
                                font.weight: Font.Bold
                                font.pixelSize: 11
                                color: Colors.onprimary
                            }
                        }
                    }
                }

                // Inline Google Calendar .ics URL form
                Rectangle {
                    id: icsForm
                    anchors.top: evHeader.bottom
                    anchors.topMargin: 7
                    anchors.left: parent.left
                    anchors.leftMargin: pop.pad
                    anchors.right: parent.right
                    anchors.rightMargin: pop.pad
                    height: pop.showIcs ? 36 : 0
                    visible: pop.showIcs
                    radius: 10
                    color: Colors.surfaceAlt
                    border.width: 1
                    border.color: Colors.border

                    Row {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4

                        TextInput {
                            id: icsUrlInput
                            width: parent.width - 50
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 5
                            font.family: "Rubik"
                            font.pixelSize: 11
                            color: Colors.text
                            clip: true
                            onAccepted: {
                                pop.calView.saveIcsUrl(icsUrlInput.text)
                                icsUrlInput.text = ""
                            }
                            Keys.onEscapePressed: pop.calView.closeEvents()

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: 5
                                visible: icsUrlInput.text.length === 0
                                text: pop.hasIcs ? "New .ics URL (blank clears)" : "Google .ics URL"
                                font.family: "Rubik"
                                font.pixelSize: 10
                                color: Colors.textMuted
                                opacity: 0.65
                            }
                        }

                        Rectangle {
                            width: 44
                            height: 24
                            radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colors.primary
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pop.calView.saveIcsUrl(icsUrlInput.text)
                                    icsUrlInput.text = ""
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "Save"
                                font.family: "Rubik"
                                font.weight: Font.Bold
                                font.pixelSize: 11
                                color: Colors.onprimary
                            }
                        }
                    }
                }

                // Scrollable event cards
                Flickable {
                    id: eventsScroll
                    anchors.top: pop.showAdd ? addForm.bottom : (pop.showIcs ? icsForm.bottom : evHeader.bottom)
                    anchors.topMargin: 8
                    anchors.left: parent.left
                    anchors.leftMargin: pop.pad
                    anchors.right: parent.right
                    anchors.rightMargin: pop.pad
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: pop.pad
                    contentHeight: evListCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: evListCol
                        width: eventsScroll.width
                        spacing: 5

                        Repeater {
                            model: pop.evs
                            delegate: Rectangle {
                                id: evCard
                                required property var modelData
                                readonly property bool isLocal: String(evCard.modelData.source || "") === "local"

                                width: evListCol.width
                                height: 42
                                radius: 11
                                color: Colors.surfaceAlt
                                border.width: 1
                                border.color: Colors.border

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 7
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 4
                                    height: 24
                                    radius: 2
                                    color: String(evCard.modelData.color || Colors.primary)
                                }

                                Column {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 17
                                    anchors.right: evDelBtn.visible ? evDelBtn.left : evBadge.left
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: String(evCard.modelData.title || "")
                                        font.family: "Rubik"
                                        font.weight: Font.Medium
                                        font.pixelSize: 12
                                        color: Colors.text
                                    }

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: (String(evCard.modelData.time || "").length > 0 ? String(evCard.modelData.time) : "All day")
                                            + (String(evCard.modelData.note || "").length > 0 ? ("  ·  " + String(evCard.modelData.note)) : "")
                                        font.family: "Rubik"
                                        font.pixelSize: 10
                                        color: Colors.textMuted
                                    }
                                }

                                Rectangle {
                                    id: evBadge
                                    visible: !evCard.isLocal
                                    anchors.right: parent.right
                                    anchors.rightMargin: 7
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 17
                                    width: srcLbl.implicitWidth + 9
                                    radius: 6
                                    color: Colors.background
                                    Text {
                                        id: srcLbl
                                        anchors.centerIn: parent
                                        text: String(evCard.modelData.source || "") === "google" ? "Google" : "Preset"
                                        font.family: "Rubik"
                                        font.weight: Font.Medium
                                        font.pixelSize: 9
                                        color: Colors.textMuted
                                    }
                                }

                                Rectangle {
                                    id: evDelBtn
                                    visible: evCard.isLocal
                                    anchors.right: parent.right
                                    anchors.rightMargin: 5
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22
                                    height: 22
                                    radius: 7
                                    color: delHover.hovered ? Qt.rgba(0.95, 0.55, 0.66, 0.2) : "transparent"
                                    HoverHandler { id: delHover }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pop.calView.deleteLocalEvent(String(evCard.modelData.id || ""))
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: "\ue872"
                                        font.family: "Material Symbols Rounded"
                                        font.pixelSize: 14
                                        color: delHover.hovered ? "#f38ba8" : Colors.textMuted
                                    }
                                }
                            }
                        }

                        Item {
                            visible: pop.evs.length === 0
                            width: evListCol.width
                            height: 38

                            Text {
                                anchors.centerIn: parent
                                text: "No events  ·  Click + to add"
                                font.family: "Rubik"
                                font.pixelSize: 11
                                color: Colors.textMuted
                                opacity: 0.75
                            }
                        }
                    }
                }
            }
        }
    }

    // Seam bridge OUTSIDE armClip so it erases BOTH card's 1px border and arm's 1px border seamlessly
    Rectangle {
        visible: pop.grow > 0.01
        color: pop.bodyColor
        x: pop.side === "left" ? (pop.boxW - 3) : (pop.side === "right" ? -2 : 1)
        y: pop.side === "bottom" ? -2 : 1
        width: pop.side === "bottom" ? Math.max(0, pop.boxW - 2) : 5
        height: pop.side === "bottom" ? 5 : Math.max(0, pop.boxH - 2)
    }

    // Concave corner fillets fusing the arm border seamlessly into the calendar card
    Canvas {
        id: filletA
        visible: (pop.side === "left" || pop.side === "right") ? pop.showTopSideFillet : pop.showLeftBotFillet
        opacity: 1.0
        width: pop.filletR
        height: pop.filletR
        x: pop.side === "left" ? (pop.boxW - pop.filletR - 1) : (pop.side === "right" ? 0 : (-pop.filletR + 1))
        y: pop.side === "bottom" ? 0 : (-pop.filletR + 1)
        property string sideKey: pop.side
        property color bCol: Colors.border
        property color fCol: pop.bodyColor
        onSideKeyChanged: requestPaint()
        onBColChanged: requestPaint()
        onFColChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const r = width
            ctx.fillStyle = String(fCol)
            ctx.strokeStyle = String(bCol)
            ctx.lineWidth = 1.2
            ctx.beginPath()
            if (sideKey === "right") {
                // Top-left of right arm: solid bottom-left, curve from (0,0) to (r,r), center (r,0)
                ctx.moveTo(0, 0)
                ctx.lineTo(0, r)
                ctx.lineTo(r, r)
                ctx.arc(r, 0, r, Math.PI / 2, Math.PI, false)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(r, 0, r - 0.5, Math.PI / 2, Math.PI, false)
                ctx.stroke()
            } else if (sideKey === "left") {
                // Top-right of left arm: solid bottom-right, curve from (r,0) to (0,r), center (0,0)
                ctx.moveTo(r, 0)
                ctx.lineTo(r, r)
                ctx.lineTo(0, r)
                ctx.arc(0, 0, r, Math.PI / 2, 0, true)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(0, 0, r - 0.5, Math.PI / 2, 0, true)
                ctx.stroke()
            } else {
                // Bottom-left fillet: solid top-right, curve from (0,0) to (r,r), center (0,r)
                ctx.moveTo(r, 0)
                ctx.lineTo(0, 0)
                ctx.arc(0, r, r, -Math.PI / 2, 0, false)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(0, r, r - 0.5, -Math.PI / 2, 0, false)
                ctx.stroke()
            }
        }
    }

    Canvas {
        id: filletB
        visible: (pop.side === "left" || pop.side === "right") ? pop.showBotSideFillet : pop.showRightBotFillet
        opacity: 1.0
        width: pop.filletR
        height: pop.filletR
        x: pop.side === "left" ? (pop.boxW - pop.filletR - 1) : (pop.side === "right" ? 0 : (pop.boxW - 1))
        y: pop.side === "bottom" ? 0 : (pop.boxH - 1)
        property string sideKey: pop.side
        property color bCol: Colors.border
        property color fCol: pop.bodyColor
        onSideKeyChanged: requestPaint()
        onBColChanged: requestPaint()
        onFColChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const r = width
            ctx.fillStyle = String(fCol)
            ctx.strokeStyle = String(bCol)
            ctx.lineWidth = 1.2
            ctx.beginPath()
            if (sideKey === "right") {
                // Bottom-left of right arm: solid top-left, curve from (0,r) to (r,0), center (r,r)
                ctx.moveTo(0, r)
                ctx.lineTo(0, 0)
                ctx.lineTo(r, 0)
                ctx.arc(r, r, r, -Math.PI / 2, Math.PI, true)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(r, r, r - 0.5, Math.PI, -Math.PI / 2, false)
                ctx.stroke()
            } else if (sideKey === "left") {
                // Bottom-right of left arm: solid top-right, curve from (r,r) to (0,0), center (0,r)
                ctx.moveTo(r, r)
                ctx.lineTo(r, 0)
                ctx.lineTo(0, 0)
                ctx.arc(0, r, r, -Math.PI / 2, 0, false)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(0, r, r - 0.5, 0, -Math.PI / 2, true)
                ctx.stroke()
            } else {
                // Bottom-right fillet: solid top-left, curve from (0,r) to (r,0), center (r,r)
                ctx.moveTo(0, 0)
                ctx.lineTo(r, 0)
                ctx.arc(r, r, r, -Math.PI / 2, Math.PI, true)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(r, r, r - 0.5, Math.PI, -Math.PI / 2, false)
                ctx.stroke()
            }
        }
    }
}
