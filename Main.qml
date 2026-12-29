import QtQuick
import qs.sdk

PluginMain {
    id: root

    readonly property alias deckService: sharedDeckService

    DeckService {
        id: sharedDeckService
        plugin: root.plugin
    }

    function toggleDeck(anchor) {
        if (!plugin) return;
        plugin.popups.toggle("deck", anchor || null);
    }

    function openDeck(anchor) {
        if (!plugin) return;
        plugin.popups.open("deck", anchor || null);
    }

    function closeDeck() {
        if (!plugin) return;
        plugin.popups.close("deck");
    }

    Ipc {
        function toggle() {
            root.toggleDeck(null);
        }

        function open() {
            root.openDeck(null);
        }

        function close() {
            root.closeDeck();
        }
    }
}
