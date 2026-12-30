import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland

Scope {
    id: root

    property bool dnd: false
    property bool panelOpen: false
    property var activePopups: []
    readonly property int count: server.trackedNotifications.values.length

    function togglePanel() {
        panelOpen = !panelOpen;
        if (panelOpen) activePopups = [];
    }

    function toggleDnd() {
        dnd = !dnd;
        if (dnd) activePopups = [];
    }

    function removePopup(notif) {
        activePopups = activePopups.filter(n => n !== notif);
    }

    function clearAll() {
        const list = server.trackedNotifications.values.slice();
        for (let i = 0; i < list.length; i++) {
            list[i].dismiss();
        }
        activePopups = [];
    }

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notif => {
            notif.tracked = true;
            notif.closed.connect(() => root.removePopup(notif));

            if (!root.dnd && !root.panelOpen) {
                root.activePopups = [notif].concat(root.activePopups).slice(0, 4);

                if (notif.urgency !== NotificationUrgency.Critical) {
                    const timeoutMs = (notif.expireTimeout > 0 ? notif.expireTimeout : 5) * 1000;
                    popupTimerComponent.createObject(root, {
                        targetNotif: notif,
                        interval: Math.min(Math.max(timeoutMs, 2000), 15000)
                    });
                }
            }
        }
    }

    Component {
        id: popupTimerComponent
        Timer {
            property var targetNotif
            running: true
            repeat: false
            onTriggered: {
                root.removePopup(targetNotif);
                destroy();
            }
        }
    }

    // Monochrome Graphite + Warm Amber palette matching Bar.qml
    readonly property color bgDark: "#161618"
    readonly property color bgCard: "#1f1f23"
    readonly property color borderNormal: "#27272a"
    readonly property color colText: "#e4e4e7"
    readonly property color colSubtext: "#a1a1aa"
    readonly property color colBlue: "#ffc799"
    readonly property color colYellow: "#e4e4e7"
    readonly property color colRed: "#f87171"
    readonly property string fontName: "JetBrainsMono Nerd Font"

    // ==================== FLOATING TOAST POPUPS ====================
    PanelWindow {
        visible: root.activePopups.length > 0 && !root.panelOpen
        anchors {
            top: true
            right: true
        }
        margins {
            top: 50
            right: 10
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        implicitWidth: 360
        implicitHeight: popupCol.implicitHeight
        color: "transparent"

        Column {
            id: popupCol
            width: parent.width
            spacing: 8

            Repeater {
                model: root.activePopups

                Rectangle {
                    id: toastCard
                    required property Notification modelData
                    readonly property bool isCritical: modelData.urgency === NotificationUrgency.Critical

                    width: popupCol.width
                    implicitHeight: toastContent.implicitHeight + 20
                    radius: 10
                    color: root.bgDark
                    border.width: isCritical ? 2 : 1
                    border.color: isCritical ? root.colRed : root.borderNormal

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                toastCard.modelData.dismiss();
                            } else {
                                root.removePopup(toastCard.modelData);
                            }
                        }
                    }

                    ColumnLayout {
                        id: toastContent
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 12
                            rightMargin: 12
                        }
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                font.family: root.fontName
                                font.pixelSize: 11
                                color: toastCard.isCritical ? root.colRed : root.colBlue
                                text: toastCard.modelData.appName || "Notification"
                            }
                            Text {
                                font.family: root.fontName
                                font.pixelSize: 11
                                color: root.colSubtext
                                text: "×"
                            }
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.family: root.fontName
                            font.pixelSize: 13
                            font.bold: true
                            color: root.colText
                            text: toastCard.modelData.summary || ""
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                            font.family: root.fontName
                            font.pixelSize: 12
                            color: root.colSubtext
                            text: toastCard.modelData.body || ""
                        }

                        Flow {
                            visible: toastCard.modelData.actions.length > 0
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            spacing: 6

                            Repeater {
                                model: toastCard.modelData.actions

                                Rectangle {
                                    required property NotificationAction modelData
                                    radius: 6
                                    color: root.bgCard
                                    implicitHeight: 24
                                    implicitWidth: actLabel.implicitWidth + 14

                                    Text {
                                        id: actLabel
                                        anchors.centerIn: parent
                                        font.family: root.fontName
                                        font.pixelSize: 11
                                        color: root.colBlue
                                        text: modelData.text
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            modelData.invoke();
                                            root.removePopup(toastCard.modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ==================== NOTIFICATION HISTORY DRAWER ====================
    PanelWindow {
        visible: root.panelOpen
        anchors {
            top: true
            right: true
        }
        margins {
            top: 50
            right: 10
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        implicitWidth: 380
        implicitHeight: Math.min(Math.max(drawerCol.implicitHeight + 24, 140), 640)
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: root.bgDark
            border.width: 1
            border.color: root.borderNormal

            ColumnLayout {
                id: drawerCol
                anchors {
                    fill: parent
                    margins: 12
                }
                spacing: 10

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        font.family: root.fontName
                        font.pixelSize: 13
                        font.bold: true
                        color: root.colText
                        text: "Notifications" + (root.count > 0 ? (" (" + root.count + ")") : "")
                    }

                    // DND button
                    Rectangle {
                        radius: 6
                        color: root.dnd ? root.colRed : root.bgCard
                        implicitHeight: 26
                        implicitWidth: dndLabel.implicitWidth + 14

                        Text {
                            id: dndLabel
                            anchors.centerIn: parent
                            font.family: root.fontName
                            font.pixelSize: 11
                            color: root.dnd ? root.bgDark : root.colYellow
                            text: root.dnd ? "󰂛 DND" : " DND"
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleDnd()
                        }
                    }

                    // Clear all button
                    Rectangle {
                        visible: root.count > 0
                        radius: 6
                        color: root.bgCard
                        implicitHeight: 26
                        implicitWidth: clearLabel.implicitWidth + 14

                        Text {
                            id: clearLabel
                            anchors.centerIn: parent
                            font.family: root.fontName
                            font.pixelSize: 11
                            color: root.colSubtext
                            text: "Clear"
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.clearAll()
                        }
                    }
                }

                // Empty state
                Item {
                    visible: root.count === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 72

                    Text {
                        anchors.centerIn: parent
                        font.family: root.fontName
                        font.pixelSize: 12
                        color: root.colSubtext
                        text: root.dnd ? "Do Not Disturb enabled" : "No notifications"
                    }
                }

                // Scrollable notification history
                Flickable {
                    visible: root.count > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.min(historyCol.implicitHeight, 540)
                    contentHeight: historyCol.implicitHeight
                    clip: true

                    Column {
                        id: historyCol
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: server.trackedNotifications

                            Rectangle {
                                id: histCard
                                required property Notification modelData
                                readonly property bool isCritical: modelData.urgency === NotificationUrgency.Critical

                                width: historyCol.width
                                implicitHeight: histContent.implicitHeight + 16
                                radius: 8
                                color: root.bgCard
                                border.width: isCritical ? 1.5 : 0
                                border.color: root.colRed

                                ColumnLayout {
                                    id: histContent
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                        leftMargin: 10
                                        rightMargin: 10
                                    }
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            font.family: root.fontName
                                            font.pixelSize: 11
                                            color: histCard.isCritical ? root.colRed : root.colBlue
                                            text: histCard.modelData.appName || "Notification"
                                        }
                                        Text {
                                            font.family: root.fontName
                                            font.pixelSize: 13
                                            color: root.colSubtext
                                            text: "×"
                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: histCard.modelData.dismiss()
                                            }
                                        }
                                    }

                                    Text {
                                        visible: text.length > 0
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        font.family: root.fontName
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: root.colText
                                        text: histCard.modelData.summary || ""
                                    }

                                    Text {
                                        visible: text.length > 0
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        font.family: root.fontName
                                        font.pixelSize: 11
                                        color: root.colSubtext
                                        text: histCard.modelData.body || ""
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
