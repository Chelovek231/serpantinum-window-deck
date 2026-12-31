pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk
import qs.reusables
import "DeckUtil.js" as Util

Rectangle {
    id: root

    property var plugin: null
    property var windows: []
    property int workspaceId: 1
    property string selectedId: ""
    property bool interactive: true
    property bool animateTiles: true

    signal windowSelected(string id)
    signal windowActivated(string id)

    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property real pad: plugin ? plugin.s(6) : 6
    readonly property var rects: Util.computeMiniMapRects(
        windows,
        workspaceId,
        Math.max(10, width - pad * 2),
        Math.max(10, height - pad * 2)
    )

    radius: theme ? theme.borderRadius : 10
    color: mapGlass.active ? "transparent" : (theme ? Qt.alpha(theme.surface1, elementOpacity) : "#313244")
    clip: true

    GlassFill {
        id: mapGlass
        z: -1
        anchors.fill: parent
        radius: parent.radius
        tintColor: root.theme ? root.theme.surface1 : "#313244"
        tintAmount: 0.22
    }

    // Subtle solid monitor grid lines
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: root.theme ? root.theme.surface0 : "#1e1e2e"
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: root.theme ? root.theme.surface0 : "#1e1e2e"
    }

    Item {
        id: stage
        anchors.fill: parent
        anchors.margins: root.pad

        Repeater {
            model: root.rects

            delegate: Rectangle {
                id: tile
                required property var modelData
                readonly property bool isSelected: modelData.id === root.selectedId
                readonly property bool isFocused: modelData.focused === true
                readonly property bool isHovered: root.interactive && tileHover.hovered

                // 1px inset creates a clean borderless channel between adjacent tiled windows
                x: modelData.x + 1
                y: modelData.y + 1
                width: Math.max(12, modelData.w - 2)
                height: Math.max(10, modelData.h - 2)
                z: modelData.zOrder + (isSelected ? 50 : 0) + (isHovered ? 60 : 0)
                scale: (root.interactive && tileMouse.pressed) ? 0.95 : (isHovered ? 1.035 : 1.0)
                radius: Math.max(3, Math.min(6, (root.theme ? root.theme.borderRadius : 8) * 0.5))

                color: {
                    if (!root.theme) return isSelected ? "#cba6f7" : "#45475a";
                    let tileBase = root.theme.surface2;
                    if (isSelected) return Qt.tint(tileBase, Qt.alpha(root.theme.mauve, isHovered ? 0.48 : 0.36));
                    if (isFocused) return Qt.tint(tileBase, Qt.alpha(root.theme.blue, isHovered ? 0.42 : 0.30));
                    if (modelData.floating) return Qt.tint(tileBase, Qt.alpha(root.theme.peach, isHovered ? 0.40 : 0.28));
                    return isHovered ? Qt.tint(tileBase, Qt.alpha(root.theme.text, 0.10)) : tileBase;
                }

                Behavior on x { enabled: root.animateTiles; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: root.animateTiles; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: root.animateTiles; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: root.animateTiles; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on scale { enabled: root.animateTiles; NumberAnimation { duration: 150; easing.type: Easing.OutQuint } }
                Behavior on color { enabled: root.animateTiles; ColorAnimation { duration: 150 } }

                HoverHandler {
                    id: tileHover
                    enabled: root.interactive
                }

                Column {
                    anchors.centerIn: parent
                    width: parent.width - 6
                    spacing: 1
                    visible: parent.width >= 20 && parent.height >= 16

                    PluginIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.icon
                        font.pixelSize: Math.max(9, Math.min(13, tile.height * 0.42))
                        color: {
                            if (!root.theme) return "#cdd6f4";
                            if (tile.isSelected) return root.theme.mauve;
                            if (tile.isFocused) return root.theme.blue;
                            return root.theme.text;
                        }
                        Behavior on color { enabled: root.animateTiles; ColorAnimation { duration: 150 } }
                    }

                    PluginText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width
                        visible: tile.width >= 44 && tile.height >= 30
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tile.modelData.shortApp
                        textFormat: Text.PlainText
                        font.pixelSize: root.plugin ? root.plugin.s(8.5) : 8.5
                        color: root.theme ? root.theme.subtext0 : "#a6adc8"
                    }
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    enabled: root.interactive
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.windowSelected(tile.modelData.id)
                    onDoubleClicked: root.windowActivated(tile.modelData.id)
                }
            }
        }
    }

    PluginText {
        anchors.centerIn: parent
        visible: root.rects.length === 0
        text: root.plugin ? root.plugin.t("no_windows", "No open windows") : "No open windows"
        textFormat: Text.PlainText
        font.pixelSize: root.plugin ? root.plugin.s(10.5) : 10.5
        color: root.theme ? root.theme.subtext0 : "#a6adc8"
    }
}
