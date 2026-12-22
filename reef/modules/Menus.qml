pragma Singleton
import QtQuick
import Quickshell
import qs.services
import qs.modules.bar
import qs.modules.island
import qs.modules.controlcenter

// What the desktop's context menus offer (SURFACES.md → Context menus): each builds a
// ContextMenu model from its owner's existing actions, for ContextMenus to show.
//   ContextMenus.showBeside(tile, Menus.app(app, "dock"), { header: Menus.appHeader(app) })
Singleton {
    id: root

    // ── an app (a Dock tile, an app in search) ──────────────────
    function appHeader(app) {
        return { iconSource: Apps.iconFor(app), icon: "web_asset", title: Apps.nameFor(app) };
    }
    // Open / New window and the app's own actions · Pin to Dock, Hide from search · Close.
    function app(app, source) {
        const e = app?.entry;
        const id = e?.id ?? app?.id ?? "";
        const windows = Apps.windowsOf(id);
        const leaving = () => { if (source === "search") PanelState.closeAll(); };
        const first = [];
        if (e)
            first.push({ icon: windows.length > 0 ? "add" : "open_in_new", text: windows.length > 0 ? I18n.tr("New window") : I18n.tr("Open"), run: () => { Apps.launch(e); leaving(); } });
        for (const a of Array.from(e?.actions ?? []))
            first.push({ icon: "arrow_forward", text: a.name, run: () => { a.execute(); leaving(); } });
        const second = [];
        if (e) {
            const pinned = Apps.isPinned(e.id);
            second.push({ icon: pinned ? "keep_off" : "keep", text: pinned ? I18n.tr("Unpin from Dock") : I18n.tr("Pin to Dock"), run: () => Apps.togglePin(e.id) });
        }
        if (e && source === "search")
            second.push({ icon: "visibility_off", text: I18n.tr("Hide from search"), run: () => Apps.setHidden(e.id, true) });
        const last = windows.length === 0 ? [] : [{ icon: "close", text: windows.length > 1 ? I18n.tr("Close %1 windows", windows.length) : I18n.tr("Close window"), danger: true, run: () => Apps.closeWindows(id) }];
        return [first, second, last];
    }

    // ── the System Menu cay ─────────────────────────────────────
    // About this computer, Settings, Edit home · Lock, Sleep, Restart, Log out, Power off.
    function system() {
        return [
            [
                { icon: "info", text: I18n.tr("About this computer"), run: () => Actions.openSettings("about") },
                { icon: "settings", text: I18n.tr("Settings"), run: () => Actions.openSettings("") },
                { icon: "edit", text: I18n.tr("Edit home"), run: () => Actions.run("editMode") }
            ],
            [
                { icon: "lock", text: I18n.tr("Lock"), run: () => Session.lock() },
                { icon: "bedtime", text: I18n.tr("Sleep"), run: () => Session.suspend() },
                { icon: "restart_alt", text: I18n.tr("Restart"), run: () => Session.reboot() },
                { icon: "logout", text: I18n.tr("Log out"), run: () => Session.logout() },
                { icon: "power_settings_new", text: I18n.tr("Power off"), danger: true, run: () => Session.poweroff() }
            ]
        ];
    }

    // ── a cay ───────────────────────────────────────────────────
    function cayHeader(cayId) {
        const k = BarCays.kind(cayId);
        return { icon: BarCays.icons[k] ?? "widgets", title: BarCays.labels[k] ?? cayId };
    }
    // Its own actions first, then Edit bar, Remove from bar · Bar settings.
    function cay(cayId, compId, screen) {
        const own = cayActions(BarCays.kind(cayId), screen);
        return own.concat([
            [
                { icon: "edit", text: I18n.tr("Edit bar"), run: () => PanelState.edit("bar", screen) },
                { icon: "remove_circle", text: I18n.tr("Remove from bar"), danger: true, run: () => BarCays.remove(cayId, compId) }
            ],
            [
                { icon: "settings", text: I18n.tr("Bar settings"), run: () => Actions.openSettings("bar") }
            ]
        ]);
    }
    function check(on) {
        return on ? true : false;
    }
    function cayActions(kind, screen) {
        const bar = Config.options.bar;
        switch (kind) {
        case "clock":
            return [[
                    { icon: "calendar_month", text: I18n.tr("Open Calendar"), run: () => Calendar.open("", "") },
                    { icon: "alarm", text: I18n.tr("Open Clock"), run: () => Clock.open("") }
                ], [
                    { icon: "content_copy", text: I18n.tr("Copy date and time"), run: () => Quickshell.clipboardText = I18n.date(new Date(), "dddd d MMMM yyyy") + ", " + I18n.date(new Date(), bar.clockFormat) },
                    { icon: "schedule", text: I18n.tr("24-hour clock"), checked: check(!Clock.twelveHour), run: () => bar.clockFormat = Clock.twelveHour ? "hh:mm" : "h:mm AP" }
                ]];
        case "wifi":
            return [[
                    { icon: "wifi", text: I18n.tr("Wi-Fi"), checked: check(Network.wifiEnabled), run: () => Network.setWifiEnabled(!Network.wifiEnabled) },
                    { icon: "settings", text: I18n.tr("Network settings"), run: () => Actions.openSettings("network") }
                ]];
        case "bluetooth":
            return [[
                    { icon: "bluetooth", text: I18n.tr("Bluetooth"), checked: check(BluetoothState.enabled), run: () => BluetoothState.setEnabled(!BluetoothState.enabled) },
                    { icon: "settings", text: I18n.tr("Bluetooth settings"), run: () => Actions.openSettings("bluetooth") }
                ]];
        case "sound":
            return [[
                    { icon: "volume_off", text: I18n.tr("Mute"), checked: check(Audio.muted), run: () => Audio.toggleMute() },
                    { icon: "speaker", text: I18n.tr("Output"), submenu: () => [Audio.outputs.map(n => ({ text: Audio.outputName(n), checked: check(n === Audio.sink), run: () => Audio.setOutput(n) }))] },
                    { icon: "settings", text: I18n.tr("Sound settings"), run: () => Actions.openSettings("sound") }
                ]];
        case "battery":
            return [[
                    { icon: "speed", text: I18n.tr("Power mode"), enabled: Battery.powerSaverAvailable, submenu: () => [[
                                { text: I18n.tr("Power saver"), checked: check(Battery.profile === "saver"), run: () => Battery.setProfile("saver") },
                                { text: I18n.tr("Balanced"), checked: check(Battery.profile === "balanced"), run: () => Battery.setProfile("balanced") },
                                { text: I18n.tr("Performance"), checked: check(Battery.profile === "performance"), run: () => Battery.setProfile("performance") }
                            ]] },
                    { icon: "settings", text: I18n.tr("Power settings"), run: () => Actions.openSettings("power") }
                ]];
        case "notifications":
            return [[
                    { icon: "do_not_disturb_on", text: I18n.tr("Do not disturb"), checked: check(Notifications.dnd), run: () => Notifications.setDnd(!Notifications.dnd) },
                    { icon: "clear_all", text: I18n.tr("Clear all"), enabled: Notifications.count > 0, run: () => Notifications.clearAll() }
                ]];
        case "navigator":
            return [[
                    { icon: "search", text: I18n.tr("Search"), run: () => Actions.run("search") },
                    { icon: "grid_view", text: I18n.tr("Overview"), run: () => Actions.run("overview") },
                    { icon: "home", text: I18n.tr("Home screen"), run: () => Workspaces.openHome(screen) }
                ], [
                    { icon: "power_settings_new", text: I18n.tr("Power actions"), run: () => Actions.run("power") }
                ]];
        case "helm":
            return !ActiveWindow.present ? [] : [[
                    { icon: "keep", text: I18n.tr("Pin"), checked: check(ActiveWindow.pinned), run: () => ActiveWindow.togglePin() },
                    { icon: "picture_in_picture", text: I18n.tr("Float"), checked: check(ActiveWindow.floating), run: () => ActiveWindow.toggleFloating() },
                    { icon: "fullscreen", text: I18n.tr("Fullscreen"), checked: check(ActiveWindow.fullscreen), run: () => ActiveWindow.toggleFullscreen() }
                ], [
                    { icon: "close", text: I18n.tr("Close"), danger: true, run: () => ActiveWindow.close() }
                ]];
        case "sonar":
            return [[
                    { icon: "monitoring", text: I18n.tr("Show"), submenu: () => [["cpu", "memory", "gpu", "temperature"].map(m => ({
                                text: ({ cpu: "CPU", memory: I18n.tr("Memory"), gpu: "GPU", temperature: I18n.tr("Temperature") })[m],
                                checked: check(Array.from(bar.sonarMetrics).includes(m)),
                                run: () => {
                                    const l = Array.from(bar.sonarMetrics);
                                    bar.sonarMetrics = l.includes(m) ? l.filter(x => x !== m) : l.concat([m]);
                                } }))] }
                ]];
        }
        return [];
    }

    // ── a bar's empty part ──────────────────────────────────────
    // Customize this bar, Add a bar ▸ · Remove this bar.
    function bar(compId, screen) {
        return [
            [
                { icon: "tune", text: I18n.tr("Customize this bar"), run: () => PanelState.edit("bar", screen) },
                { icon: "add", text: I18n.tr("Add a bar"), submenu: () => [Object.keys(BarLayout.presets).map(p => ({
                            icon: BarLayout.presets[p].icon, text: BarLayout.presets[p].name, run: () => BarLayout.add(p, "", "", screen) }))] }
            ],
            [
                { icon: "delete", text: I18n.tr("Remove this bar"), danger: true, run: () => BarLayout.remove(compId) }
            ]
        ];
    }

    // ── the Island ──────────────────────────────────────────────
    // Open ▸ (its tabs) · Style ▸, Position ▸ · Island settings.
    function island(screen) {
        const island = Config.options.island;
        const m = Config.monitor(screen);
        return [
            [
                { icon: "open_in_full", text: I18n.tr("Open"), submenu: () => [IslandState.tabs.filter(t => IslandState.builtTabs.includes(t.id ?? t)).map(t => ({
                            icon: t.icon ?? "", text: t.name ?? t.label ?? t.id ?? t, run: () => IslandState.open(t.id ?? t, screen) }))] }
            ],
            [
                { icon: "call_to_action", text: I18n.tr("Style"), submenu: () => [[
                            { text: I18n.tr("Island"), checked: check(m.islandStyle === "island"), run: () => island.style = "island" },
                            { text: I18n.tr("Notch"), checked: check(m.islandStyle === "notch"), run: () => island.style = "notch" }
                        ]] },
                { icon: "swap_horiz", text: I18n.tr("Position"), submenu: () => [["left", "center", "right"].map(p => ({
                            text: ({ left: I18n.tr("Left"), center: I18n.tr("Center"), right: I18n.tr("Right") })[p], checked: check(m.islandPosition === p), run: () => island.position = p }))] }
            ],
            [
                { icon: "settings", text: I18n.tr("Island settings"), run: () => Actions.openSettings("island") }
            ]
        ];
    }

    // ── a control-center tile ───────────────────────────────────
    // Turn on/off and its quick menu (More…) · Edit tiles · Remove.
    function tile(id, screen) {
        const first = [];
        if (QuickTiles.available(id))
            first.push({ icon: QuickTiles.icon(id), text: QuickTiles.label(id), checked: check(QuickTiles.checked(id)), run: () => QuickTiles.toggle(id) });
        if (QuickTiles.hasMenu(id))
            first.push({ icon: "more_horiz", text: I18n.tr("More…"), run: () => QuickTiles.openMenu(id) });
        return [
            first,
            [{ icon: "edit", text: I18n.tr("Edit tiles"), run: () => PanelState.editControlCenter(screen) }],
            [{ icon: "remove_circle", text: I18n.tr("Remove"), danger: true, run: () => QuickTiles.remove(id) }]
        ];
    }

    // ── a notification (the control center, the Island) ────────
    // Open · Copy text · Mute this app ▸ (until tomorrow, always) or Unmute, Notification
    // settings · Dismiss.
    function notificationHeader(n) {
        return { iconSource: n?.appIcon ? Quickshell.iconPath(n.appIcon, true) : "", icon: "notifications", title: n?.appName || I18n.tr("Notification") };
    }
    function notification(n) {
        const def = n?.actions?.find(a => a.identifier === "default");
        const app = n?.appName ?? "";
        const muted = Notifications.isMuted(app);
        return [
            def ? [{ icon: "open_in_new", text: I18n.tr("Open"), run: () => Notifications.invoke(n, def) }] : [],
            [{ icon: "content_copy", text: I18n.tr("Copy text"), run: () => Quickshell.clipboardText = [n?.summary ?? "", n?.body ?? ""].filter(t => t !== "").join("\n") }],
            [
                muted ? { icon: "notifications_active", text: I18n.tr("Unmute %1", app), run: () => Notifications.unmute(app) }
                    : { icon: "notifications_off", text: I18n.tr("Mute this app"), enabled: app !== "", submenu: () => [[
                                { text: I18n.tr("Until tomorrow"), run: () => Notifications.mute(app, false) },
                                { text: I18n.tr("Always"), run: () => Notifications.mute(app, true) }
                            ]] },
                { icon: "settings", text: I18n.tr("Notification settings"), run: () => Actions.openSettings("notifications") }
            ],
            [{ icon: "close", text: I18n.tr("Dismiss"), danger: true, run: () => Notifications.dismiss(n) }]
        ];
    }

    // Which side of something on a bar a menu opens on: away from the bar's edge.
    function inward(edge) {
        return ({ bottom: "above", top: "below", left: "right", right: "left" })[edge] ?? "above";
    }
}
