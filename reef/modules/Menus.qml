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
        return { iconSource: Apps.iconFor(app), title: Apps.nameFor(app) };
    }
    // Open / New window and the app's own actions · Pin to Dock, Hide from search · Close.
    function app(app, source) {
        const e = app?.entry;
        const id = e?.id ?? app?.id ?? "";
        const windows = Apps.windowsOf(id);
        const leaving = () => { if (source === "search") PanelState.closeAll(); };
        const first = [];
        if (e)
            first.push({ icon: windows.length > 0 ? "add" : "open_in_new", text: windows.length > 0 ? "New window" : "Open", run: () => { Apps.launch(e); leaving(); } });
        for (const a of Array.from(e?.actions ?? []))
            first.push({ icon: "arrow_forward", text: a.name, run: () => { a.execute(); leaving(); } });
        const second = [];
        if (e) {
            const pinned = Apps.isPinned(e.id);
            second.push({ icon: pinned ? "keep_off" : "keep", text: pinned ? "Unpin from Dock" : "Pin to Dock", run: () => Apps.togglePin(e.id) });
        }
        if (e && source === "search")
            second.push({ icon: "visibility_off", text: "Hide from search", run: () => Apps.setHidden(e.id, true) });
        const last = windows.length === 0 ? [] : [{ icon: "close", text: windows.length > 1 ? `Close ${windows.length} windows` : "Close window", danger: true, run: () => Apps.closeWindows(id) }];
        return [first, second, last];
    }

    // ── the System Menu cay ─────────────────────────────────────
    // About this computer, Settings, Edit home · Lock, Sleep, Restart, Log out, Power off.
    function system() {
        return [
            [
                { icon: "info", text: "About this computer", run: () => Actions.openSettings("about") },
                { icon: "settings", text: "Settings", run: () => Actions.openSettings("") },
                { icon: "edit", text: "Edit home", run: () => Actions.run("editMode") }
            ],
            [
                { icon: "lock", text: "Lock", run: () => Session.lock() },
                { icon: "bedtime", text: "Sleep", run: () => Session.suspend() },
                { icon: "restart_alt", text: "Restart", run: () => Session.reboot() },
                { icon: "logout", text: "Log out", run: () => Session.logout() },
                { icon: "power_settings_new", text: "Power off", danger: true, run: () => Session.poweroff() }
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
                { icon: "edit", text: "Edit bar", run: () => PanelState.edit("bar", screen) },
                { icon: "remove_circle", text: "Remove from bar", danger: true, run: () => BarCays.remove(cayId, compId) }
            ],
            [
                { icon: "settings", text: "Bar settings", run: () => Actions.openSettings("bar") }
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
                    { icon: "calendar_month", text: "Open Calendar", run: () => Calendar.open("", "") },
                    { icon: "alarm", text: "Open Clock", run: () => Clock.open("") }
                ], [
                    { icon: "content_copy", text: "Copy date and time", run: () => Quickshell.clipboardText = Qt.formatDateTime(new Date(), "dddd d MMMM yyyy, " + bar.clockFormat) },
                    { icon: "schedule", text: "24-hour clock", checked: check(!Clock.twelveHour), run: () => bar.clockFormat = Clock.twelveHour ? "hh:mm" : "h:mm AP" }
                ]];
        case "wifi":
            return [[
                    { icon: "wifi", text: "Wi-Fi", checked: check(Network.wifiEnabled), run: () => Network.setWifiEnabled(!Network.wifiEnabled) },
                    { icon: "settings", text: "Network settings", run: () => Actions.openSettings("network") }
                ]];
        case "bluetooth":
            return [[
                    { icon: "bluetooth", text: "Bluetooth", checked: check(BluetoothState.enabled), run: () => BluetoothState.setEnabled(!BluetoothState.enabled) },
                    { icon: "settings", text: "Bluetooth settings", run: () => Actions.openSettings("bluetooth") }
                ]];
        case "sound":
            return [[
                    { icon: "volume_off", text: "Mute", checked: check(Audio.muted), run: () => Audio.toggleMute() },
                    { icon: "speaker", text: "Output", submenu: () => [Audio.outputs.map(n => ({ text: Audio.outputName(n), checked: check(n === Audio.sink), run: () => Audio.setOutput(n) }))] },
                    { icon: "settings", text: "Sound settings", run: () => Actions.openSettings("sound") }
                ]];
        case "battery":
            return [[
                    { icon: "speed", text: "Power mode", enabled: Battery.powerSaverAvailable, submenu: () => [[
                                { text: "Power saver", checked: check(Battery.profile === "saver"), run: () => Battery.setProfile("saver") },
                                { text: "Balanced", checked: check(Battery.profile === "balanced"), run: () => Battery.setProfile("balanced") },
                                { text: "Performance", checked: check(Battery.profile === "performance"), run: () => Battery.setProfile("performance") }
                            ]] },
                    { icon: "settings", text: "Power settings", run: () => Actions.openSettings("power") }
                ]];
        case "notifications":
            return [[
                    { icon: "do_not_disturb_on", text: "Do not disturb", checked: check(Notifications.dnd), run: () => Notifications.setDnd(!Notifications.dnd) },
                    { icon: "clear_all", text: "Clear all", enabled: Notifications.count > 0, run: () => Notifications.clearAll() }
                ]];
        case "navigator":
            return [[
                    { icon: "search", text: "Search", run: () => Actions.run("search") },
                    { icon: "grid_view", text: "Overview", run: () => Actions.run("overview") },
                    { icon: "home", text: "Home screen", run: () => Workspaces.openHome(screen) }
                ], [
                    { icon: "power_settings_new", text: "Power actions", run: () => Actions.run("power") }
                ]];
        case "helm":
            return !ActiveWindow.present ? [] : [[
                    { icon: "keep", text: "Pin", checked: check(ActiveWindow.pinned), run: () => ActiveWindow.togglePin() },
                    { icon: "picture_in_picture", text: "Float", checked: check(ActiveWindow.floating), run: () => ActiveWindow.toggleFloating() },
                    { icon: "fullscreen", text: "Fullscreen", checked: check(ActiveWindow.fullscreen), run: () => ActiveWindow.toggleFullscreen() }
                ], [
                    { icon: "close", text: "Close", danger: true, run: () => ActiveWindow.close() }
                ]];
        case "sonar":
            return [[
                    { icon: "monitoring", text: "Show", submenu: () => [["cpu", "memory", "gpu", "temperature"].map(m => ({
                                text: ({ cpu: "CPU", memory: "Memory", gpu: "GPU", temperature: "Temperature" })[m],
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
                { icon: "tune", text: "Customize this bar", run: () => PanelState.edit("bar", screen) },
                { icon: "add", text: "Add a bar", submenu: () => [Object.keys(BarLayout.presets).map(p => ({
                            icon: BarLayout.presets[p].icon, text: BarLayout.presets[p].name, run: () => BarLayout.add(p, "", "", screen) }))] }
            ],
            [
                { icon: "delete", text: "Remove this bar", danger: true, run: () => BarLayout.remove(compId) }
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
                { icon: "open_in_full", text: "Open", submenu: () => [IslandState.tabs.filter(t => IslandState.builtTabs.includes(t.id ?? t)).map(t => ({
                            icon: t.icon ?? "", text: t.name ?? t.label ?? t.id ?? t, run: () => IslandState.open(t.id ?? t, screen) }))] }
            ],
            [
                { icon: "call_to_action", text: "Style", submenu: () => [[
                            { text: "Island", checked: check(m.islandStyle === "island"), run: () => island.style = "island" },
                            { text: "Notch", checked: check(m.islandStyle === "notch"), run: () => island.style = "notch" }
                        ]] },
                { icon: "swap_horiz", text: "Position", submenu: () => [["left", "center", "right"].map(p => ({
                            text: ({ left: "Left", center: "Center", right: "Right" })[p], checked: check(m.islandPosition === p), run: () => island.position = p }))] }
            ],
            [
                { icon: "settings", text: "Island settings", run: () => Actions.openSettings("island") }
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
            first.push({ icon: "more_horiz", text: "More…", run: () => QuickTiles.openMenu(id) });
        return [
            first,
            [{ icon: "edit", text: "Edit tiles", run: () => PanelState.editControlCenter(screen) }],
            [{ icon: "remove_circle", text: "Remove", danger: true, run: () => QuickTiles.remove(id) }]
        ];
    }

    // ── a notification (the control center, the Island) ────────
    // Open · Copy text · Mute this app ▸ (until tomorrow, always) or Unmute, Notification
    // settings · Dismiss.
    function notificationHeader(n) {
        return { iconSource: n?.appIcon ? Quickshell.iconPath(n.appIcon, true) : "", icon: "notifications", title: n?.appName || "Notification" };
    }
    function notification(n) {
        const def = n?.actions?.find(a => a.identifier === "default");
        const app = n?.appName ?? "";
        const muted = Notifications.isMuted(app);
        return [
            def ? [{ icon: "open_in_new", text: "Open", run: () => Notifications.invoke(n, def) }] : [],
            [{ icon: "content_copy", text: "Copy text", run: () => Quickshell.clipboardText = [n?.summary ?? "", n?.body ?? ""].filter(t => t !== "").join("\n") }],
            [
                muted ? { icon: "notifications_active", text: "Unmute " + app, run: () => Notifications.unmute(app) }
                    : { icon: "notifications_off", text: "Mute this app", enabled: app !== "", submenu: () => [[
                                { text: "Until tomorrow", run: () => Notifications.mute(app, false) },
                                { text: "Always", run: () => Notifications.mute(app, true) }
                            ]] },
                { icon: "settings", text: "Notification settings", run: () => Actions.openSettings("notifications") }
            ],
            [{ icon: "close", text: "Dismiss", danger: true, run: () => Notifications.dismiss(n) }]
        ];
    }

    // Which side of something on a bar a menu opens on: away from the bar's edge.
    function inward(edge) {
        return ({ bottom: "above", top: "below", left: "right", right: "left" })[edge] ?? "above";
    }
}
