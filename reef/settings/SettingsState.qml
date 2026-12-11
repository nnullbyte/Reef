pragma Singleton
import QtQuick
import Quickshell

// The Settings app's state: whether its window is open and which page it shows.
// Opened with the `settings` action (`qs -p ./reef ipc call reef settings [page]`), the
// quick menus' settings buttons and search.
Singleton {
    id: root

    property bool open: false
    property string page: "look"
    property string query: ""

    readonly property var pages: [
        { id: "look", title: "Look", icon: "palette" },
        { id: "displays", title: "Displays", icon: "monitor" },
        { id: "bar", title: "Bar & Island", icon: "dock_to_bottom" },
        { id: "apps", title: "Apps", icon: "apps" },
        { id: "widgets", title: "Widgets", icon: "widgets" },
        { id: "lock", title: "Lock screen", icon: "lock" },
        { id: "user", title: "You", icon: "account_circle" },
        { id: "sound", title: "Sound", icon: "volume_up" },
        { id: "network", title: "Network", icon: "wifi" },
        { id: "bluetooth", title: "Bluetooth", icon: "bluetooth" },
        { id: "coral", title: "Coral", icon: "graphic_eq" },
        { id: "keyboard", title: "Keyboard & shortcuts", icon: "keyboard" },
        { id: "power", title: "Power & performance", icon: "bolt" },
        { id: "accessibility", title: "Accessibility", icon: "accessibility_new" },
        { id: "about", title: "About", icon: "info" }
    ]

    // The sidebar's groups, Pixel-style: each a card of rows, its icons in one tint.
    readonly property var categories: [
        { title: "Personalize", tint: "primary", pages: ["look", "widgets", "bar", "lock", "user"] },
        { title: "Connections", tint: "tertiary", pages: ["network", "bluetooth"] },
        { title: "Device", tint: "secondary", pages: ["displays", "sound", "keyboard", "power"] },
        { title: "Apps & Coral", tint: "primary", pages: ["apps", "coral"] },
        { title: "System", tint: "secondary", pages: ["accessibility", "about"] }
    ]
    function pageById(id) {
        return pages.find(p => p.id === id) ?? null;
    }

    // What each page holds, for "Search settings": [page, label, extra words].
    readonly property var index: [
        ["look", "Wallpaper", "background image picture"],
        ["look", "Seed color", "accent static color wallpaper colors"],
        ["look", "Palette", "gruvbox catppuccin nord tokyo night rose pine everforest solarized dracula theme scheme classic"],
        ["look", "Colorfulness", "mono neutral tinted vivid deep scheme"],
        ["look", "Theme", "dark light auto appearance"],
        ["look", "Transparency", "solid frosted blur"],
        ["look", "Home logo", "reef distro custom image"],
        ["look", "Draw the wallpaper", "background"],
        ["displays", "Bar on this monitor", "per monitor"],
        ["displays", "Island on this monitor", "per monitor"],
        ["displays", "Bar position", "left bottom"],
        ["displays", "Home widgets", "desktop clock weather"],
        ["displays", "Rounded screen corners", "corners"],
        ["displays", "Night light", "warm temperature blue light"],
        ["bar", "Now Playing cay", "media special widget spotlight"],
        ["bar", "Status menus on hover", "quick menus"],
        ["bar", "Cay order", "reorder rearrange move apps dock home navigator status"],
        ["bar", "Workspaces in their own cay", "numbers workspace cay"],
        ["bar", "Bluetooth in the Status cay", "status bar"],
        ["bar", "Charge beside the battery", "battery cay percent percentage"],
        ["bar", "Date cay format", "date cay day month"],
        ["bar", "Now Playing", "special widget media timer event weather system default spotlight"],
        ["bar", "Panels push the bar", "tide control center"],
        ["bar", "Workspaces", "navigator count"],
        ["bar", "Clock format", "24-hour 12-hour time"],
        ["bar", "Island color", "black graphite tinted light visibility contrast"],
        ["bar", "Island peek", "hover"],
        ["bar", "Hide the Island over apps", "reveal"],
        ["bar", "Activities", "recording timer media battery bluetooth"],
        ["bar", "Edit home", "widgets edit mode"],
        ["bar", "Weather cities", "location city temperature unit"],
        ["bar", "Volume and brightness OSD", "overlay"],
        ["bar", "Toasts", "popups"],
        ["bar", "Do not disturb", "dnd notifications"],
        ["bar", "Clipboard history", "cliphist"],
        ["bar", "Search files", "find"],
        ["bar", "Unified bar", "backdrop edge hug strip"],
        ["bar", "Now Playing system", "cpu ram gpu usage temperature spotlight"],
        ["bar", "Calculator in search", "math qalc"],
        ["bar", "Run commands from search", "shell terminal"],
        ["bar", "Commands in search", "actions slash"],
        ["bar", "Focus session", "pomodoro break"],
        ["apps", "Default apps", "browser terminal files editor mail images video music pdf open with"],
        ["apps", "Dock", "pinned apps pin unpin order"],
        ["apps", "Apps in search", "hide show hidden launcher"],
        ["apps", "Notes", "notes folder markdown obsidian vault editor font mono size first line"],
        ["apps", "Weather", "weather city cities location temperature celsius fahrenheit wind unit living sky rain snow cards open-meteo"],
        ["apps", "Photos", "photos pictures folders roots albums videos recordings thumbnails size slideshow edit copy"],
        ["apps", "Calendar", "calendar calendars ics events linked files folder link colors first day week reminder length hours"],
        ["apps", "Clock", "alarm alarms sound snooze ring timer timers island keep awake sleep stopwatch world"],
        ["apps", "Dive", "game overlay gaming cards capture replay record break reminder pinned game mode profiles crosshair clips tasks controller gamepad"],
        ["widgets", "Find lyrics online", "music song lrclib synced karaoke"],
        ["widgets", "Clock", "analog face"],
        ["widgets", "Clock shape", "circle squircle cookie sunny flower clover"],
        ["widgets", "Clock numbers", "numerals hours quarters background"],
        ["widgets", "Second hand", "seconds"],
        ["widgets", "Hour ticks", "marks"],
        ["widgets", "Clock color", "face primary tertiary"],
        ["lock", "Locked face", "lock screen clock pearl"],
        ["lock", "Clock style", "stacked bold thin narrow line overlap pixel font"],
        ["lock", "Clock color", "primary secondary tertiary neutral"],
        ["lock", "Password style", "minimal windowed windows"],
        ["lock", "Side windows", "widgets lock screen weather calendar media battery order"],
        ["lock", "Weather and battery", "status lock screen"],
        ["user", "Your picture", "avatar profile photo face lock screen"],
        ["user", "Picture shape", "circle cookie squircle avatar"],
        ["user", "Your name", "username display name lock screen"],
        ["user", "Show your login", "handle username @"],
        ["lock", "Pearl", "lock screen clock preview"],
        ["lock", "Lock screen background", "blur wallpaper desktop"],
        ["lock", "You on the lock screen", "user name picture avatar keyboard"],
        ["lock", "Show the current activity", "media music player timer pearl"],
        ["lock", "Pearl face", "digital analog clock system stats"],
        ["lock", "Pearl color", "black primary secondary tertiary"],
        ["lock", "Pearl shape", "circle squircle cookie sunny flower clover"],
        ["lock", "Hop on the minute", "bounce animation"],
        ["lock", "Lock when the lid closes", "laptop lid suspend"],
        ["lock", "Lock before sleep", "suspend"],
        ["lock", "Power buttons", "sleep restart power off"],
        ["lock", "Below the Pearl", "companion date greeting weather battery text"],
        ["lock", "Your window", "windowed alignment left right center"],
        ["lock", "Login screen", "greeter sddm login display manager"],
        ["lock", "Login screen look", "greeter sddm same own wallpaper face password"],
        ["sound", "Volume", "audio"],
        ["sound", "Output", "speakers headphones"],
        ["sound", "Mute microphone", "mic input"],
        ["sound", "Sounds", "sound effects chime beep ui feedback"],
        ["sound", "Sound volume", "sound effects quiet loud"],
        ["network", "Wi-Fi", "wireless internet networks"],
        ["bluetooth", "Bluetooth", "devices pair headphones"],
        ["bluetooth", "Paired devices", "headphones speaker connect forget"],
        ["bluetooth", "Pair new device", "add scan pairing nearby"],
        ["coral", "Endpoint", "api openai url server"],
        ["coral", "Model", "llm"],
        ["coral", "Voice", "speech"],
        ["keyboard", "Shortcuts", "keybinds keys"],
        ["keyboard", "Keyboard layouts", "language add remove switch super space"],
        ["power", "Authentication dialog", "polkit"],
        ["power", "Low battery", "battery level"],
        ["look", "Color Hyprland's borders", "window border hyprland theme compositor"],
        ["look", "Color the terminal", "kitty terminal palette ansi"],
        ["look", "Terminal opacity", "kitty transparency see-through"],
        ["look", "Color GTK apps", "gtk libadwaita dark light theme"],
        ["displays", "Use this display", "disable turn off monitor screen output enable"],
        ["look", "Terminal logo", "fastfetch distro reef greeting logo"],
        ["look", "Frosted apps", "transparent windows opacity blur glass"],
        ["look", "Tint app icons", "themed icons monochrome color dock launcher"],
        ["power", "Lock after", "idle away screen lock timeout"],
        ["power", "Screens off after", "idle display dpms blank"],
        ["power", "Sleep after", "idle suspend timeout"],
        ["power", "Performance mode", "battery saver fast slow laptop lighter effects"],
        ["power", "Blur", "frosted performance"],
        ["power", "Shape morphs", "performance animation"],
        ["power", "Audio visualizer", "cava waveform"],
        ["power", "Live window thumbnails", "overview switcher"],
        ["accessibility", "Reduce motion", "animations"],
        ["accessibility", "Animation speed", "motion"],
        ["accessibility", "Zoom", "scale size bigger smaller whole shell"],
        ["accessibility", "Text size", "scale font"],
        ["accessibility", "Spacing", "scale density"],
        ["accessibility", "Corner roundness", "scale radius"],
        ["about", "About Reef", "version system"]
    ]

    function title(id) {
        return pages.find(p => p.id === id)?.title ?? "";
    }

    function show(id) {
        if (id && pages.some(p => p.id === id))
            page = id;
        query = "";
        open = true;
    }

    function close() {
        open = false;
        query = "";
    }
}
