import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Widgets

PanelWindow {
    id: bar

    required property var notifications

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: 10
        left: 10
        right: 10
    }

    implicitHeight: 30
    color: "transparent"

    // Monochrome Graphite + Single Warm Amber Accent (Vesper / Linear style)
    readonly property color bgPill: "#161618"
    readonly property color bgPillActive: "#222226"
    readonly property color borderSubtle: "#27272a"
    readonly property color colText: "#e4e4e7"
    readonly property color colMuted: "#a1a1aa"
    readonly property color colDim: "#71717a"
    readonly property color colAccent: "#ffc799"
    readonly property color colAlert: "#f87171"
    readonly property color colMediaFill: "#2a2623"
    readonly property string fontName: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 12
    readonly property int pillRadius: 7
    readonly property int tempThreshold: 80

    // System metrics state
    property int cpuUsage: 0
    property int cpuTemp: 0
    property int ramUsage: 0
    property real prevTotal: 0
    property real prevIdle: 0
    property string tempPath: "/sys/class/hwmon/hwmon1/temp3_input"

    // PipeWire sink tracking
    readonly property PwNode audioSink: Pipewire.defaultAudioSink
    PwObjectTracker {
        objects: bar.audioSink ? [bar.audioSink] : []
    }

    // Active MPRIS player (prefer Spotify if present, else first active player)
    readonly property MprisPlayer activePlayer: {
        const list = Mpris.players.values;
        let fallback = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            const active = p.playbackState === MprisPlaybackState.Playing
                        || p.playbackState === MprisPlaybackState.Paused;
            if (!active) continue;
            if ((p.desktopEntry || "").toLowerCase().includes("spotify")
                || (p.identity || "").toLowerCase().includes("spotify")) {
                return p;
            }
            if (!fallback) fallback = p;
        }
        return fallback;
    }

    // Special workspace window count
    readonly property int specialWindows: {
        const wsList = Hyprland.workspaces.values;
        for (let i = 0; i < wsList.length; i++) {
            const ws = wsList[i];
            if (ws.id < 0 || (ws.name && ws.name.startsWith("special:"))) {
                const count = ws.lastIpcObject?.windows ?? 0;
                if (count > 0) return count;
            }
        }
        return 0;
    }

    function dispatchFocusWorkspace(target) {
        if (Hyprland.usingLua) {
            const arg = typeof target === "number" ? target : ("'" + target + "'");
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + arg + " })");
        } else {
            Hyprland.dispatch("workspace " + target);
        }
    }

    function workspaceById(id) {
        const wsList = Hyprland.workspaces.values;
        for (let i = 0; i < wsList.length; i++) {
            if (wsList[i].id === id) return wsList[i];
        }
        return null;
    }

    Process {
        id: findTempProc
        running: true
        command: ["sh", "-c",
            "for d in /sys/class/hwmon/hwmon*; do " +
            "  [ \"$(cat \"$d/name\" 2>/dev/null)\" = 'k10temp' ] || continue; " +
            "  for f in \"$d\"/temp*_label; do " +
            "    if [ \"$(cat \"$f\" 2>/dev/null)\" = 'Tccd1' ]; then echo \"${f%_label}_input\"; exit 0; fi; " +
            "  done; " +
            "  echo \"$d/temp1_input\"; exit 0; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim();
                if (p.length > 0) bar.tempPath = p;
                tempFile.reload();
            }
        }
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: {
            const line = text().split("\n")[0];
            if (!line) return;
            const parts = line.trim().split(/\s+/).slice(1).map(Number);
            const idle = (parts[3] || 0) + (parts[4] || 0);
            const total = parts.reduce((a, b) => a + b, 0);
            if (bar.prevTotal > 0 && total > bar.prevTotal) {
                const dTotal = total - bar.prevTotal;
                const dIdle = idle - bar.prevIdle;
                bar.cpuUsage = Math.round(((dTotal - dIdle) / dTotal) * 100);
            }
            bar.prevTotal = total;
            bar.prevIdle = idle;
        }
    }

    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            const lines = text().split("\n");
            let total = 0, avail = 0;
            for (let i = 0; i < lines.length; i++) {
                if (lines[i].startsWith("MemTotal:")) total = parseInt(lines[i].split(/\s+/)[1]);
                else if (lines[i].startsWith("MemAvailable:")) avail = parseInt(lines[i].split(/\s+/)[1]);
            }
            if (total > 0) bar.ramUsage = Math.round(((total - avail) / total) * 100);
        }
    }

    FileView {
        id: tempFile
        path: bar.tempPath
        onLoaded: {
            const raw = parseInt(text().trim());
            if (!isNaN(raw)) bar.cpuTemp = Math.round(raw / 1000);
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statFile.reload();
            memFile.reload();
            tempFile.reload();
        }
    }

    Timer {
        interval: 1000
        running: bar.activePlayer !== null && bar.activePlayer.playbackState === MprisPlaybackState.Playing
        repeat: true
        onTriggered: {
            if (bar.activePlayer) bar.activePlayer.positionChanged();
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Item {
        anchors.fill: parent

        // ==================== LEFT ====================
        RowLayout {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Scratchpad count (warm amber accent when active)
            Rectangle {
                visible: bar.specialWindows > 0
                radius: bar.pillRadius
                color: bar.bgPill
                border.width: 1
                border.color: bar.borderSubtle
                implicitHeight: 30
                implicitWidth: specialRow.implicitWidth + 18

                Row {
                    id: specialRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colAccent; text: "" }
                    Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colText;   text: bar.specialWindows }
                }
            }

            // Unified system stats pill (CPU · Temp · RAM)
            Rectangle {
                readonly property bool isCritical: bar.cpuTemp >= bar.tempThreshold
                radius: bar.pillRadius
                color: isCritical ? "#2d1618" : bar.bgPill
                border.width: 1
                border.color: isCritical ? bar.colAlert : bar.borderSubtle
                implicitHeight: 30
                implicitWidth: statsRow.implicitWidth + 20

                Behavior on color { ColorAnimation { duration: 200 } }
                Behavior on border.color { ColorAnimation { duration: 200 } }

                Row {
                    id: statsRow
                    anchors.centerIn: parent
                    spacing: 12

                    Row {
                        spacing: 5
                        Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colDim;  text: "" }
                        Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colText; text: bar.cpuUsage + "%" }
                    }

                    Row {
                        spacing: 4
                        Text {
                            font.family: bar.fontName
                            font.pixelSize: bar.fontSize
                            color: bar.cpuTemp >= bar.tempThreshold ? bar.colAlert : bar.colDim
                            text: bar.cpuTemp >= bar.tempThreshold ? "" : ""
                        }
                        Text {
                            font.family: bar.fontName
                            font.pixelSize: bar.fontSize
                            color: bar.cpuTemp >= bar.tempThreshold ? bar.colAlert : bar.colText
                            text: bar.cpuTemp + "°C"
                        }
                    }

                    Row {
                        spacing: 5
                        Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colDim;  text: "" }
                        Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colText; text: bar.ramUsage + "%" }
                    }
                }
            }

            // System Tray
            Rectangle {
                visible: SystemTray.items.values.length > 0
                radius: bar.pillRadius
                color: bar.bgPill
                border.width: 1
                border.color: bar.borderSubtle
                implicitHeight: 30
                implicitWidth: trayRow.implicitWidth + 16

                Row {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 8

                    Repeater {
                        model: SystemTray.items

                        Item {
                            id: trayItem
                            required property SystemTrayItem modelData
                            width: 16
                            height: 16

                            IconImage {
                                anchors.fill: parent
                                source: trayItem.modelData.icon
                                smooth: true
                            }

                            QsMenuAnchor {
                                id: trayMenu
                                menu: trayItem.modelData.menu
                                anchor.window: bar
                                anchor.rect.x: trayItem.mapToItem(bar.contentItem, 0, 0).x
                                anchor.rect.y: bar.height
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.LeftButton) {
                                        if (trayItem.modelData.onlyMenu && trayItem.modelData.hasMenu) trayMenu.open();
                                        else trayItem.modelData.activate();
                                    } else if (mouse.button === Qt.RightButton && trayItem.modelData.hasMenu) {
                                        trayMenu.open();
                                    } else if (mouse.button === Qt.MiddleButton) {
                                        trayItem.modelData.secondaryActivate();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== CENTER (WORKSPACES) ====================
        Rectangle {
            anchors.centerIn: parent
            radius: bar.pillRadius
            color: bar.bgPill
            border.width: 1
            border.color: bar.borderSubtle
            implicitHeight: 30
            implicitWidth: wsRow.implicitWidth + 20

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0) bar.dispatchFocusWorkspace("e-1");
                    else if (wheel.angleDelta.y < 0) bar.dispatchFocusWorkspace("e+1");
                }
            }

            Row {
                id: wsRow
                anchors.centerIn: parent
                spacing: 6

                Repeater {
                    model: 10

                    Item {
                        id: wsDot
                        required property int index
                        readonly property int wsId: index + 1
                        readonly property var wsObj: bar.workspaceById(wsId)
                        readonly property bool isFocused: Hyprland.focusedWorkspace?.id === wsId
                        readonly property bool isOccupied: wsObj !== null && ((wsObj.lastIpcObject?.windows ?? 1) > 0)
                        readonly property bool isUrgent: wsObj?.urgent ?? false
                        readonly property bool isExpanded: isFocused || isUrgent

                        height: 8
                        width: isExpanded ? 24 : 8

                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: wsDot.isUrgent
                                ? bar.colAlert
                                : (wsDot.isFocused
                                    ? bar.colAccent
                                    : (wsDot.isOccupied ? bar.colMuted : "#303036"))

                            Behavior on color { ColorAnimation { duration: 180 } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -5
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.dispatchFocusWorkspace(wsDot.wsId)
                        }
                    }
                }
            }
        }

        // ==================== RIGHT ====================
        RowLayout {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Media / Spotify pill
            Rectangle {
                id: mediaPill
                visible: bar.activePlayer !== null
                radius: bar.pillRadius
                color: bar.bgPill
                border.width: 1
                border.color: bar.borderSubtle
                clip: true
                implicitHeight: 30
                implicitWidth: Math.min(mediaLabel.implicitWidth + 22, 320)

                readonly property real progress: {
                    const p = bar.activePlayer;
                    if (!p || !p.length || p.length <= 0) return 0;
                    return Math.max(0, Math.min(1, p.position / p.length));
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * mediaPill.progress
                    color: bar.colMediaFill

                    Behavior on width { NumberAnimation { duration: 300 } }
                }

                Text {
                    id: mediaLabel
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 298)
                    elide: Text.ElideRight
                    font.family: bar.fontName
                    font.pixelSize: bar.fontSize
                    color: bar.colText
                    text: {
                        const p = bar.activePlayer;
                        if (!p) return "";
                        const icon = p.playbackState === MprisPlaybackState.Playing ? " " : " ";
                        const artist = p.trackArtist || "";
                        const title = p.trackTitle || p.identity || "";
                        return icon + (artist ? (artist + " - " + title) : title);
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton
                    onClicked: {
                        if (bar.activePlayer && bar.activePlayer.canTogglePlaying) {
                            bar.activePlayer.togglePlaying();
                        }
                    }
                    onWheel: wheel => {
                        const p = bar.activePlayer;
                        if (!p || !p.volumeSupported) return;
                        const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                        p.volume = Math.max(0, Math.min(1, p.volume + delta));
                    }
                }
            }

            // Audio (PipeWire)
            Rectangle {
                readonly property bool isMuted: bar.audioSink?.audio?.muted ?? false
                readonly property int volPct: Math.round((bar.audioSink?.audio?.volume ?? 0) * 100)

                radius: bar.pillRadius
                color: isMuted ? "#2d1618" : bar.bgPill
                border.width: 1
                border.color: isMuted ? bar.colAlert : bar.borderSubtle
                implicitHeight: 30
                implicitWidth: audioRow.implicitWidth + 18

                Behavior on color { ColorAnimation { duration: 180 } }
                Behavior on border.color { ColorAnimation { duration: 180 } }

                Row {
                    id: audioRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        font.family: bar.fontName
                        font.pixelSize: bar.fontSize
                        color: parent.parent.isMuted ? bar.colAlert : bar.colDim
                        text: parent.parent.isMuted ? "" : ""
                    }
                    Text {
                        font.family: bar.fontName
                        font.pixelSize: bar.fontSize
                        color: parent.parent.isMuted ? bar.colAlert : bar.colText
                        text: parent.parent.isMuted ? "muted" : (parent.parent.volPct + "%")
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: {
                        if (bar.audioSink?.audio) {
                            bar.audioSink.audio.muted = !bar.audioSink.audio.muted;
                        }
                    }
                    onWheel: wheel => {
                        if (!bar.audioSink?.audio) return;
                        const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                        bar.audioSink.audio.volume = Math.max(0, Math.min(1, bar.audioSink.audio.volume + delta));
                    }
                }
            }

            // Clock
            Rectangle {
                radius: bar.pillRadius
                color: bar.bgPill
                border.width: 1
                border.color: bar.borderSubtle
                implicitHeight: 30
                implicitWidth: clockRow.implicitWidth + 18

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colDim;  text: "󰥔" }
                    Text { font.family: bar.fontName; font.pixelSize: bar.fontSize; color: bar.colText; text: Qt.formatDateTime(clock.date, "HH:mm · MMM dd") }
                }
            }

            // Notifications (left-click: drawer, right-click: DND)
            Rectangle {
                readonly property int nCount: bar.notifications ? bar.notifications.count : 0
                readonly property bool isDnd: bar.notifications ? bar.notifications.dnd : false
                readonly property bool isOpen: bar.notifications ? bar.notifications.panelOpen : false

                radius: bar.pillRadius
                color: isOpen ? bar.bgPillActive : bar.bgPill
                border.width: 1
                border.color: isOpen ? bar.colDim : bar.borderSubtle
                implicitHeight: 30
                implicitWidth: Math.max(30, notifRow.implicitWidth + 16)

                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                Row {
                    id: notifRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: "JetBrainsMono Nerd Font Propo"
                        font.pixelSize: 14
                        horizontalAlignment: Text.AlignHCenter
                        color: parent.parent.isDnd
                            ? bar.colAlert
                            : (parent.parent.nCount > 0 ? bar.colAccent : bar.colMuted)
                        text: {
                            if (parent.parent.isDnd) return "󰂛";
                            if (parent.parent.nCount > 0) return "󰂞";
                            return "󰂚";
                        }
                    }

                    Text {
                        visible: !parent.parent.isDnd && parent.parent.nCount > 0
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: bar.fontName
                        font.pixelSize: bar.fontSize
                        color: bar.colAccent
                        text: parent.parent.nCount
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (!bar.notifications) return;
                        if (mouse.button === Qt.RightButton) bar.notifications.toggleDnd();
                        else bar.notifications.togglePanel();
                    }
                }
            }
        }
    }
}
