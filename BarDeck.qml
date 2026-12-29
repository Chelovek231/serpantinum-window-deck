pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.sdk
import "DeckUtil.js" as Util

BarFace {
    id: root

    padding: root.isVertical ? root.s(4) : root.s(10)

    readonly property var svc: (plugin && plugin.main && plugin.main.deckService) ? plugin.main.deckService : null
    readonly property bool hasComp: svc ? svc.hasCompositorPerm : false
    readonly property var focused: svc ? svc.focusedWindow : null
    readonly property int winCount: svc ? svc.windows.length : 0
    readonly property int wsId: svc ? svc.activeWorkspaceId : 1
    readonly property bool showTitle: svc ? svc.showBarTitle : true

    readonly property string focusedIcon: focused ? focused.icon : "󱂬"
    readonly property string focusedTitle: focused ? focused.title : (plugin ? plugin.t("bar_desktop", "Desktop") : "Desktop")
    readonly property string focusedApp: focused ? focused.shortApp : (plugin ? plugin.t("bar_desktop", "Desktop") : "Desktop")

    property real _iconPopScale: 1.0
    property real _tapBounce: 1.0
    property bool _ready: false

    Component.onCompleted: _ready = true

    onFocusedIconChanged: {
        if (_ready && !isPreview) iconPopAnim.restart();
    }

    onWsIdChanged: {
        if (_ready && !isPreview) iconPopAnim.restart();
    }

    SequentialAnimation {
        id: iconPopAnim
        NumberAnimation { target: root; property: "_iconPopScale"; to: 1.22; duration: 90; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "_iconPopScale"; to: 1.0; duration: 190; easing.type: Easing.OutBack }
    }

    SequentialAnimation {
        id: tapBounceAnim
        NumberAnimation { target: root; property: "_tapBounce"; to: 0.93; duration: 70; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "_tapBounce"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
    }

    HoverHandler {
        id: barHover
        enabled: !root.isPreview
    }

    tooltip: {
        if (!plugin) return "";
        if (!hasComp) return plugin.t("no_compositor_perm", "Compositor permission required");
        return plugin.t("bar_tooltip", "{title}\n{app} · WS {ws} · {count} open ({comp})")
            .replace("{title}", focusedTitle)
            .replace("{app}", focusedApp)
            .replace("{ws}", String(wsId))
            .replace("{count}", String(winCount))
            .replace("{comp}", svc && svc.compositorName ? svc.compositorName : "Wayland");
    }

    onClicked: {
        if (root.isPreview) return;
        tapBounceAnim.restart();
        root.togglePopup("deck");
    }

    onMiddleClicked: {
        if (root.isPreview) return;
        tapBounceAnim.restart();
        if (svc && focused && svc.richControlsAvailable) {
            svc.toggleFloating(focused);
        } else {
            root.togglePopup("deck");
        }
    }

    onScrolled: function(delta) {
        if (root.isPreview || !svc || !hasComp) return;
        iconPopAnim.restart();
        if (delta > 0) svc.cycleWorkspace(-1);
        else if (delta < 0) svc.cycleWorkspace(1);
    }

    // Use a single Loader so BarFace's childrenRect measures ONLY the active orientation
    Loader {
        id: layoutLoader
        sourceComponent: root.isVertical ? verticalFace : horizontalFace
        scale: root._tapBounce * (barHover.hovered ? 1.02 : 1.0)
        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
    }

    Component {
        id: horizontalFace

        RowLayout {
            spacing: root.s(6)
            height: root.barHeight

            Item {
                Layout.preferredWidth: root.s(18)
                Layout.preferredHeight: root.s(18)
                Layout.alignment: Qt.AlignVCenter

                PluginIcon {
                    anchors.centerIn: parent
                    scale: root._iconPopScale
                    text: root.focusedIcon
                    font.pixelSize: root.s(14)
                    color: (root.plugin && root.plugin.theme) ? root.plugin.theme.mauve : "#cba6f7"
                }
            }

            PluginText {
                Layout.alignment: Qt.AlignVCenter
                visible: root.showTitle && text !== ""
                Layout.maximumWidth: root.s(150)
                text: root.hasComp ? root.focusedTitle : (root.plugin ? root.plugin.t("name", "Window Deck") : "Window Deck")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: root.s(12)
                font.weight: Font.Medium
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                visible: root.hasComp
                Layout.preferredHeight: root.s(18)
                Layout.preferredWidth: countRow.implicitWidth + root.s(10)
                radius: Layout.preferredHeight / 2
                color: (root.plugin && root.plugin.theme)
                    ? (barHover.hovered ? root.plugin.theme.surface2 : root.plugin.theme.surface1)
                    : "#45475a"

                Behavior on color { ColorAnimation { duration: 160 } }

                RowLayout {
                    id: countRow
                    anchors.centerIn: parent
                    spacing: root.s(4)

                    PluginText {
                        Layout.alignment: Qt.AlignVCenter
                        text: String(root.winCount)
                        textFormat: Text.PlainText
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: root.s(10.5)
                        font.weight: Font.DemiBold
                        color: (root.plugin && root.plugin.theme) ? root.plugin.theme.text : "#cdd6f4"
                    }

                    PluginText {
                        Layout.alignment: Qt.AlignVCenter
                        text: "·"
                        textFormat: Text.PlainText
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: root.s(10)
                        color: (root.plugin && root.plugin.theme) ? root.plugin.theme.subtext0 : "#a6adc8"
                    }

                    PluginText {
                        Layout.alignment: Qt.AlignVCenter
                        text: String(root.wsId)
                        textFormat: Text.PlainText
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: root.s(10.5)
                        font.weight: Font.Bold
                        color: (root.plugin && root.plugin.theme) ? root.plugin.theme.mauve : "#cba6f7"
                    }
                }
            }
        }
    }

    Component {
        id: verticalFace

        ColumnLayout {
            spacing: root.s(3)
            width: root.barHeight

            Item {
                Layout.preferredWidth: root.s(18)
                Layout.preferredHeight: root.s(18)
                Layout.alignment: Qt.AlignHCenter

                PluginIcon {
                    anchors.centerIn: parent
                    scale: root._iconPopScale
                    text: root.focusedIcon
                    font.pixelSize: root.s(14)
                    color: (root.plugin && root.plugin.theme) ? root.plugin.theme.mauve : "#cba6f7"
                }
            }

            PluginText {
                Layout.alignment: Qt.AlignHCenter
                visible: root.hasComp
                text: String(root.winCount)
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: root.s(10)
                font.weight: Font.DemiBold
            }
        }
    }
}
