pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.sdk
import qs.reusables
import "DeckUtil.js" as Util

Popup {
    id: root
    focus: true

    readonly property var svc: (plugin && plugin.main && plugin.main.deckService) ? plugin.main.deckService : null
    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property bool liquidGlass: theme ? Boolean(theme.liquidGlass) : false
    readonly property color accentWarn: (theme && theme.peach) ? theme.peach : "#fab387"
    function s(v) { return plugin ? plugin.s(v) : v; }
    function t(k, fb) { return plugin ? plugin.t(k, fb) : fb; }
    function surf(c) { return liquidGlass ? c : Qt.alpha(c, elementOpacity); }
    function chipBg(c) { return Qt.alpha(c, liquidGlass ? 0.35 : elementOpacity); }

    property bool _subscribed: false
    property string searchQuery: ""
    // 0 = All workspaces, >0 = specific workspaceId, -2 = Floating only
    property int workspaceFilter: 0
    property string sortBy: "workspace"
    property string selectedId: ""
    property bool moveFollow: false
    property string armedKillId: ""
    property real introFrame: 0.0
    property real introHeader: 0.0
    property real introPills: 0.0
    property real introList: 0.0
    property real introInspector: 0.0
    property real introFooter: 0.0
    property real listSwitchProgress: 1.0
    property real inspectorProgress: 1.0
    property real killShakeX: 0.0
    property string _lastInspectedId: ""
    property bool _allowMapAnim: false
    property bool _userSelected: false
    property var _exitCallback: null

    function _resetIntroStages() {
        introFrame = 0.0;
        introHeader = 0.0;
        introPills = 0.0;
        introList = 0.0;
        introInspector = 0.0;
        introFooter = 0.0;
    }

    function _stopTransientAnims() {
        introAnim.stop();
        listSwitchAnim.stop();
        inspectorSwitchAnim.stop();
        killShakeAnim.stop();
        refreshSpinAnim.stop();
        if (typeof refreshBtn !== "undefined" && refreshBtn) refreshBtn.rotation = 0;
        killShakeX = 0.0;
        listSwitchProgress = 1.0;
        inspectorProgress = 1.0;
    }

    function startExit(onFinished) {
        _stopTransientAnims();
        _exitCallback = onFinished || null;
        exitAnim.restart();
    }

    ParallelAnimation {
        id: introAnim

        NumberAnimation {
            target: root
            property: "introFrame"
            from: 0.0
            to: 1.0
            duration: 240
            easing.type: Easing.OutCubic
        }

        SequentialAnimation {
            PauseAnimation { duration: 25 }
            NumberAnimation {
                target: root
                property: "introHeader"
                from: 0.0
                to: 1.0
                duration: 220
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            PauseAnimation { duration: 60 }
            NumberAnimation {
                target: root
                property: "introPills"
                from: 0.0
                to: 1.0
                duration: 230
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            PauseAnimation { duration: 90 }
            NumberAnimation {
                target: root
                property: "introList"
                from: 0.0
                to: 1.0
                duration: 260
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            PauseAnimation { duration: 120 }
            NumberAnimation {
                target: root
                property: "introInspector"
                from: 0.0
                to: 1.0
                duration: 280
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            PauseAnimation { duration: 145 }
            NumberAnimation {
                target: root
                property: "introFooter"
                from: 0.0
                to: 1.0
                duration: 210
                easing.type: Easing.OutCubic
            }
        }
    }

    SequentialAnimation {
        id: exitAnim
        NumberAnimation {
            target: root
            property: "introFrame"
            to: 0.0
            duration: 140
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

    NumberAnimation {
        id: listSwitchAnim
        target: root
        property: "listSwitchProgress"
        from: 0.0
        to: 1.0
        duration: 180
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: inspectorSwitchAnim
        target: root
        property: "inspectorProgress"
        from: 0.0
        to: 1.0
        duration: 200
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: killShakeAnim
        NumberAnimation { target: root; property: "killShakeX"; to: -5; duration: 40; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "killShakeX"; to: 5; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "killShakeX"; to: -3; duration: 45; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "killShakeX"; to: 2; duration: 40; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "killShakeX"; to: 0; duration: 35; easing.type: Easing.OutQuad }
    }

    NumberAnimation {
        id: refreshSpinAnim
        target: refreshBtn
        property: "rotation"
        from: 0
        to: 360
        duration: 420
        easing.type: Easing.OutCubic
    }

    Timer {
        id: mapAnimEnableTimer
        interval: 280
        repeat: false
        onTriggered: root._allowMapAnim = true
    }

    function _triggerListTransition() {
        if (!root.shown) return;
        listSwitchAnim.restart();
    }

    onWorkspaceFilterChanged: _triggerListTransition()
    onSortByChanged: _triggerListTransition()
    onSearchQueryChanged: _triggerListTransition()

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
        if (svc && svc.focusedWindow) {
            let foc = svc.focusedWindow;
            for (let k = 0; k < list.length; k++) {
                if (list[k].id === foc.id) return list[k];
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

    onSelectedWindowChanged: {
        let newId = selectedWindow ? selectedWindow.id : "";
        if (root.shown && newId !== "" && _lastInspectedId !== "" && newId !== _lastInspectedId) {
            inspectorSwitchAnim.restart();
        }
        _lastInspectedId = newId;
    }

    function _scrollToSelected() {
        if (!root.shown || typeof winListView === "undefined" || !winListView) return;
        let sel = root.selectedWindow;
        if (!sel) return;
        let list = root.filteredWindows;
        let idx = list.findIndex(w => w.id === sel.id);
        if (idx >= 0) {
            Qt.callLater(function() {
                if (root.shown && winListView && idx < winListView.count) {
                    winListView.positionViewAtIndex(idx, ListView.Center);
                }
            });
        }
    }

    function _selectFocusedWindow() {
        let foc = svc ? svc.focusedWindow : null;
        selectedId = (foc && foc.id) ? String(foc.id) : "";
        _scrollToSelected();
    }

    function _handleOpened() {
        exitAnim.stop();
        _exitCallback = null;
        _stopTransientAnims();
        _allowMapAnim = false;
        _userSelected = false;
        workspaceFilter = 0;
        mapAnimEnableTimer.restart();
        armedKillId = "";
        killResetTimer.stop();
        _selectFocusedWindow();
        _lastInspectedId = selectedWindow ? selectedWindow.id : "";
        _resetIntroStages();
        introAnim.restart();
        Qt.callLater(function() {
            if (root.shown && searchInput) searchInput.forceInputFocus();
            root._scrollToSelected();
        });
    }

    onShownChanged: {
        _syncSubscription();
        if (shown) {
            _handleOpened();
        } else {
            _stopTransientAnims();
            mapAnimEnableTimer.stop();
            _allowMapAnim = false;
            _userSelected = false;
            _lastInspectedId = "";
            selectedId = "";
            workspaceFilter = 0;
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
            _handleOpened();
        }
    }
    Component.onDestruction: {
        _stopTransientAnims();
        exitAnim.stop();
        mapAnimEnableTimer.stop();
        killResetTimer.stop();
        if (_subscribed && svc) svc.unsubscribe();
        _subscribed = false;
    }

    function selectById(id) {
        _userSelected = true;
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
            killShakeAnim.restart();
        }
    }

    Connections {
        target: root.svc
        function onFocusedWindowChanged() {
            if (root.shown && !root._userSelected && root.svc && root.svc.focusedWindow) {
                let focId = String(root.svc.focusedWindow.id || "");
                if (focId !== "" && root.selectedId !== focId) {
                    root.selectedId = focId;
                    root._lastInspectedId = focId;
                    root._scrollToSelected();
                }
            }
        }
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

    // Themed popup frame with global blur / liquid glass & smooth GPU intro/exit transition
    Item {
        id: popupFrame
        anchors.fill: parent
        opacity: root.introFrame
        scale: 0.94 + 0.06 * root.introFrame
        transform: Translate { y: root.s(10) * (1.0 - root.introFrame) }
        readonly property Item glassBackdropItem: bgBlur

    Rectangle {
        id: popupBg
        anchors.fill: parent
        radius: root.theme ? (root.theme.clampedBorderRadius !== undefined ? root.theme.clampedBorderRadius : root.theme.borderRadius) : 12
        color: root.theme ? Qt.alpha(root.theme.base, root.elementOpacity) : "#1e1e2e"

        WallpaperBlur {
            id: bgBlur
            z: -1
            anchors.fill: parent
            radius: parent.radius
            surfaceEnabled: root.shown
        }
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
            opacity: root.introHeader
            transform: Translate { y: root.s(6) * (1.0 - root.introHeader) }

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
                color: countPillGlass.active ? "transparent" : (root.theme ? root.chipBg(root.theme.surface1) : "#313244")

                GlassFill {
                    id: countPillGlass
                    z: -1
                    anchors.fill: parent
                    radius: parent.radius
                    tintColor: root.theme ? root.theme.surface1 : "#313244"
                    tintAmount: 0.22
                }

                Behavior on width { enabled: root.shown; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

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
                color: root.theme ? Qt.tint(root.theme.surface1, Qt.alpha(root.theme.blue, 0.18)) : "#223344"

                Behavior on width { enabled: root.shown; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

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
                id: refreshBtn
                visible: !!root.svc && root.svc.richControlsAvailable
                size: root.s(28)
                iconFontSize: root.s(14)
                icon: "󰑐"
                onClicked: {
                    refreshSpinAnim.restart();
                    if (root.svc) root.svc.refresh();
                }
            }
        }

        // --- Search + Workspace filter strip ---
        RowLayout {
            Layout.fillWidth: true
            spacing: root.s(8)
            opacity: root.introHeader
            transform: Translate { y: root.s(6) * (1.0 - root.introHeader) }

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
            Layout.preferredHeight: root.s(30)
            contentWidth: wsPillRow.implicitWidth + root.s(6)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            opacity: root.introPills
            transform: Translate { y: root.s(6) * (1.0 - root.introPills) }

            Row {
                id: wsPillRow
                x: root.s(2)
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.s(6)

                // "All" pill
                Rectangle {
                    id: allPill
                    height: root.s(26)
                    width: allLabel.implicitWidth + root.s(18)
                    radius: root.theme ? root.theme.borderRadius : 8
                    scale: allMouse.pressed ? 0.94 : (allHover.hovered ? 1.04 : 1.0)
                    color: {
                        if (root.workspaceFilter === 0) return root.theme ? root.theme.mauve : "#cba6f7";
                        if (allPillGlass.active) return "transparent";
                        if (!root.theme) return "#313244";
                        return root.chipBg(allHover.hovered ? root.theme.surface2 : root.theme.surface1);
                    }

                    GlassFill {
                        id: allPillGlass
                        z: -1
                        anchors.fill: parent
                        radius: parent.radius
                        allowed: root.workspaceFilter !== 0
                        tintColor: root.theme ? (allHover.hovered ? root.theme.surface2 : root.theme.surface1) : "#313244"
                        tintAmount: allHover.hovered ? 0.32 : 0.22
                    }

                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                    Behavior on color { ColorAnimation { duration: 160 } }

                    HoverHandler { id: allHover }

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

                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        id: allMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.workspaceFilter = 0
                    }
                }

                // "Floating" filter pill (shown when floating windows exist)
                Rectangle {
                    id: floatPill
                    visible: !!root.svc && root.svc.floatingCount > 0
                    height: root.s(26)
                    width: floatLabel.implicitWidth + root.s(18)
                    radius: root.theme ? root.theme.borderRadius : 8
                    scale: floatMouse.pressed ? 0.94 : (floatHover.hovered ? 1.04 : 1.0)
                    color: {
                        if (root.workspaceFilter === -2) return root.accentWarn;
                        if (floatPillGlass.active) return "transparent";
                        if (!root.theme) return "#313244";
                        return root.chipBg(floatHover.hovered ? root.theme.surface2 : root.theme.surface1);
                    }

                    GlassFill {
                        id: floatPillGlass
                        z: -1
                        anchors.fill: parent
                        radius: parent.radius
                        allowed: root.workspaceFilter !== -2
                        tintColor: root.theme ? (floatHover.hovered ? root.theme.surface2 : root.theme.surface1) : "#313244"
                        tintAmount: floatHover.hovered ? 0.32 : 0.22
                    }

                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                    Behavior on color { ColorAnimation { duration: 160 } }

                    HoverHandler { id: floatHover }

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

                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        id: floatMouse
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
                        scale: wsMouse.pressed ? 0.94 : (wsHover.hovered ? 1.04 : 1.0)
                        color: {
                            if (!root.theme) return activeFilter ? "#cba6f7" : "#313244";
                            if (activeFilter) return root.theme.mauve;
                            if (wsPillGlass.active) return "transparent";
                            if (wsHover.hovered) return root.chipBg(root.theme.surface2);
                            if (isCurrentWs) return root.chipBg(Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.22)));
                            return root.chipBg(root.theme.surface1);
                        }

                        GlassFill {
                            id: wsPillGlass
                            z: -1
                            anchors.fill: parent
                            radius: parent.radius
                            allowed: !wsPill.activeFilter
                            tintColor: {
                                if (!root.theme) return "#313244";
                                if (wsHover.hovered) return root.theme.surface2;
                                if (wsPill.isCurrentWs) return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.28));
                                return root.theme.surface1;
                            }
                            tintAmount: wsHover.hovered ? 0.32 : 0.22
                        }

                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                        Behavior on color { ColorAnimation { duration: 160 } }

                        HoverHandler { id: wsHover }

                        PluginText {
                            id: wsText
                            anchors.centerIn: parent
                            text: root.t("ws_short", "WS") + " " + wsPill.modelData.label + " · " + wsPill.modelData.count
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(11)
                            font.weight: (wsPill.activeFilter || wsPill.isCurrentWs) ? Font.Bold : Font.Medium
                            color: wsPill.activeFilter
                                ? (root.theme ? root.theme.crust : "#11111b")
                                : (wsPill.isCurrentWs
                                    ? (root.theme ? root.theme.mauve : "#cba6f7")
                                    : (root.theme ? root.theme.text : "#cdd6f4"))

                            Behavior on color { ColorAnimation { duration: 150 } }
                        }

                        MouseArea {
                            id: wsMouse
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
                baseColor: root.surf(root.theme ? root.theme.surface0 : "#313244")
                clip: true
                opacity: root.introList
                transform: Translate {
                    x: -root.s(8) * (1.0 - root.introList)
                    y: root.s(6) * (1.0 - root.introList)
                }

                ListView {
                    id: winListView
                    anchors.fill: parent
                    anchors.margins: root.s(6)
                    spacing: root.s(5)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.filteredWindows
                    opacity: 0.45 + 0.55 * root.listSwitchProgress
                    transform: Translate { y: root.s(4) * (1.0 - root.listSwitchProgress) }

                    delegate: Rectangle {
                        id: winCard
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: root.selectedWindow && root.selectedWindow.id === modelData.id
                        readonly property bool isFocused: modelData.focused === true

                        x: root.s(2)
                        width: winListView.width - root.s(4)
                        height: root.s(56)
                        radius: root.theme ? root.theme.borderRadius : 8
                        scale: cardMouse.pressed ? 0.985 : (cardHover.hovered ? 1.008 : 1.0)
                        color: {
                            if (winCardGlass.active) return "transparent";
                            if (!root.theme) return isSelected ? "#45475a" : "#313244";
                            if (isSelected) return root.chipBg(Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.26)));
                            if (isFocused) return root.chipBg(Qt.tint(root.theme.surface1, Qt.alpha(root.theme.blue, cardHover.hovered ? 0.24 : 0.16)));
                            if (cardHover.hovered) return root.chipBg(root.theme.surface2);
                            return root.chipBg(root.theme.surface1);
                        }

                        GlassFill {
                            id: winCardGlass
                            z: -1
                            anchors.fill: parent
                            radius: parent.radius
                            tintColor: {
                                if (!root.theme) return "#313244";
                                if (winCard.isSelected) return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.34));
                                if (winCard.isFocused) return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.blue, cardHover.hovered ? 0.28 : 0.20));
                                if (cardHover.hovered) return root.theme.surface2;
                                return root.theme.surface1;
                            }
                            tintAmount: winCard.isSelected ? 0.34 : (cardHover.hovered ? 0.28 : 0.20)
                        }

                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                        Behavior on color { ColorAnimation { duration: 150 } }

                        HoverHandler { id: cardHover }

                        MouseArea {
                            id: cardMouse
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
                                scale: winCard.isSelected ? 1.06 : 1.0
                                color: {
                                    if (!root.theme) return "#313244";
                                    if (winCard.isFocused) return Qt.tint(root.theme.surface2, Qt.alpha(root.theme.mauve, 0.24));
                                    if (winCard.isSelected) return Qt.tint(root.theme.surface2, Qt.alpha(root.theme.mauve, 0.16));
                                    return root.theme.surface2;
                                }

                                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                Behavior on color { ColorAnimation { duration: 160 } }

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
                                        color: root.theme ? root.theme.surface2 : "#45475a"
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
                                        color: root.theme ? Qt.tint(root.theme.surface2, Qt.alpha(root.accentWarn, 0.30)) : "#453a2a"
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

                            // Inline quick buttons (smooth fade + slide on hover or selected)
                            Row {
                                id: quickActionsRow
                                readonly property bool reveal: cardHover.hovered || winCard.isSelected
                                spacing: root.s(2)
                                opacity: reveal ? 1.0 : 0.0
                                visible: opacity > 0.01
                                transform: Translate {
                                    x: quickActionsRow.reveal ? 0 : root.s(6)
                                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                }
                                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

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

                // Subtle borderless scroll indicator (avoids QtQuick.Controls dependency)
                Rectangle {
                    visible: winListView.contentHeight > winListView.height + 2
                    anchors.right: parent.right
                    anchors.rightMargin: root.s(2)
                    y: root.s(6) + winListView.visibleArea.yPosition * (winListView.height)
                    width: root.s(3)
                    height: Math.max(root.s(20), winListView.visibleArea.heightRatio * winListView.height)
                    radius: width / 2
                    color: root.theme ? root.theme.surface2 : "#585b70"
                    opacity: winListView.moving ? 0.95 : 0.45
                    Behavior on opacity { NumberAnimation { duration: 180 } }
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
                baseColor: root.surf(root.theme ? root.theme.surface0 : "#313244")
                clip: true
                opacity: root.introInspector
                transform: Translate {
                    x: root.s(8) * (1.0 - root.introInspector)
                    y: root.s(6) * (1.0 - root.introInspector)
                }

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
                        spacing: root.s(6)
                        opacity: 0.45 + 0.55 * root.inspectorProgress
                        transform: Translate { y: root.s(5) * (1.0 - root.inspectorProgress) }

                        // Selected window header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.s(8)

                            Rectangle {
                                Layout.preferredWidth: root.s(36)
                                Layout.preferredHeight: root.s(36)
                                radius: root.s(10)
                                scale: 0.88 + 0.12 * root.inspectorProgress
                                color: root.theme ? Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.24)) : "#313244"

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
                                        if (modelData.tone === "green") return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.green, 0.24));
                                        if (modelData.tone === "yellow") return Qt.tint(root.theme.surface1, Qt.alpha(root.accentWarn, 0.28));
                                        if (modelData.tone === "blue") return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.blue, 0.24));
                                        if (modelData.tone === "mauve") return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.24));
                                        if (modelData.tone === "red") return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.red, 0.24));
                                        return root.theme.surface2;
                                    }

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
                                color: geomCardGlass.active ? "transparent" : (root.theme ? root.chipBg(root.theme.surface1) : "#313244")

                                GlassFill {
                                    id: geomCardGlass
                                    z: -1
                                    anchors.fill: parent
                                    radius: parent.radius
                                    tintColor: root.theme ? root.theme.surface1 : "#313244"
                                    tintAmount: 0.22
                                }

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
                                color: wsCardGlass.active ? "transparent" : (root.theme ? root.chipBg(root.theme.surface1) : "#313244")

                                GlassFill {
                                    id: wsCardGlass
                                    z: -1
                                    anchors.fill: parent
                                    radius: parent.radius
                                    tintColor: root.theme ? root.theme.surface1 : "#313244"
                                    tintAmount: 0.22
                                }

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
                                color: memCardGlass.active ? "transparent" : (root.theme ? root.chipBg(root.theme.surface1) : "#313244")

                                GlassFill {
                                    id: memCardGlass
                                    z: -1
                                    anchors.fill: parent
                                    radius: parent.radius
                                    tintColor: root.theme ? root.theme.surface1 : "#313244"
                                    tintAmount: 0.22
                                }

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
                                color: procCardGlass.active ? "transparent" : (root.theme ? root.chipBg(root.theme.surface1) : "#313244")

                                GlassFill {
                                    id: procCardGlass
                                    z: -1
                                    anchors.fill: parent
                                    radius: parent.radius
                                    tintColor: root.theme ? root.theme.surface1 : "#313244"
                                    tintAmount: 0.22
                                }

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
                                    id: followPill
                                    height: root.s(18)
                                    width: followTxt.implicitWidth + root.s(12)
                                    radius: height / 2
                                    scale: followMouse.pressed ? 0.92 : (followHover.hovered ? 1.05 : 1.0)
                                    color: root.moveFollow
                                        ? (root.theme ? Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.28)) : "#443366")
                                        : (followHover.hovered
                                            ? (root.theme ? root.theme.surface2 : "#45475a")
                                            : (root.theme ? root.theme.surface1 : "#313244"))

                                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                                    Behavior on color { ColorAnimation { duration: 160 } }
                                    Behavior on width { enabled: root.shown; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                    HoverHandler { id: followHover }

                                    PluginText {
                                        id: followTxt
                                        anchors.centerIn: parent
                                        text: (root.moveFollow ? "󰄬 " : "") + root.t("follow_toggle", "Follow")
                                        textFormat: Text.PlainText
                                        font.pixelSize: root.s(9.5)
                                        color: root.moveFollow
                                            ? (root.theme ? root.theme.mauve : "#cba6f7")
                                            : (root.theme ? root.theme.subtext0 : "#a6adc8")

                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }

                                    MouseArea {
                                        id: followMouse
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
                                        scale: (!isHere && mvMouse.pressed) ? 0.90 : ((!isHere && mvHover.hovered) ? 1.06 : 1.0)
                                        color: {
                                            if (mvBtnGlass.active) return "transparent";
                                            if (isHere) return root.theme ? root.chipBg(Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.30))) : "#443366";
                                            if (mvHover.hovered) return root.theme ? root.chipBg(root.theme.surface2) : "#585b70";
                                            return root.theme ? root.chipBg(root.theme.surface1) : "#313244";
                                        }

                                        GlassFill {
                                            id: mvBtnGlass
                                            z: -1
                                            anchors.fill: parent
                                            radius: parent.radius
                                            tintColor: {
                                                if (!root.theme) return "#313244";
                                                if (mvBtn.isHere) return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.36));
                                                if (mvHover.hovered) return root.theme.surface2;
                                                return root.theme.surface1;
                                            }
                                            tintAmount: mvBtn.isHere ? 0.34 : (mvHover.hovered ? 0.30 : 0.22)
                                        }

                                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuint } }
                                        Behavior on color { ColorAnimation { duration: 150 } }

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

                                            Behavior on color { ColorAnimation { duration: 150 } }
                                        }

                                        MouseArea {
                                            id: mvMouse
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
                                accentColor: root.theme ? Qt.tint(root.theme.surface1, Qt.alpha(root.theme.red, 0.22)) : "#442222"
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
                                    : (root.theme ? root.theme.surface1 : "#313244")
                                textColor: armed
                                    ? (root.theme ? root.theme.crust : "#11111b")
                                    : (root.theme ? root.theme.red : "#f38ba8")
                                transform: Translate { x: root.killShakeX }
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
            opacity: root.introFooter
            transform: Translate { y: root.s(4) * (1.0 - root.introFooter) }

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
                color: root.theme ? root.theme.subtext0 : "#7f849c"
            }
        }
    }
    }
}
