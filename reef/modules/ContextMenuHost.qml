import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components

// The desktop's context menus on one monitor (ContextMenus): an Overlay-layer surface, so a
// window or panel never covers a menu. It's mapped only while a menu is open here (or fading
// out); then it spans the screen, takes the keyboard, and a click anywhere else closes the
// menu. Frosted, the compositor blurs behind each of the menu's cards.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property string screenName: modelData?.name ?? ""
    readonly property bool open: ContextMenus.open && ContextMenus.screen === screenName

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "reef-menu"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    visible: open || popup.card.opacity > 0.01
    mask: Region { item: popup.open ? popup : null }

    // Shown or replaced on this screen: the popup follows the service.
    Connections {
        target: ContextMenus
        function onSerialChanged() {
            if (ContextMenus.screen !== root.screenName)
                return;
            popup.open = false;
            popup.model = ContextMenus.model;
            popup.header = ContextMenus.header;
            popup.side = ContextMenus.side;
            popup.anchorRect = ContextMenus.anchorRect;
            popup.open = true;
        }
    }
    onOpenChanged: if (!open) popup.open = false
    // A live menu's new model (ContextMenus.update).
    Connections {
        target: ContextMenus
        function onModelChanged() {
            if (root.open && popup.open)
                popup.model = ContextMenus.model;
        }
    }
    property string _registeredAs: ""
    Component.onCompleted: {
        _registeredAs = screenName;
        ContextMenus.registerHost(screenName, root);
    }
    Component.onDestruction: ContextMenus.registerHost(_registeredAs, null)
    // Anything that takes the screen closes it.
    Connections {
        target: PanelState
        function onPanelChanged() { ContextMenus.hide(); }
    }

    ContextMenuPopup {
        id: popup
        anchors.fill: parent
        Accessible.name: ContextMenus.name
        onDismissed: ContextMenus.hide()
    }

    // An app's window opening (or the workspace changing) under a menu closes it.
    Connections {
        target: Hyprland
        enabled: root.open
        function onRawEvent(event) {
            if (["openwindow", "workspacev2", "activespecialv2", "fullscreen"].includes(event.name))
                ContextMenus.hide();
        }
    }
    Item { id: noBlur }
    BackgroundEffect.blurRegion: Region {
        Region { item: noBlur }
        // One per group card (menus have a handful), so the gaps between them stay clear.
        ContextMenuCardFrost { index: 0; popup: popup; host: root }
        ContextMenuCardFrost { index: 1; popup: popup; host: root }
        ContextMenuCardFrost { index: 2; popup: popup; host: root }
        ContextMenuCardFrost { index: 3; popup: popup; host: root }
        ContextMenuCardFrost { index: 4; popup: popup; host: root }
        ContextMenuCardFrost { index: 5; popup: popup; host: root }
        ContextMenuCardFrost { index: 6; popup: popup; host: root }
        ContextMenuCardFrost { index: 7; popup: popup; host: root }
    }
}
