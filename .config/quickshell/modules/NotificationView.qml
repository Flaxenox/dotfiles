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
    readonly property bool hasActions: actionsList.length > 0
    readonly property bool hasReply: view.notification?.hasInlineReply ?? false
    readonly property real cardW: (view.hovered || view.hasActions || view.hasReply) ? 450 : 410
    readonly property real cardH: Math.min(Math.max(62, contentCol.implicitHeight + 24), 290)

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

    // Left-click invokes default action (e.g. jump to browser tab); right-click dismisses
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                view.dismissCurrent()
            } else if (mouse.button === Qt.LeftButton && view.defaultAction) {
                view.invokeAction(view.defaultAction)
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
                color: view.notification?.urgency === NotificationUrgency.Critical
                       ? Qt.rgba(0.953, 0.545, 0.659, 0.16)
                       : Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.14)
                clip: true

                readonly property string imgSource: String(view.notification?.image ?? "")
                readonly property string appIconName: String(view.notification?.appIcon ?? "")

                Image {
                    anchors.fill: parent
                    visible: iconBox.imgSource !== ""
                    source: iconBox.imgSource
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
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
                    color: view.notification?.urgency === NotificationUrgency.Critical
                           ? "#f38ba8"
                           : Colors.primary
                }
            }

            // Summary + app name + body
            Column {
                id: textCol
                width: parent.width - iconBox.width - closeBtn.width - 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Row {
                    width: parent.width
                    spacing: 6

                    Text {
                        id: summaryText
                        width: Math.min(implicitWidth, parent.width - metaRow.width - 6)
                        text: {
                            const s = view.cleanText(view.notification?.summary)
                            if (s.length > 0)
                                return s
                            const a = view.cleanText(view.notification?.appName)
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
                            visible: String(view.notification?.appName ?? "").trim().length > 0
                                     && String(view.notification?.summary ?? "").trim().length > 0
                            text: String(view.notification?.appName ?? "")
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
                    visible: view.cleanText(view.notification?.body).length > 0
                    text: view.cleanText(view.notification?.body)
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

            // Dismiss button
            Rectangle {
                id: closeBtn
                width: 24
                height: 24
                radius: 12
                anchors.top: parent.top
                color: closeHover.hovered ? Colors.surfaceAlt : "transparent"
                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                HoverHandler { id: closeHover }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.dismissCurrent()
                }

                Text {
                    anchors.centerIn: parent
                    text: "\ue5cd"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 15
                    font.variableAxes: ({ "FILL": 0, "GRAD": 0, "opsz": 20, "wght": 600 })
                    color: closeHover.hovered ? Colors.text : Colors.textMuted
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
                model: view.actionsList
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
                        onClicked: view.invokeAction(actionBtn.modelData)
                    }

                    Text {
                        id: actionLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, actionBtn.width - 16)
                        text: String(actionBtn.modelData?.text ?? "Action")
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
                text: String(view.notification?.inlineReplyPlaceholder ?? "") || "Reply..."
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
