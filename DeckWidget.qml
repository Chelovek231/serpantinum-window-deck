pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.sdk
import qs.reusables
import "DeckUtil.js" as Util

Widget {
    id: root

    minWidth: variant === "compact" ? 240 : 280
    minHeight: variant === "compact" ? 110 : 190
    maxWidth: 900
    maxHeight: variant === "compact" ? 148 : 680

    readonly property var svc: (!previewMode && plugin && plugin.main && plugin.main.deckService) ? plugin.main.deckService : null
    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property bool liquidGlass: theme ? Boolean(theme.liquidGlass) : false
    readonly property bool isCompact: variant === "compact"
    function s(v) { return plugin ? plugin.s(v) : v; }
    function t(k, fb) { return plugin ? plugin.t(k, fb) : fb; }
    function chipBg(c) { return Qt.alpha(c, liquidGlass ? 0.35 : elementOpacity); }

    property bool _subscribed: false
    property real widgetIntro: previewMode ? 1.0 : 0.0
    property real compactIconPop: 1.0
    property string _lastCompactIcon: ""
    readonly property var sampleWindows: previewMode ? Util.previewSampleWindows() : []
    readonly property var windows: previewMode ? sampleWindows : (svc ? svc.windows : [])
    readonly property var focused: {
        if (previewMode) return sampleWindows.length > 0 ? sampleWindows[0] : null;
        return svc ? svc.focusedWindow : null;
    }
    readonly property int activeWsId: previewMode ? 1 : (svc ? svc.activeWorkspaceId : 1)
    readonly property var workspaces: Util.collectWorkspaces(windows, activeWsId)

    NumberAnimation {
        id: widgetIntroAnim
        target: root
        property: "widgetIntro"
        from: 0.0
        to: 1.0
        duration: 240
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: compactIconPopAnim
        NumberAnimation { target: root; property: "compactIconPop"; to: 1.16; duration: 90; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "compactIconPop"; to: 1.0; duration: 180; easing.type: Easing.OutBack }
    }

    onFocusedChanged: {
        let ic = focused ? focused.icon : "󱂬";
        if (!previewMode && visible && _lastCompactIcon !== "" && ic !== _lastCompactIcon) {
            compactIconPopAnim.restart();
        }
        _lastCompactIcon = ic;
    }

    function _syncSubscription() {
        let want = !previewMode && visible && !!svc;
        if (want && !_subscribed) {
            _subscribed = true;
            svc.subscribe();
        } else if (!want && _subscribed) {
            _subscribed = false;
            if (svc) svc.unsubscribe();
        }
    }

    onVisibleChanged: {
        _syncSubscription();
        if (!previewMode && visible) {
            widgetIntro = 0.0;
            widgetIntroAnim.restart();
        } else if (!visible) {
            widgetIntroAnim.stop();
            compactIconPopAnim.stop();
        }
    }
    onPreviewModeChanged: {
        _syncSubscription();
        if (previewMode) {
            widgetIntroAnim.stop();
            widgetIntro = 1.0;
        }
    }
    onSvcChanged: _syncSubscription()
    Component.onCompleted: {
        _syncSubscription();
        _lastCompactIcon = focused ? focused.icon : "󱂬";
        if (!previewMode && visible) {
            widgetIntro = 0.0;
            widgetIntroAnim.restart();
        } else {
            widgetIntro = 1.0;
        }
    }
    Component.onDestruction: {
        widgetIntroAnim.stop();
        compactIconPopAnim.stop();
        if (_subscribed && svc) svc.unsubscribe();
        _subscribed = false;
    }

    PluginCard {
        id: widgetCard
        anchors.fill: parent
        baseColor: root.liquidGlass
            ? (root.theme ? root.theme.surface0 : "#313244")
            : (root.theme ? Qt.alpha(root.theme.surface0, root.elementOpacity) : "#313244")
        opacity: root.widgetIntro
        scale: 0.96 + 0.04 * root.widgetIntro
        transform: Translate { y: root.s(6) * (1.0 - root.widgetIntro) }
        readonly property Item glassBackdropItem: widgetBlur

        WallpaperBlur {
            id: widgetBlur
            z: -2
            anchors.fill: parent
            radius: parent.radius
            surfaceEnabled: root.visible && !root.previewMode
        }

        // --- Compact Active Window HUD variant ---
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.s(12)
            spacing: root.s(8)
            visible: root.isCompact

            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(10)

                Rectangle {
                    Layout.preferredWidth: root.s(38)
                    Layout.preferredHeight: root.s(38)
                    radius: root.s(10)
                    color: root.theme ? Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.24)) : "#313244"

                    PluginIcon {
                        anchors.centerIn: parent
                        scale: root.compactIconPop
                        text: root.focused ? root.focused.icon : "󱂬"
                        font.pixelSize: root.s(19)
                        color: root.theme ? root.theme.mauve : "#cba6f7"
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: root.s(2)

                    PluginText {
                        Layout.fillWidth: true
                        text: root.focused ? root.focused.title : root.t("bar_desktop", "Desktop")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: root.s(13)
                        font.weight: Font.Bold
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.s(6)

                        PluginText {
                            text: root.focused ? root.focused.shortApp : root.t("no_windows", "No open windows")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            Layout.maximumWidth: root.s(110)
                            font.pixelSize: root.s(10.5)
                            color: root.theme ? root.theme.subtext0 : "#a6adc8"
                        }

                        PluginText {
                            text: "· " + root.t("ws_short", "WS") + " " + root.activeWsId
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(10.5)
                            font.weight: Font.DemiBold
                            color: root.theme ? root.theme.mauve : "#cba6f7"
                        }

                        PluginText {
                            visible: !!root.focused && root.focused.rssKiB > 0
                            text: "· " + Util.formatMemory(root.focused ? root.focused.rssKiB : 0)
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(10.5)
                            color: root.theme ? root.theme.blue : "#89b4fa"
                        }

                        Item { Layout.fillWidth: true }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(6)

                PluginText {
                    visible: !!root.focused && root.focused.w > 0
                    text: root.focused ? (root.focused.w + "×" + root.focused.h) : ""
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(10)
                    color: root.theme ? root.theme.subtext0 : "#a6adc8"
                }

                PluginText {
                    visible: !!root.focused && root.focused.xwayland
                    text: "X11"
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(9.5)
                    font.weight: Font.Bold
                    color: root.theme ? root.theme.peach : "#fab387"
                }

                Item { Layout.fillWidth: true }

                PluginIconButton {
                    visible: !root.previewMode && !!root.svc && root.svc.richControlsAvailable && !!root.focused
                    size: root.s(26)
                    iconFontSize: root.s(13)
                    icon: "󰹙"
                    onClicked: if (root.svc && root.focused) root.svc.toggleFloating(root.focused)
                }

                PluginIconButton {
                    visible: !root.previewMode && !!root.svc && root.svc.richControlsAvailable && !!root.focused
                    size: root.s(26)
                    iconFontSize: root.s(13)
                    icon: "󰊓"
                    onClicked: if (root.svc && root.focused) root.svc.toggleFullscreen(root.focused)
                }

                PluginButton {
                    implicitHeight: root.s(26)
                    horizontalPadding: root.s(10)
                    textFontSize: root.s(10.5)
                    icon: "󱂬"
                    text: String(root.windows.length)
                    onClicked: {
                        if (!root.previewMode && root.plugin && root.plugin.main) {
                            root.plugin.main.toggleDeck(null);
                        }
                    }
                }
            }
        }

        // --- Full Mission Control desktop widget variant ---
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.s(12)
            spacing: root.s(8)
            visible: !root.isCompact

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(6)

                PluginIcon {
                    text: "󱂬"
                    font.pixelSize: root.s(15)
                    color: root.theme ? root.theme.mauve : "#cba6f7"
                }

                PluginText {
                    text: root.t("name", "Window Deck")
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(13)
                    font.weight: Font.Bold
                }

                Item { Layout.fillWidth: true }

                // Workspace switcher pills
                Row {
                    spacing: root.s(4)

                    Repeater {
                        model: root.workspaces.slice(0, 5)
                        delegate: Rectangle {
                            id: wWsPill
                            required property var modelData
                            readonly property bool isActive: modelData.id === root.activeWsId
                            height: root.s(20)
                            width: wLbl.implicitWidth + root.s(10)
                            radius: root.s(6)
                            scale: (!root.previewMode && wWsMouse.pressed) ? 0.92 : ((!root.previewMode && wWsHover.hovered) ? 1.07 : 1.0)
                            color: {
                                if (isActive) return root.theme ? root.theme.mauve : "#cba6f7";
                                if (wWsGlass.active) return "transparent";
                                if (!root.theme) return "#313244";
                                return root.chipBg(wWsHover.hovered ? root.theme.surface2 : root.theme.surface1);
                            }

                            GlassFill {
                                id: wWsGlass
                                z: -1
                                anchors.fill: parent
                                radius: parent.radius
                                allowed: !wWsPill.isActive && !root.previewMode
                                tintColor: root.theme ? (wWsHover.hovered ? root.theme.surface2 : root.theme.surface1) : "#313244"
                                tintAmount: wWsHover.hovered ? 0.30 : 0.20
                            }

                            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                            Behavior on color { ColorAnimation { duration: 150 } }

                            HoverHandler { id: wWsHover; enabled: !root.previewMode }

                            PluginText {
                                id: wLbl
                                anchors.centerIn: parent
                                text: wWsPill.modelData.label
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(10)
                                font.weight: Font.Bold
                                color: wWsPill.isActive
                                    ? (root.theme ? root.theme.crust : "#11111b")
                                    : (root.theme ? root.theme.text : "#cdd6f4")

                                Behavior on color { ColorAnimation { duration: 150 } }
                            }

                            MouseArea {
                                id: wWsMouse
                                anchors.fill: parent
                                enabled: !root.previewMode
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.svc) root.svc.focusWorkspace(wWsPill.modelData.id)
                            }
                        }
                    }
                }

                PluginIconButton {
                    size: root.s(22)
                    iconFontSize: root.s(12)
                    icon: "󰏌"
                    onClicked: {
                        if (!root.previewMode && root.plugin && root.plugin.main) {
                            root.plugin.main.toggleDeck(null);
                        }
                    }
                }
            }

            // Live Mini-Map
            MiniMapCanvas {
                Layout.fillWidth: true
                Layout.preferredHeight: root.s(84)
                plugin: root.plugin
                windows: root.windows
                workspaceId: root.activeWsId
                selectedId: root.focused ? root.focused.id : ""
                interactive: !root.previewMode
                onWindowSelected: function(id) {
                    if (!root.svc) return;
                    let target = root.windows.find(w => w.id === id);
                    if (target) root.svc.focusWindow(target);
                }
                onWindowActivated: function(id) {
                    if (!root.svc) return;
                    let target = root.windows.find(w => w.id === id);
                    if (target) root.svc.focusWindow(target);
                }
            }

            // Quick window rows
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: root.s(4)

                Repeater {
                    model: root.windows.slice(0, 4)

                    delegate: Rectangle {
                        id: wRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.s(26)
                        radius: root.s(6)
                        scale: (!root.previewMode && rowMouse.pressed) ? 0.985 : ((!root.previewMode && rowHover.hovered) ? 1.01 : 1.0)
                        color: {
                            if (wRowGlass.active) return "transparent";
                            if (!root.theme) return "#313244";
                            if (modelData.focused) return root.chipBg(Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.24)));
                            return root.chipBg(rowHover.hovered ? root.theme.surface2 : root.theme.surface1);
                        }

                        GlassFill {
                            id: wRowGlass
                            z: -1
                            anchors.fill: parent
                            radius: parent.radius
                            allowed: !root.previewMode
                            tintColor: {
                                if (!root.theme) return "#313244";
                                if (wRow.modelData.focused) return Qt.tint(root.theme.surface1, Qt.alpha(root.theme.mauve, 0.32));
                                return rowHover.hovered ? root.theme.surface2 : root.theme.surface1;
                            }
                            tintAmount: wRow.modelData.focused ? 0.32 : (rowHover.hovered ? 0.28 : 0.20)
                        }

                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                        Behavior on color { ColorAnimation { duration: 150 } }

                        HoverHandler { id: rowHover; enabled: !root.previewMode }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            enabled: !root.previewMode
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.svc) root.svc.focusWindow(wRow.modelData)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: root.s(8)
                            anchors.rightMargin: root.s(6)
                            spacing: root.s(6)

                            PluginIcon {
                                text: wRow.modelData.icon
                                font.pixelSize: root.s(12)
                                color: (root.theme && wRow.modelData.focused) ? root.theme.mauve : (root.theme ? root.theme.text : "#cdd6f4")
                            }

                            PluginText {
                                Layout.fillWidth: true
                                text: wRow.modelData.title
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.pixelSize: root.s(11)
                                font.weight: wRow.modelData.focused ? Font.DemiBold : Font.Normal
                            }

                            PluginText {
                                visible: wRow.modelData.rssKiB > 0
                                text: Util.formatMemory(wRow.modelData.rssKiB)
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(9.5)
                                color: root.theme ? root.theme.blue : "#89b4fa"
                            }

                            PluginText {
                                text: wRow.modelData.workspaceLabel
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(9.5)
                                color: root.theme ? root.theme.subtext0 : "#a6adc8"
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }
    }
}
