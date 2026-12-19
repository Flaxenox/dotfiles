pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets
import ".."

Item {
    id: view

    property bool active: false
    property bool hovered: false
    property var notification: null
    property int queueCount: 0
    readonly property bool replyFocused: replyInput.activeFocus

    signal dismissCurrent()
    signal invokeAction(var action)

    readonly property var rawActions: view.notification?.actions ?? []
    readonly property var defaultAction: {
        for (let i = 0; i < rawActions.length; i++) {
            if (rawActions[i]?.identifier === "default")
                return rawActions[i]
        }
        return null
    }
    readonly property var actionsList: {
        const out = []
        for (let i = 0; i < rawActions.length; i++) {
            const a = rawActions[i]
            if (a && String(a.text ?? "").trim().length > 0)
                out.push(a)
        }
        return out
    }
    // Frozen plain-value snapshot so the notification keeps its text, icon, and
    // geometry intact while fading out and morphing back into the pill.
    property string snapSummary: ""
    property string snapAppName: ""
    property string snapBody: ""
    property string snapImgSource: ""
    property string snapAppIconName: ""
    property bool snapCritical: false
    property bool snapHasActions: false
    property var snapActionTexts: []
    property bool snapHasReply: false
    property string snapReplyPlaceholder: ""
    property real snapCardW: 410
    property real snapCardH: 62

    onNotificationChanged: {
        const n = view.notification
        if (!n)
            return
        const raw = n.actions ?? []
        const acts = []
        for (let i = 0; i < raw.length; i++) {
            const t = String(raw[i]?.text ?? "").trim()
            if (t.length > 0)
                acts.push(t)
        }
        view.snapSummary = view.cleanText(n.summary)
        view.snapAppName = String(n.appName ?? "")
        view.snapBody = view.cleanText(n.body)
        view.snapImgSource = String(n.image ?? "")
        view.snapAppIconName = String(n.appIcon ?? "")
        view.snapCritical = n.urgency === NotificationUrgency.Critical
        view.snapHasActions = acts.length > 0
        view.snapActionTexts = acts
        view.snapHasReply = n.hasInlineReply ?? false
        view.snapReplyPlaceholder = String(n.inlineReplyPlaceholder ?? "")
        Qt.callLater(() => {
            if (view.notification) {
                view.snapCardW = view.liveCardW
                view.snapCardH = view.liveCardH
            }
        })
    }

    readonly property bool liveHasActions: actionsList.length > 0
    readonly property bool liveHasReply: view.notification?.hasInlineReply ?? false
    readonly property real liveCardW: (view.hovered || view.liveHasActions || view.liveHasReply) ? 450 : 410
    readonly property real liveCardH: Math.min(Math.max(62, contentCol.implicitHeight + 24), 290)
    onLiveCardWChanged: { if (view.notification) view.snapCardW = view.liveCardW }
    onLiveCardHChanged: { if (view.notification) view.snapCardH = view.liveCardH }

    readonly property bool hasActions: view.notification ? view.liveHasActions : view.snapHasActions
    readonly property bool hasReply: view.notification ? view.liveHasReply : view.snapHasReply
    readonly property bool isCritical: view.notification ? (view.notification.urgency === NotificationUrgency.Critical) : view.snapCritical
    readonly property string displaySummary: view.notification ? view.cleanText(view.notification.summary) : view.snapSummary
    readonly property string displayAppName: view.notification ? String(view.notification.appName ?? "") : view.snapAppName
    readonly property string displayBody: view.notification ? view.cleanText(view.notification.body) : view.snapBody
    readonly property string displayImgSource: view.notification ? String(view.notification.image ?? "") : view.snapImgSource
    readonly property string displayAppIconName: view.notification ? String(view.notification.appIcon ?? "") : view.snapAppIconName
    readonly property string displayReplyPlaceholder: view.notification ? String(view.notification.inlineReplyPlaceholder ?? "") : view.snapReplyPlaceholder
    readonly property var displayActionsModel: view.notification ? view.actionsList : view.snapActionTexts
    readonly property real cardW: view.notification ? view.liveCardW : view.snapCardW
    readonly property real cardH: view.notification ? view.liveCardH : view.snapCardH

    function cleanText(raw): string {
        return String(raw ?? "")
            .replace(/<[^>]*>/g, "")
            .replace(/&amp;/g, "&")
            .replace(/&lt;/g, "<")
            .replace(/&gt;/g, ">")
            .replace(/&quot;/g, "\"")
            .replace(/&#39;|&apos;/g, "'")
            .trim()
    }

    function clearReply(): void {
        replyInput.text = ""
    }

    function submitReply(): void {
        if (replyInput.text.trim().length > 0 && view.notification) {
            view.notification.sendInlineReply(replyInput.text)
            replyInput.text = ""
            view.dismissCurrent()
        }
    }

    // Left-click invokes default action (or dismisses if none); right-click always dismisses
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                view.dismissCurrent()
            } else if (mouse.button === Qt.LeftButton) {
                if (view.defaultAction)
                    view.invokeAction(view.defaultAction)
                else
                    view.dismissCurrent()
            }
        }
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        Row {
            id: topRow
            width: parent.width
            spacing: 10

            // App / notification icon
            Rectangle {
                id: iconBox
                width: 34
                height: 34
                radius: 17
                anchors.top: parent.top
                color: view.isCritical
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.16)
                       : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                clip: true

                readonly property string imgSource: view.displayImgSource
                readonly property string appIconName: view.displayAppIconName

                Image {
                    anchors.fill: parent
                    visible: iconBox.imgSource !== ""
                    source: iconBox.imgSource
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 68
                    sourceSize.height: 68
                }

                IconImage {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    visible: iconBox.imgSource === "" && iconBox.appIconName !== ""
                    asynchronous: true
                    source: iconBox.appIconName !== ""
                            ? Quickshell.iconPath(iconBox.appIconName, "preferences-system-notifications")
                            : ""
                }

                Text {
                    anchors.centerIn: parent
                    visible: iconBox.imgSource === "" && iconBox.appIconName === ""
                    text: "\ue7f4"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 18
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 24, "wght": 600 })
                    color: view.isCritical
                           ? "#f38ba8"
                           : Colors.primary
                }
            }

            // Summary + app name + body
            Column {
                id: textCol
                width: parent.width - iconBox.width - 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Row {
                    width: parent.width
                    spacing: 6

                    Text {
                        id: summaryText
                        width: Math.min(implicitWidth, parent.width - metaRow.width - 6)
                        text: {
                            const s = view.displaySummary
                            if (s.length > 0)
                                return s
                            const a = view.cleanText(view.displayAppName)
                            return a.length > 0 ? a : "Notification"
                        }
                        color: Colors.text
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 16
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Row {
                        id: metaRow
                        anchors.verticalCenter: summaryText.verticalCenter
                        spacing: 5

                        Text {
                            visible: view.displayAppName.trim().length > 0
                                     && view.displaySummary.trim().length > 0
                            text: view.displayAppName
                            color: Colors.textMuted
                            font.family: "Rubik"
                            font.weight: Font.Normal
                            font.pixelSize: 12
                            opacity: 0.75
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            visible: view.queueCount > 0
                            width: qText.implicitWidth + 10
                            height: 18
                            radius: 9
                            color: Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.16)

                            Text {
                                id: qText
                                anchors.centerIn: parent
                                text: "+" + view.queueCount
                                color: Colors.primary
                                font.family: "Rubik"
                                font.weight: Font.Medium
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    visible: view.displayBody.length > 0
                    text: view.displayBody
                    color: Colors.textMuted
                    font.family: "Rubik"
                    font.weight: Font.Normal
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                    maximumLineCount: view.hovered ? 5 : 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // Action buttons (e.g. Restart, Yes, No, Open)
        Flow {
            id: actionsFlow
            width: parent.width
            visible: view.hasActions
            spacing: 6

            Repeater {
                model: view.displayActionsModel
                delegate: Rectangle {
                    id: actionBtn
                    required property var modelData
                    height: 32
                    width: Math.min(actionLabel.implicitWidth + 24, actionsFlow.width)
                    radius: 16
                    color: actionHover.hovered
                           ? Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.18)
                           : Colors.surfaceAlt
                    border.width: 1
                    border.color: actionHover.hovered ? Colors.primary : Colors.border

                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    HoverHandler { id: actionHover }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (view.notification && typeof actionBtn.modelData === "object")
                                view.invokeAction(actionBtn.modelData)
                        }
                    }

                    Text {
                        id: actionLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, actionBtn.width - 16)
                        text: typeof actionBtn.modelData === "string"
                              ? actionBtn.modelData
                              : String(actionBtn.modelData?.text ?? "Action")
                        color: actionHover.hovered ? Colors.primary : Colors.text
                        font.family: "Rubik"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // Inline reply bar if supported by the notification
        Rectangle {
            width: parent.width
            height: 34
            radius: 17
            visible: view.hasReply
            color: Colors.background
            border.width: 1
            border.color: replyInput.activeFocus ? Colors.primary : Colors.border

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 12
                text: view.displayReplyPlaceholder || "Reply..."
                color: Colors.textMuted
                font.family: "Rubik"
                font.pixelSize: 13
                visible: replyInput.text.length === 0
            }

            TextInput {
                id: replyInput
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: Colors.text
                font.family: "Rubik"
                font.pixelSize: 14
                clip: true

                Keys.onReturnPressed: view.submitReply()
                Keys.onEnterPressed: view.submitReply()
                Keys.onEscapePressed: focus = false
            }
        }
    }
}
