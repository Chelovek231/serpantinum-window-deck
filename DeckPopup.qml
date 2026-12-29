pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.sdk
import "DeckUtil.js" as Util

Popup {
    id: root
    focus: true

    readonly property var svc: (plugin && plugin.main && plugin.main.deckService) ? plugin.main.deckService : null
    readonly property var theme: plugin ? plugin.theme : null
    readonly property color accentWarn: (theme && theme.peach) ? theme.peach : "#fab387"
    function s(v) { return plugin ? plugin.s(v) : v; }
    function t(k, fb) { return plugin ? plugin.t(k, fb) : fb; }

    property bool _subscribed: false
    property string searchQuery: ""
    // 0 = All workspaces, >0 = specific workspaceId, -2 = Floating only
    property int workspaceFilter: 0
    property string sortBy: "workspace"
    property string selectedId: ""
    property bool moveFollow: false
    property string armedKillId: ""
    property real introProgress: 0.0
    property bool _allowMapAnim: false
    property var _exitCallback: null

    function startExit(onFinished) {
        introAnim.stop();
        _exitCallback = onFinished || null;
        exitAnim.restart();
    }

    NumberAnimation {
        id: introAnim
        target: root
        property: "introProgress"
        from: 0.0
        to: 1.0
        duration: 210
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: exitAnim
        NumberAnimation {
            target: root
            property: "introProgress"
            to: 0.0
            duration: 130
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                let cb = root._exitCallback;
                root._exitCallback = null;
                if (typeof cb === "function") cb();
            }
        }
    }

    Timer {
        id: mapAnimEnableTimer
        interval: 220
        repeat: false
        onTriggered: root._allowMapAnim = true
    }

    readonly property var allWindows: svc ? svc.windows : []
    readonly property var filteredWindows: Util.filterAndSortWindows(allWindows, searchQuery, workspaceFilter, sortBy)
    readonly property var workspaces: svc ? svc.workspaces : []

    readonly property var selectedWindow: {
        let list = filteredWindows;
        if (selectedId !== "") {
            for (let i = 0; i < list.length; i++) {
                if (list[i].id === selectedId) return list[i];
            }
            for (let j = 0; j < allWindows.length; j++) {
                if (allWindows[j].id === selectedId) return allWindows[j];
            }
        }
        if (list.length > 0) return list[0];
        return svc ? svc.focusedWindow : null;
    }

    readonly property var moveTargets: {
        let set = {};
        let out = [];
        for (let i = 1; i <= 6; i++) { set[i] = true; out.push(i); }
        let ws = workspaces;
        for (let j = 0; j < ws.length; j++) {
            if (ws[j].id > 0 && ws[j].id <= 20 && !set[ws[j].id]) {
                set[ws[j].id] = true;
                out.push(ws[j].id);
            }
        }
        out.sort((a, b) => a - b);
        return out.slice(0, 8);
    }

    function _syncSubscription() {
        let want = root.shown && !!svc;
        if (want && !_subscribed) {
            _subscribed = true;
            svc.subscribe();
        } else if (!want && _subscribed) {
            _subscribed = false;
            if (svc) svc.unsubscribe();
        }
    }

    onShownChanged: {
        _syncSubscription();
        if (shown) {
            exitAnim.stop();
            _exitCallback = null;
            _allowMapAnim = false;
            mapAnimEnableTimer.restart();
            armedKillId = "";
            killResetTimer.stop();
            if (svc && svc.focusedWindow) {
                selectedId = svc.focusedWindow.id;
            }
            introProgress = 0.0;
            introAnim.restart();
            searchInput.forceActiveFocus();
        } else {
            introAnim.stop();
            mapAnimEnableTimer.stop();
            _allowMapAnim = false;
            searchQuery = "";
            searchInput.text = "";
            armedKillId = "";
            killResetTimer.stop();
        }
    }

    onSvcChanged: _syncSubscription()
    Component.onCompleted: {
        _syncSubscription();
        if (shown) {
            _allowMapAnim = false;
            mapAnimEnableTimer.restart();
            introProgress = 0.0;
            introAnim.restart();
        }
    }
    Component.onDestruction: {
        if (_subscribed && svc) svc.unsubscribe();
        _subscribed = false;
    }

    function selectById(id) {
        selectedId = String(id || "");
        armedKillId = "";
        killResetTimer.stop();
    }

    function activateWindow(win) {
        if (!win || !svc) return;
        svc.focusWindow(win);
        if (svc.closeOnFocus) root.close();
    }

    function moveSelection(delta) {
        let list = filteredWindows;
        if (list.length === 0) return;
        let idx = list.findIndex(w => selectedWindow && w.id === selectedWindow.id);
        if (idx < 0) idx = 0;
        else idx = (idx + delta + list.length) % list.length;
        selectById(list[idx].id);
        winListView.positionViewAtIndex(idx, ListView.Contain);
    }

    function cycleSort() {
        let order = (svc && svc.hasExecPerm && svc.showMetrics)
            ? ["workspace", "memory", "cpu", "name"]
            : ["workspace", "name"];
        let idx = order.indexOf(sortBy);
        sortBy = order[(idx + 1) % order.length];
    }

    function sortLabel(mode) {
        if (mode === "memory") return t("sort_memory", "Memory");
        if (mode === "cpu") return t("sort_cpu", "CPU");
        if (mode === "name") return t("sort_name", "Name");
        return t("sort_workspace", "Workspace");
    }

    function triggerKill(win) {
        if (!win || !svc) return;
        if (armedKillId === win.id) {
            armedKillId = "";
            killResetTimer.stop();
            svc.forceKillWindow(win);
        } else {
            armedKillId = win.id;
            killResetTimer.restart();
        }
    }

    Connections {
        target: root.svc
        function onHasExecPermChanged() {
            if (root.svc && !root.svc.hasExecPerm && (root.sortBy === "memory" || root.sortBy === "cpu")) {
                root.sortBy = "workspace";
            }
        }
        function onShowMetricsChanged() {
            if (root.svc && !root.svc.showMetrics && (root.sortBy === "memory" || root.sortBy === "cpu")) {
                root.sortBy = "workspace";
            }
        }
    }

    Timer {
        id: killResetTimer
        interval: 3000
        repeat: false
        onTriggered: root.armedKillId = ""
    }

    Keys.onUpPressed: function(event) {
        moveSelection(-1);
        event.accepted = true;
    }
    Keys.onDownPressed: function(event) {
        moveSelection(1);
        event.accepted = true;
    }
    Keys.onReturnPressed: function(event) {
        if (selectedWindow) activateWindow(selectedWindow);
        event.accepted = true;
    }
    Keys.onEnterPressed: function(event) {
        if (selectedWindow) activateWindow(selectedWindow);
        event.accepted = true;
    }
    Keys.onEscapePressed: function(event) {
        if (searchQuery !== "") {
            searchQuery = "";
            searchInput.text = "";
        } else {
            root.close();
        }
        event.accepted = true;
    }

    // Solid themed popup frame with smooth GPU intro/exit transition
    Item {
        id: popupFrame
        anchors.fill: parent
        opacity: root.introProgress
        scale: 0.96 + 0.04 * root.introProgress
        transform: Translate { y: root.s(8) * (1.0 - root.introProgress) }

    Rectangle {
        anchors.fill: parent
        radius: root.theme ? root.theme.borderRadius : 12
        color: root.theme ? Qt.alpha(root.theme.base, Math.max(0.94, root.theme.elementOpacity !== undefined ? root.theme.elementOpacity : 0.96)) : "#1e1e2e"
        border.width: 1
        border.color: root.theme ? Qt.alpha(root.theme.surface2, 0.75) : "#45475a"
    }

    // Permission-missing empty state
    ColumnLayout {
        anchors.centerIn: parent
        spacing: root.s(10)
        visible: !root.svc || !root.svc.hasCompositorPerm

        PluginIcon {
            Layout.alignment: Qt.AlignHCenter
            text: "󱂬"
            font.pixelSize: root.s(36)
            color: root.theme ? root.theme.subtext0 : "#a6adc8"
        }

        PluginText {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: root.s(360)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.t("no_compositor_perm", "Compositor permission is required to list and focus windows.")
            textFormat: Text.PlainText
            color: root.theme ? root.theme.subtext0 : "#a6adc8"
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.s(14)
        spacing: root.s(10)
        visible: !!root.svc && root.svc.hasCompositorPerm

        // --- Header row ---
        RowLayout {
            Layout.fillWidth: true
            spacing: root.s(8)

            PluginIcon {
                text: "󱂬"
                font.pixelSize: root.s(18)
                color: root.theme ? root.theme.mauve : "#cba6f7"
            }

            PluginText {
                text: root.t("name", "Window Deck")
                textFormat: Text.PlainText
                font.pixelSize: root.s(15)
                font.weight: Font.Bold
            }

            // Live count pill
            Rectangle {
                height: root.s(22)
                width: countText.implicitWidth + root.s(14)
                radius: height / 2
                color: root.theme ? Qt.alpha(root.theme.surface1, 0.8) : "#313244"

                PluginText {
                    id: countText
                    anchors.centerIn: parent
                    text: root.allWindows.length === 1
                        ? root.t("window_singular", "1 window")
                        : root.t("windows_count", "{n} windows").replace("{n}", String(root.allWindows.length))
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(11)
                    color: root.theme ? root.theme.subtext0 : "#a6adc8"
                }
            }

            // Total RAM pill (when metrics active)
            Rectangle {
                visible: !!root.svc && root.svc.totalRssKiB > 0
                height: root.s(22)
                width: ramSummaryText.implicitWidth + root.s(14)
                radius: height / 2
                color: root.theme ? Qt.alpha(root.theme.blue, 0.16) : "#223344"

                PluginText {
                    id: ramSummaryText
                    anchors.centerIn: parent
                    text: "󰍛 " + Util.formatMemory(root.svc ? root.svc.totalRssKiB : 0)
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(11)
                    font.weight: Font.Medium
                    color: root.theme ? root.theme.blue : "#89b4fa"
                }
            }

            Item { Layout.fillWidth: true }

            // Sort toggle button
            PluginButton {
                implicitHeight: root.s(28)
                horizontalPadding: root.s(10)
                icon: "󰒺"
                text: root.sortLabel(root.sortBy)
                onClicked: root.cycleSort()
            }

            // Manual refresh button
            PluginIconButton {
                visible: !!root.svc && root.svc.richControlsAvailable
                size: root.s(28)
                iconFontSize: root.s(14)
                icon: "󰑐"
                onClicked: if (root.svc) root.svc.refresh()
            }
        }

        // --- Search + Workspace filter strip ---
        RowLayout {
            Layout.fillWidth: true
            spacing: root.s(8)

            PluginInput {
                id: searchInput
                Layout.fillWidth: true
                implicitHeight: root.s(32)
                placeholderText: root.t("search_placeholder", "Filter by title, app, workspace, PID...")
                showClearButton: true
                onTextChanged: root.searchQuery = text
                Keys.onUpPressed: function(e) { root.moveSelection(-1); e.accepted = true; }
                Keys.onDownPressed: function(e) { root.moveSelection(1); e.accepted = true; }
                Keys.onReturnPressed: function(e) {
                    if (root.selectedWindow) root.activateWindow(root.selectedWindow);
                    e.accepted = true;
                }
                Keys.onEscapePressed: function(e) {
                    if (text !== "") text = "";
                    else root.close();
                    e.accepted = true;
                }
            }
        }

        // Workspace pills strip
        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: root.s(28)
            contentWidth: wsPillRow.implicitWidth
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: wsPillRow
                spacing: root.s(6)
                height: parent.height

                // "All" pill
                Rectangle {
                    id: allPill
                    height: root.s(26)
                    width: allLabel.implicitWidth + root.s(18)
                    radius: root.theme ? root.theme.borderRadius : 8
                    color: root.workspaceFilter === 0
                        ? (root.theme ? root.theme.mauve : "#cba6f7")
                        : (root.theme ? Qt.alpha(root.theme.surface1, 0.7) : "#313244")

                    PluginText {
                        id: allLabel
                        anchors.centerIn: parent
                        text: root.t("all_workspaces", "All") + " (" + root.allWindows.length + ")"
                        textFormat: Text.PlainText
                        font.pixelSize: root.s(11)
                        font.weight: root.workspaceFilter === 0 ? Font.Bold : Font.Medium
                        color: root.workspaceFilter === 0
                            ? (root.theme ? root.theme.crust : "#11111b")
                            : (root.theme ? root.theme.text : "#cdd6f4")
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.workspaceFilter = 0
                    }
                }

                // "Floating" filter pill (shown when floating windows exist)
                Rectangle {
                    visible: !!root.svc && root.svc.floatingCount > 0
                    height: root.s(26)
                    width: floatLabel.implicitWidth + root.s(18)
                    radius: root.theme ? root.theme.borderRadius : 8
                    color: root.workspaceFilter === -2
                        ? root.accentWarn
                        : (root.theme ? Qt.alpha(root.theme.surface1, 0.7) : "#313244")

                    PluginText {
                        id: floatLabel
                        anchors.centerIn: parent
                        text: "󰹙 " + root.t("state_floating", "Floating") + " (" + (root.svc ? root.svc.floatingCount : 0) + ")"
                        textFormat: Text.PlainText
                        font.pixelSize: root.s(11)
                        font.weight: root.workspaceFilter === -2 ? Font.Bold : Font.Medium
                        color: root.workspaceFilter === -2
                            ? (root.theme ? root.theme.crust : "#11111b")
                            : (root.theme ? root.theme.text : "#cdd6f4")
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.workspaceFilter = (root.workspaceFilter === -2 ? 0 : -2)
                    }
                }

                Repeater {
                    model: root.workspaces

                    delegate: Rectangle {
                        id: wsPill
                        required property var modelData
                        readonly property bool activeFilter: root.workspaceFilter === modelData.id
                        readonly property bool isCurrentWs: root.svc && root.svc.activeWorkspaceId === modelData.id

                        height: root.s(26)
                        width: wsText.implicitWidth + root.s(18)
                        radius: root.theme ? root.theme.borderRadius : 8
                        color: activeFilter
                            ? (root.theme ? root.theme.mauve : "#cba6f7")
                            : (root.theme ? Qt.alpha(root.theme.surface1, isCurrentWs ? 0.95 : 0.6) : "#313244")
                        border.width: (!activeFilter && isCurrentWs) ? 1 : 0
                        border.color: root.theme ? Qt.alpha(root.theme.mauve, 0.7) : "#cba6f7"

                        PluginText {
                            id: wsText
                            anchors.centerIn: parent
                            text: root.t("ws_short", "WS") + " " + wsPill.modelData.label + " · " + wsPill.modelData.count
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(11)
                            font.weight: (wsPill.activeFilter || wsPill.isCurrentWs) ? Font.Bold : Font.Medium
                            color: wsPill.activeFilter
                                ? (root.theme ? root.theme.crust : "#11111b")
                                : (root.theme ? root.theme.text : "#cdd6f4")
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    if (root.svc) root.svc.focusWorkspace(wsPill.modelData.id);
                                } else {
                                    root.workspaceFilter = wsPill.activeFilter ? 0 : wsPill.modelData.id;
                                }
                            }
                            onDoubleClicked: {
                                if (root.svc) root.svc.focusWorkspace(wsPill.modelData.id);
                            }
                        }
                    }
                }
            }
        }

        // --- Main split content: Window List (left) + Inspector & Controls (right) ---
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.s(10)

            // Left pane: window list
            PluginCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: root.s(375)
                baseColor: root.theme ? Qt.alpha(root.theme.surface0, 0.55) : "#1e1e2e"
                clip: true

                ListView {
                    id: winListView
                    anchors.fill: parent
                    anchors.margins: root.s(6)
                    spacing: root.s(5)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.filteredWindows

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Rectangle {
                        id: winCard
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: root.selectedWindow && root.selectedWindow.id === modelData.id
                        readonly property bool isFocused: modelData.focused === true

                        width: winListView.width
                        height: root.s(56)
                        radius: root.theme ? root.theme.borderRadius : 8
                        color: {
                            if (!root.theme) return isSelected ? "#45475a" : "#313244";
                            if (isSelected) return Qt.alpha(root.theme.mauve, 0.22);
                            if (cardHover.hovered) return Qt.alpha(root.theme.surface1, 0.85);
                            return Qt.alpha(root.theme.surface1, 0.45);
                        }
                        border.width: isSelected ? 1.2 : (isFocused ? 1 : 0)
                        border.color: {
                            if (!root.theme) return "#cba6f7";
                            if (isSelected) return Qt.alpha(root.theme.mauve, 0.85);
                            if (isFocused) return Qt.alpha(root.theme.blue, 0.55);
                            return "transparent";
                        }

                        HoverHandler { id: cardHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectById(winCard.modelData.id)
                            onDoubleClicked: root.activateWindow(winCard.modelData)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: root.s(10)
                            anchors.rightMargin: root.s(8)
                            spacing: root.s(9)

                            // App icon circle
                            Rectangle {
                                Layout.preferredWidth: root.s(34)
                                Layout.preferredHeight: root.s(34)
                                radius: root.s(9)
                                color: {
                                    if (!root.theme) return "#313244";
                                    if (winCard.isFocused) return Qt.alpha(root.theme.mauve, 0.24);
                                    return Qt.alpha(root.theme.surface2, 0.55);
                                }

                                PluginIcon {
                                    anchors.centerIn: parent
                                    text: winCard.modelData.icon
                                    font.pixelSize: root.s(16)
                                    color: (root.theme && winCard.isFocused) ? root.theme.mauve : (root.theme ? root.theme.text : "#cdd6f4")
                                }

                                // Focused green/accent dot
                                Rectangle {
                                    visible: winCard.isFocused
                                    width: root.s(7)
                                    height: root.s(7)
                                    radius: width / 2
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.rightMargin: -1
                                    anchors.bottomMargin: -1
                                    color: root.theme ? root.theme.green : "#a6e3a1"
                                }
                            }

                            // Title + metadata badges
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: root.s(2)

                                PluginText {
                                    Layout.fillWidth: true
                                    text: winCard.modelData.title
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: root.s(12)
                                    font.weight: (winCard.isFocused || winCard.isSelected) ? Font.DemiBold : Font.Normal
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: root.s(5)

                                    PluginText {
                                        text: winCard.modelData.shortApp
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        Layout.maximumWidth: root.s(95)
                                        font.pixelSize: root.s(10.5)
                                        color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                    }

                                    // WS chip
                                    Rectangle {
                                        height: root.s(15)
                                        width: wsChipTxt.implicitWidth + root.s(8)
                                        radius: root.s(4)
                                        color: root.theme ? Qt.alpha(root.theme.surface2, 0.65) : "#45475a"
                                        PluginText {
                                            id: wsChipTxt
                                            anchors.centerIn: parent
                                            text: root.t("ws_short", "WS") + " " + winCard.modelData.workspaceLabel
                                            textFormat: Text.PlainText
                                            font.pixelSize: root.s(9.5)
                                            color: root.theme ? root.theme.text : "#cdd6f4"
                                        }
                                    }

                                    // Floating badge
                                    PluginIcon {
                                        visible: winCard.modelData.floating
                                        text: "󰹙"
                                        font.pixelSize: root.s(11)
                                        color: root.accentWarn
                                    }

                                    // Fullscreen badge
                                    PluginIcon {
                                        visible: winCard.modelData.fullscreen
                                        text: "󰊓"
                                        font.pixelSize: root.s(11)
                                        color: root.theme ? root.theme.blue : "#89b4fa"
                                    }

                                    // Pinned badge
                                    PluginIcon {
                                        visible: winCard.modelData.pinned
                                        text: "󰐃"
                                        font.pixelSize: root.s(11)
                                        color: root.theme ? root.theme.mauve : "#cba6f7"
                                    }

                                    // XWayland chip
                                    Rectangle {
                                        visible: winCard.modelData.xwayland
                                        height: root.s(15)
                                        width: xChipTxt.implicitWidth + root.s(8)
                                        radius: root.s(4)
                                        color: Qt.alpha(root.accentWarn, 0.22)
                                        border.width: 1
                                        border.color: Qt.alpha(root.accentWarn, 0.5)
                                        PluginText {
                                            id: xChipTxt
                                            anchors.centerIn: parent
                                            text: "X11"
                                            textFormat: Text.PlainText
                                            font.pixelSize: root.s(8.5)
                                            font.weight: Font.Bold
                                            color: root.theme ? root.theme.text : "#cdd6f4"
                                        }
                                    }

                                    // Live RAM chip
                                    PluginText {
                                        visible: winCard.modelData.rssKiB > 0
                                        text: Util.formatMemory(winCard.modelData.rssKiB)
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(10)
                                        color: root.theme ? root.theme.blue : "#89b4fa"
                                    }

                                    Item { Layout.fillWidth: true }
                                }
                            }

                            // Inline quick buttons (visible on hover or selected)
                            Row {
                                spacing: root.s(2)
                                visible: cardHover.hovered || winCard.isSelected

                                PluginIconButton {
                                    size: root.s(26)
                                    iconFontSize: root.s(13)
                                    icon: "󰁔"
                                    onClicked: root.activateWindow(winCard.modelData)
                                }

                                PluginIconButton {
                                    visible: !!root.svc && root.svc.richControlsAvailable
                                    size: root.s(26)
                                    iconFontSize: root.s(13)
                                    icon: "󰹙"
                                    onClicked: if (root.svc) root.svc.toggleFloating(winCard.modelData)
                                }

                                PluginIconButton {
                                    visible: !!root.svc && root.svc.richControlsAvailable
                                    size: root.s(26)
                                    iconFontSize: root.s(13)
                                    icon: "󰅖"
                                    textColor: root.theme ? root.theme.red : "#f38ba8"
                                    onClicked: if (root.svc) root.svc.closeWindow(winCard.modelData)
                                }
                            }
                        }
                    }
                }

                // Empty list message
                PluginText {
                    anchors.centerIn: parent
                    visible: root.filteredWindows.length === 0
                    text: root.allWindows.length === 0
                        ? root.t("no_windows", "No open windows")
                        : root.t("no_matches", "No matching windows")
                    textFormat: Text.PlainText
                    color: root.theme ? root.theme.subtext0 : "#a6adc8"
                }
            }

            // Right pane: Deep Inspector + Mini-Map + Power Controls
            PluginCard {
                Layout.fillHeight: true
                Layout.preferredWidth: root.s(318)
                Layout.minimumWidth: root.s(295)
                baseColor: root.theme ? Qt.alpha(root.theme.surface0, 0.72) : "#1e1e2e"
                clip: true

                PluginText {
                    anchors.centerIn: parent
                    visible: !root.selectedWindow
                    text: root.t("select_window_hint", "Select a window to inspect")
                    textFormat: Text.PlainText
                    color: root.theme ? root.theme.subtext0 : "#a6adc8"
                }

                Flickable {
                    anchors.fill: parent
                    anchors.margins: root.s(10)
                    visible: !!root.selectedWindow
                    contentWidth: width
                    contentHeight: inspectorCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: inspectorCol
                        width: parent.width
                        spacing: root.s(7)

                        // Selected window header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.s(8)

                            Rectangle {
                                Layout.preferredWidth: root.s(36)
                                Layout.preferredHeight: root.s(36)
                                radius: root.s(10)
                                color: root.theme ? Qt.alpha(root.theme.mauve, 0.2) : "#313244"

                                PluginIcon {
                                    anchors.centerIn: parent
                                    text: root.selectedWindow ? root.selectedWindow.icon : "󰖯"
                                    font.pixelSize: root.s(18)
                                    color: root.theme ? root.theme.mauve : "#cba6f7"
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: root.s(1)

                                PluginText {
                                    Layout.fillWidth: true
                                    text: root.selectedWindow ? root.selectedWindow.title : ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    font.pixelSize: root.s(12)
                                    font.weight: Font.Bold
                                }

                                PluginText {
                                    Layout.fillWidth: true
                                    text: root.selectedWindow ? (root.selectedWindow.appId || root.selectedWindow.shortApp) : ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: root.s(10.5)
                                    color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                }
                            }
                        }

                        // State badges row
                        Flow {
                            Layout.fillWidth: true
                            spacing: root.s(5)

                            Repeater {
                                model: {
                                    let w = root.selectedWindow;
                                    if (!w) return [];
                                    let out = [];
                                    if (w.focused) out.push({ label: root.t("state_focused", "Focused"), tone: "green" });
                                    out.push({ label: w.floating ? root.t("state_floating", "Floating") : root.t("state_tiled", "Tiled"), tone: w.floating ? "yellow" : "neutral" });
                                    if (w.fullscreen) out.push({ label: root.t("state_fullscreen", "Fullscreen"), tone: "blue" });
                                    if (w.pinned) out.push({ label: root.t("state_pinned", "Pinned"), tone: "mauve" });
                                    if (w.backend === "hyprland" || w.backend === "sway") {
                                        out.push({ label: w.xwayland ? root.t("state_xwayland", "XWayland") : root.t("state_wayland", "Wayland"), tone: w.xwayland ? "yellow" : "blue" });
                                    }
                                    if (w.inhibitingIdle) out.push({ label: root.t("state_idle", "Inhibits idle"), tone: "red" });
                                    return out;
                                }

                                delegate: Rectangle {
                                    required property var modelData
                                    height: root.s(18)
                                    width: stText.implicitWidth + root.s(10)
                                    radius: root.s(5)
                                    color: {
                                        if (!root.theme) return "#313244";
                                        if (modelData.tone === "green") return Qt.alpha(root.theme.green, 0.22);
                                        if (modelData.tone === "yellow") return Qt.alpha(root.accentWarn, 0.22);
                                        if (modelData.tone === "blue") return Qt.alpha(root.theme.blue, 0.22);
                                        if (modelData.tone === "mauve") return Qt.alpha(root.theme.mauve, 0.22);
                                        if (modelData.tone === "red") return Qt.alpha(root.theme.red, 0.22);
                                        return Qt.alpha(root.theme.surface2, 0.55);
                                    }
                                    border.width: modelData.tone === "yellow" ? 1 : 0
                                    border.color: Qt.alpha(root.accentWarn, 0.45)

                                    PluginText {
                                        id: stText
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(9.5)
                                        font.weight: Font.DemiBold
                                        color: {
                                            if (!root.theme) return "#cdd6f4";
                                            if (modelData.tone === "green") return root.theme.green;
                                            if (modelData.tone === "yellow") return root.theme.text;
                                            if (modelData.tone === "blue") return root.theme.blue;
                                            if (modelData.tone === "mauve") return root.theme.mauve;
                                            if (modelData.tone === "red") return root.theme.red;
                                            return root.theme.subtext0;
                                        }
                                    }
                                }
                            }
                        }

                        // Workspace Mini-Map
                        MiniMapCanvas {
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.s(78)
                            plugin: root.plugin
                            windows: root.allWindows
                            workspaceId: root.selectedWindow ? root.selectedWindow.workspaceId : 1
                            selectedId: root.selectedWindow ? root.selectedWindow.id : ""
                            animateTiles: root._allowMapAnim
                            onWindowSelected: function(id) { root.selectById(id); }
                            onWindowActivated: function(id) {
                                let target = root.allWindows.find(w => w.id === id);
                                if (target) root.activateWindow(target);
                            }
                        }

                        // Telemetry 2x2 grid
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: root.s(6)
                            rowSpacing: root.s(5)

                            // Geometry card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.s(38)
                                radius: root.s(7)
                                color: root.theme ? Qt.alpha(root.theme.surface1, 0.55) : "#313244"

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.s(5)
                                    spacing: 1
                                    PluginText {
                                        text: root.t("info_geometry", "Geometry")
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(8.5)
                                        color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                    }
                                    PluginText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: (root.selectedWindow && root.selectedWindow.w > 0)
                                            ? (root.selectedWindow.w + "×" + root.selectedWindow.h + " @ " + root.selectedWindow.x + "," + root.selectedWindow.y)
                                            : "—"
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(10)
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            // Workspace / Output card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.s(38)
                                radius: root.s(7)
                                color: root.theme ? Qt.alpha(root.theme.surface1, 0.55) : "#313244"

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.s(5)
                                    spacing: 1
                                    PluginText {
                                        text: root.t("info_workspace", "Workspace")
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(8.5)
                                        color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                    }
                                    PluginText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: root.selectedWindow
                                            ? (root.t("ws_short", "WS") + " " + root.selectedWindow.workspaceLabel + (root.selectedWindow.output ? (" · " + root.selectedWindow.output) : ""))
                                            : "—"
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(10)
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            // Memory & CPU card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.s(38)
                                radius: root.s(7)
                                color: root.theme ? Qt.alpha(root.theme.surface1, 0.55) : "#313244"

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.s(5)
                                    spacing: 1
                                    PluginText {
                                        text: root.t("info_memory", "Memory") + " / " + root.t("info_cpu", "CPU")
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(8.5)
                                        color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                    }
                                    PluginText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: (root.selectedWindow && root.selectedWindow.rssKiB > 0)
                                            ? (Util.formatMemory(root.selectedWindow.rssKiB) + " · " + Util.formatCpu(root.selectedWindow.cpuPct))
                                            : "—"
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(10)
                                        font.weight: Font.DemiBold
                                        color: root.theme ? root.theme.blue : "#89b4fa"
                                    }
                                }
                            }

                            // Process & Uptime card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.s(38)
                                radius: root.s(7)
                                color: root.theme ? Qt.alpha(root.theme.surface1, 0.55) : "#313244"

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.s(5)
                                    spacing: 1
                                    PluginText {
                                        text: root.t("info_process", "Process") + " / " + root.t("info_uptime", "Uptime")
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(8.5)
                                        color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                    }
                                    PluginText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: {
                                            let w = root.selectedWindow;
                                            if (!w || w.pid <= 0) return "—";
                                            let extra = w.etime ? (" · " + Util.formatElapsed(w.etime)) : "";
                                            return "PID " + w.pid + extra;
                                        }
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(10)
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }

                        // Notice when exec permission is revoked
                        PluginText {
                            Layout.fillWidth: true
                            visible: !!root.svc && !root.svc.hasExecPerm
                            wrapMode: Text.WordWrap
                            text: root.t("exec_limited", "Advanced controls and metrics require the exec permission.")
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(10)
                            color: root.accentWarn
                        }

                        // Primary Window Controls Grid
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: root.s(6)
                            rowSpacing: root.s(5)

                            PluginButton {
                                Layout.fillWidth: true
                                implicitHeight: root.s(26)
                                horizontalPadding: root.s(8)
                                icon: "󰁔"
                                text: root.t("action_focus", "Focus")
                                accentColor: root.theme ? root.theme.mauve : "#cba6f7"
                                textColor: root.theme ? root.theme.crust : "#11111b"
                                onClicked: if (root.selectedWindow) root.activateWindow(root.selectedWindow)
                            }

                            PluginButton {
                                Layout.fillWidth: true
                                implicitHeight: root.s(26)
                                horizontalPadding: root.s(8)
                                enabled: !!root.svc && root.svc.richControlsAvailable
                                opacity: enabled ? 1 : 0.45
                                icon: "󰹙"
                                text: (root.selectedWindow && root.selectedWindow.floating)
                                    ? root.t("action_tile", "Tile")
                                    : root.t("action_float", "Float")
                                onClicked: if (root.svc && root.selectedWindow) root.svc.toggleFloating(root.selectedWindow)
                            }

                            PluginButton {
                                Layout.fillWidth: true
                                implicitHeight: root.s(26)
                                horizontalPadding: root.s(8)
                                enabled: !!root.svc && root.svc.richControlsAvailable
                                opacity: enabled ? 1 : 0.45
                                icon: "󰊓"
                                text: root.t("action_fullscreen", "Fullscreen")
                                onClicked: if (root.svc && root.selectedWindow) root.svc.toggleFullscreen(root.selectedWindow)
                            }

                            PluginButton {
                                Layout.fillWidth: true
                                implicitHeight: root.s(26)
                                horizontalPadding: root.s(8)
                                visible: !!root.svc && root.svc.supportsPin
                                icon: "󰐃"
                                text: (root.selectedWindow && root.selectedWindow.pinned)
                                    ? root.t("action_unpin", "Unpin")
                                    : root.t("action_pin", "Pin")
                                onClicked: if (root.svc && root.selectedWindow) root.svc.togglePin(root.selectedWindow)
                            }
                        }

                        // Float size presets + Center
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.s(5)
                            visible: !!root.svc && root.svc.supportsCenterAndResize

                            PluginText {
                                text: root.t("resize_title", "Float size")
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(10)
                                color: root.theme ? root.theme.subtext0 : "#a6adc8"
                            }

                            Item { Layout.fillWidth: true }

                            Repeater {
                                model: [50, 70, 90]
                                delegate: PluginButton {
                                    required property int modelData
                                    implicitHeight: root.s(24)
                                    horizontalPadding: root.s(8)
                                    textFontSize: root.s(10.5)
                                    text: modelData + "%"
                                    onClicked: if (root.svc && root.selectedWindow) root.svc.resizeFloatingPercent(root.selectedWindow, modelData)
                                }
                            }

                            PluginIconButton {
                                size: root.s(24)
                                iconFontSize: root.s(13)
                                icon: "󰘖"
                                onClicked: if (root.svc && root.selectedWindow) root.svc.centerWindow(root.selectedWindow)
                            }
                        }

                        // Move to workspace strip + Follow toggle
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: root.s(4)
                            visible: !!root.svc && root.svc.richControlsAvailable

                            RowLayout {
                                Layout.fillWidth: true

                                PluginText {
                                    text: root.t("move_ws_title", "Move to workspace")
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(10)
                                    color: root.theme ? root.theme.subtext0 : "#a6adc8"
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    height: root.s(18)
                                    width: followTxt.implicitWidth + root.s(12)
                                    radius: height / 2
                                    color: root.moveFollow
                                        ? (root.theme ? Qt.alpha(root.theme.mauve, 0.28) : "#443366")
                                        : (root.theme ? Qt.alpha(root.theme.surface1, 0.7) : "#313244")

                                    PluginText {
                                        id: followTxt
                                        anchors.centerIn: parent
                                        text: (root.moveFollow ? "󰄬 " : "") + root.t("follow_toggle", "Follow")
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(9.5)
                                        color: root.moveFollow
                                            ? (root.theme ? root.theme.mauve : "#cba6f7")
                                            : (root.theme ? root.theme.subtext0 : "#a6adc8")
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.moveFollow = !root.moveFollow
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.s(4)

                                Repeater {
                                    model: root.moveTargets

                                    delegate: Rectangle {
                                        id: mvBtn
                                        required property int modelData
                                        readonly property bool isHere: root.selectedWindow && root.selectedWindow.workspaceId === modelData

                                        Layout.fillWidth: true
                                        Layout.preferredHeight: root.s(24)
                                        radius: root.s(6)
                                        color: isHere
                                            ? (root.theme ? Qt.alpha(root.theme.mauve, 0.3) : "#443366")
                                            : (mvHover.hovered
                                                ? (root.theme ? root.theme.surface2 : "#585b70")
                                                : (root.theme ? Qt.alpha(root.theme.surface1, 0.8) : "#313244"))

                                        HoverHandler { id: mvHover }

                                        PluginText {
                                            anchors.centerIn: parent
                                            text: String(mvBtn.modelData)
                                            textFormat: Text.PlainText
                                            font.pixelSize: root.s(10.5)
                                            font.weight: mvBtn.isHere ? Font.Bold : Font.Medium
                                            color: mvBtn.isHere
                                                ? (root.theme ? root.theme.mauve : "#cba6f7")
                                                : (root.theme ? root.theme.text : "#cdd6f4")
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: !mvBtn.isHere
                                            cursorShape: mvBtn.isHere ? Qt.ArrowCursor : Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.svc && root.selectedWindow) {
                                                    root.svc.moveToWorkspace(root.selectedWindow, mvBtn.modelData, root.moveFollow);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Danger row: Close & 2-step Kill
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.s(6)
                            visible: !!root.svc && root.svc.richControlsAvailable

                            PluginButton {
                                Layout.fillWidth: true
                                implicitHeight: root.s(26)
                                horizontalPadding: root.s(8)
                                icon: "󰅖"
                                text: root.t("action_close", "Close")
                                accentColor: root.theme ? Qt.alpha(root.theme.red, 0.2) : "#442222"
                                textColor: root.theme ? root.theme.red : "#f38ba8"
                                onClicked: if (root.svc && root.selectedWindow) root.svc.closeWindow(root.selectedWindow)
                            }

                            PluginButton {
                                Layout.fillWidth: true
                                visible: !!root.svc && root.svc.supportsForceKill
                                implicitHeight: root.s(26)
                                horizontalPadding: root.s(8)
                                readonly property bool armed: root.selectedWindow && root.armedKillId === root.selectedWindow.id
                                icon: "󰚌"
                                text: armed
                                    ? root.t("action_kill_confirm", "Confirm kill")
                                    : root.t("action_kill", "Kill")
                                accentColor: armed
                                    ? (root.theme ? root.theme.red : "#f38ba8")
                                    : (root.theme ? Qt.alpha(root.theme.surface1, 0.85) : "#313244")
                                textColor: armed
                                    ? (root.theme ? root.theme.crust : "#11111b")
                                    : (root.theme ? root.theme.red : "#f38ba8")
                                onClicked: if (root.selectedWindow) root.triggerKill(root.selectedWindow)
                            }
                        }
                    }
                }
            }
        }

        // --- Footer summary bar ---
        RowLayout {
            Layout.fillWidth: true
            spacing: root.s(10)

            PluginText {
                text: (root.svc && root.svc.compositorName ? root.svc.compositorName : "Wayland")
                    + " · " + root.t("ws_short", "WS") + " " + (root.svc ? root.svc.activeWorkspaceId : 1)
                textFormat: Text.PlainText
                font.pixelSize: root.s(10.5)
                color: root.theme ? root.theme.subtext0 : "#a6adc8"
            }

            PluginText {
                visible: !!root.svc && root.svc.floatingCount > 0
                text: "󰹙 " + (root.svc ? root.svc.floatingCount : 0)
                textFormat: Text.PlainText
                font.pixelSize: root.s(10.5)
                color: root.accentWarn
            }

            PluginText {
                visible: !!root.svc && root.svc.xwaylandCount > 0
                text: "X11: " + (root.svc ? root.svc.xwaylandCount : 0)
                textFormat: Text.PlainText
                font.pixelSize: root.s(10.5)
                color: root.theme ? root.theme.subtext0 : "#a6adc8"
            }

            Item { Layout.fillWidth: true }

            PluginText {
                text: "↑↓ · Enter · Esc"
                textFormat: Text.PlainText
                font.pixelSize: root.s(10)
                color: root.theme ? Qt.alpha(root.theme.subtext0, 0.7) : "#7f849c"
            }
        }
    }
    }
}
