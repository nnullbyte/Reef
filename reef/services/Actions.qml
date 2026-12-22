pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme

// Named shell actions, shared by keybinds (modules/Commands), IPC and buttons.
// Built actions run their handler; the rest log which milestone builds them.
Singleton {
    id: root

    // name → [description, milestone]   (keybinds: SURFACES.md → Keybinds)
    readonly property var actions: ({
            home: ["Home: an empty workspace", "M7"],
            search: ["Open search", "M4"],
            island: ["Open the Island", "M2"],
            islandSwap: ["Swap the Island's activities", "M2"],
            clipboard: ["Island → Clipboard", "M6"],
            shelf: ["Island → Shelf", "M6"],
            tools: ["Island → Tools", "M6"],
            emoji: ["Island → Tools (emoji)", "M6"],
            coral: ["Coral", "M8"],
            coralApp: ["The Coral app", "M8"],
            dictate: ["Dictation: hold to talk, tap to keep listening", "M25"],
            dictateCancel: ["Cancel dictation", "M25"],
            coralStop: ["Stop Coral (when it's using the computer)", "M25"],
            dive: ["Dive, the game overlay", "M13"],
            clock: ["Clock: alarms, timers, stopwatch, world clock", "M14"],
            notes: ["Notes: Markdown notes in a folder", "M15"],
            calendarApp: ["The Calendar app: month, week and agenda", "M17"],
            photos: ["Photos: pictures, screenshots and recordings", "M18"],
            store: ["The Store: presets, wallpapers and mods", "M27"],
            controlCenter: ["Control and notification center", "M3"],
            calendar: ["Calendar", "M3"],
            wifiMenu: ["Wi-Fi menu", "M3"],
            bluetoothMenu: ["Bluetooth menu", "M3"],
            audioOutput: ["Audio output menu", "M3"],
            batteryMenu: ["Battery menu", "M19"],
            systemMenu: ["System menu", "M19"],
            dnd: ["Do not disturb", "M3"],
            nightLight: ["Night light", "M3"],
            micMute: ["Mute microphone", "M3"],
            screenshot: ["Screenshot of a region", "M3"],
            screenshotScreen: ["Screenshot of the screen", "M3"],
            screenshotWindow: ["Screenshot of the window", "M3"],
            record: ["Record the screen (again to stop)", "M9"],
            recordSound: ["Record the screen with sound", "M9"],
            recordRegion: ["Record a region", "M9"],
            clearNotifications: ["Clear notifications", "M3"],
            sleep: ["Sleep", "M5"],
            keepAwake: ["Keep awake", "M3"],
            focus: ["Focus session", "M3"],
            overview: ["Workspace overview", "M4"],
            switcher: ["Window switcher", "M4"],
            switcherBack: ["Window switcher, previous", "M4"],
            editMode: ["Edit mode", "M7"],
            settings: ["Settings", "M7"],
            lock: ["Lock", "M5"],
            power: ["Power actions", "M5"],
            focusBar: ["Keyboard focus to the bar", "M1"],
            volumeUp: ["Volume up", "M2"],
            volumeDown: ["Volume down", "M2"],
            volumeMute: ["Mute", "M2"],
            brightnessUp: ["Brightness up", "M2"],
            brightnessDown: ["Brightness down", "M2"],
            mediaToggle: ["Play or pause", "M9"],
            mediaNext: ["Next track", "M9"],
            mediaPrevious: ["Previous track", "M9"],
            mediaStop: ["Stop playback", "M9"],
            keyboardNext: ["Next keyboard layout", "M10"],
            colorPicker: ["Pick a color from the screen", "M10"],
            controlCenterEdit: ["Customize the control center", "M10"],
            shortcuts: ["Keyboard shortcuts", "M10"],
            darkMode: ["Dark theme on or off", "M10"],
            recordStop: ["Stop recording", "M10"],
            scheme: ["New colors from the wallpaper", "M10"]
        })

    // Actions with a global shortcut (bound in hypr/reef.lua).
    readonly property var shortcuts: ["search", "island", "islandSwap", "clipboard", "shelf", "tools", "emoji", "coral", "coralApp", "dictateCancel", "coralStop", "dive", "controlCenter", "controlCenterEdit", "overview", "switcher", "switcherBack", "editMode", "lock", "power", "focusBar", "volumeUp", "volumeDown", "volumeMute", "brightnessUp", "brightnessDown", "screenshot", "screenshotScreen", "screenshotWindow", "record", "recordSound", "recordRegion", "clearNotifications", "sleep", "micMute", "settings", "shortcuts", "home", "dnd", "keyboardNext", "colorPicker", "mediaToggle", "mediaNext", "mediaPrevious", "mediaStop"]

    // Surfaces listen to these.
    signal focusBarRequested
    signal islandRequested(string tab)
    signal islandSwapRequested
    signal panelRequested(string name)
    // The Settings app, on a page ("" = where it was).
    signal settingsRequested(string page)
    function openSettings(page) { settingsRequested(page ?? ""); }
    // Alt+Tab: open the switcher, or move its selection (1 forward, -1 back).
    signal switcherRequested(int step)
    // The control center, opened in its edit state (its tiles, their sizes and order).
    signal controlCenterEditRequested

    readonly property var handlers: ({
            focusBar: () => root.focusBarRequested(),
            home: () => Workspaces.openHome(Monitors.focused),
            lock: () => Lock.lock(),
            power: () => root.panelRequested("power"),
            search: () => root.panelRequested("search"),
            overview: () => root.panelRequested("overview"),
            switcher: () => root.switcherRequested(1),
            switcherBack: () => root.switcherRequested(-1),
            island: () => root.islandRequested("now"),
            clipboard: () => root.islandRequested("clipboard"),
            shelf: () => root.islandRequested("shelf"),
            tools: () => root.islandRequested("tools"),
            emoji: () => root.islandRequested("emoji"),
            // Voice when it's set up, else the chat.
            coral: () => CoralVoice.available ? CoralVoice.start() : root.islandRequested("coral"),
            coralApp: () => Coral.openApp(),
            // From IPC or `reef run`: start, or finish what's being said.
            dictate: () => Dictation.active ? Dictation.done() : Dictation.start(),
            dictateCancel: () => Dictation.cancel(),
            // At once: the agent's turn ends, what's running is killed, what waits is refused.
            coralStop: () => {
                if (CoralAgent.inControl)
                    CoralAgent.stopControl();
                else if (CoralAgent.running)
                    Coral.stop();
            },
            dive: () => Dive.toggle(),
            clock: () => Clock.appOpen ? Clock.close() : Clock.open(""),
            notes: () => Notes.appOpen ? Notes.close() : Notes.open(""),
            calendarApp: () => Calendar.appOpen ? Calendar.close() : Calendar.open("", ""),
            photos: () => Photos.appOpen ? Photos.close() : Photos.open(""),
            store: () => Store.appOpen ? Store.close() : Store.open(""),
            islandSwap: () => root.islandSwapRequested(),
            controlCenter: () => root.panelRequested("controlCenter"),
            editMode: () => root.panelRequested("editMode"),
            settings: () => root.settingsRequested(""),
            calendar: () => root.panelRequested("calendar"),
            wifiMenu: () => root.panelRequested("wifi"),
            bluetoothMenu: () => root.panelRequested("bluetooth"),
            audioOutput: () => root.panelRequested("audio"),
            batteryMenu: () => root.panelRequested("battery"),
            systemMenu: () => root.panelRequested("system"),
            dnd: () => Notifications.setDnd(!Notifications.dnd),
            nightLight: () => NightLight.toggle(),
            micMute: () => Audio.toggleMicMute(),
            screenshot: () => Screenshot.region(),
            screenshotScreen: () => Screenshot.take("screen"),
            screenshotWindow: () => Screenshot.take("window"),
            record: () => Recording.toggle("screen"),
            recordSound: () => Recording.toggle("sound"),
            recordRegion: () => Recording.toggle("region"),
            clearNotifications: () => Notifications.clearAll(),
            sleep: () => Session.suspend(),
            keepAwake: () => KeepAwake.toggle(0),
            focus: () => Focus.active ? Focus.stop() : Focus.start(0),
            volumeUp: () => Audio.setVolume(Audio.volume + 0.05),
            volumeDown: () => Audio.setVolume(Audio.volume - 0.05),
            volumeMute: () => Audio.toggleMute(),
            brightnessUp: () => Brightness.step(0.05),
            brightnessDown: () => Brightness.step(-0.05),
            mediaToggle: () => Media.togglePlaying(),
            mediaNext: () => Media.next(),
            mediaPrevious: () => Media.previous(),
            mediaStop: () => Media.stop(),
            keyboardNext: () => Keyboard.next(),
            colorPicker: () => ColorPicker.pick(),
            controlCenterEdit: () => root.controlCenterEditRequested(),
            shortcuts: () => root.settingsRequested("keyboard"),
            darkMode: () => Config.options.look.theme = Colors.dark ? "light" : "dark",
            recordStop: () => Recording.stop(),
            scheme: () => Scheme.regenerate()
        })

    function run(name) {
        const handler = handlers[name];
        if (handler) {
            handler();
            return;
        }
        const a = actions[name];
        if (!a) {
            console.warn("Reef: unknown action", name);
            return;
        }
        console.info("Reef:", a[0], "isn't built yet (" + a[1] + ")");
    }
}
