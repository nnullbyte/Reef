pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// Background apps (StatusNotifierItems), for the Flotsam cay. Passive items (ones that ask
// to be hidden) are left out. Each item: { id, title, icon, activate(), menu (a DBus menu
// handle, opened with QsMenuOpener), hasMenu, onlyMenu }.
Singleton {
    id: root

    readonly property var items: SystemTray.items.values.filter(i => i.status !== Status.Passive)
    readonly property int count: items.length

    function label(item) {
        return item?.tooltipTitle || item?.title || item?.id || "App";
    }
    // A click: activate it, or open its menu when that's all it has.
    function activate(item, openMenu) {
        if (item.onlyMenu && item.hasMenu)
            openMenu();
        else
            item.activate();
    }
}
