pragma Singleton
import QtQuick
import Quickshell
import qs.services

// The Settings app's state: whether its window is open and which page it shows.
// Opened with the `settings` action (`qs -p ./reef ipc call reef settings [page]`), the
// quick menus' settings buttons and search.
Singleton {
    id: root

    property bool open: false
    property string page: "look"
    property string query: ""

    readonly property var pages: [
        { id: "look", title: I18n.tr("Look"), icon: "palette" },
        { id: "displays", title: I18n.tr("Displays"), icon: "monitor" },
        { id: "bar", title: I18n.tr("Bars"), icon: "dock_to_bottom" },
        { id: "island", title: I18n.tr("Island"), icon: "pill" },
        { id: "notifications", title: I18n.tr("Notifications"), icon: "notifications" },
        { id: "search", title: I18n.tr("Search & tools"), icon: "search" },
        { id: "apps", title: I18n.tr("Apps"), icon: "apps" },
        { id: "reefapps", title: I18n.tr("Reef apps"), icon: "grid_view" },
        { id: "presets", title: I18n.tr("Presets"), icon: "bookmarks" },
        { id: "widgets", title: I18n.tr("Widgets"), icon: "widgets" },
        { id: "lock", title: I18n.tr("Lock screen"), icon: "lock" },
        { id: "user", title: I18n.tr("You"), icon: "account_circle" },
        { id: "sound", title: I18n.tr("Sound"), icon: "volume_up" },
        { id: "network", title: I18n.tr("Network"), icon: "wifi" },
        { id: "bluetooth", title: I18n.tr("Bluetooth"), icon: "bluetooth" },
        { id: "coral", title: "Coral", icon: "graphic_eq" },
        { id: "keyboard", title: I18n.tr("Keyboard & shortcuts"), icon: "keyboard" },
        { id: "power", title: I18n.tr("Power & performance"), icon: "bolt" },
        { id: "accessibility", title: I18n.tr("Accessibility"), icon: "accessibility_new" },
        { id: "language", title: I18n.tr("Language"), icon: "language" },
        { id: "about", title: I18n.tr("About"), icon: "info" }
    ]

    // The sidebar's groups, Pixel-style: each a card of rows, its icons in one tint.
    readonly property var categories: [
        { title: I18n.tr("Personalize"), tint: "primary", pages: ["look", "widgets", "bar", "island", "lock", "presets"] },
        { title: I18n.tr("Connections"), tint: "tertiary", pages: ["network", "bluetooth"] },
        { title: I18n.tr("Device"), tint: "secondary", pages: ["displays", "sound", "keyboard", "power"] },
        { title: I18n.tr("Apps & Coral"), tint: "primary", pages: ["apps", "reefapps", "notifications", "search", "coral"] },
        { title: I18n.tr("System"), tint: "secondary", pages: ["user", "accessibility", "language", "about"] }
    ]
    function pageById(id) {
        return pages.find(p => p.id === id) ?? null;
    }

    // What each page holds, for "Search settings": [page, label, extra words].
    readonly property var index: [
        ["look", "Icons in menus", "right-click context menu icons"],
        ["look", "Compact menus", "right-click context menu dense smaller rows"],
        ["notifications", "Muted apps", "mute unmute app notifications silence"],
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
        ["bar", "Magnify apps on hover", "dock magnification macos zoom apps cay"],
        ["bar", "Charge beside the battery", "battery cay percent percentage"],
        ["bar", "Clock cay shows", "date time clock cay day month"],
        ["bar", "Date format", "date clock cay day month"],
        ["bar", "Now Playing", "special widget media timer event weather system default spotlight"],
        ["bar", "Panels push the bar", "tide control center"],
        ["bar", "Workspaces", "navigator count"],
        ["bar", "Clock format", "24-hour 12-hour time"],
        ["island", "Island position", "left center right corner place where move"],
        ["island", "Move out of the way", "avoid obstruct covering widgets move below"],
        ["island", "Island color", "black graphite tinted light visibility contrast"],
        ["island", "Island peek", "hover"],
        ["island", "Hide the Island over apps", "reveal"],
        ["island", "Activities", "recording timer media battery bluetooth"],
        ["widgets", "Edit home", "widgets edit mode"],
        ["widgets", "Weather cities", "location city temperature unit"],
        ["notifications", "Volume and brightness OSD", "overlay"],
        ["notifications", "Toasts", "popups"],
        ["notifications", "Do not disturb", "dnd notifications"],
        ["search", "Clipboard history", "cliphist"],
        ["search", "Search files", "find"],
        ["bar", "Unified bar", "backdrop edge hug strip"],
        ["bar", "Now Playing system", "cpu ram gpu usage temperature spotlight"],
        ["search", "Calculator in search", "math qalc"],
        ["search", "Run commands from search", "shell terminal"],
        ["search", "Commands in search", "actions slash"],
        ["search", "Focus session", "pomodoro break"],
        ["presets", "Presets", "save load import export setup profile theme layout backup share"],
        ["apps", "Default apps", "browser terminal files editor mail images video music pdf open with"],
        ["apps", "Dock", "pinned apps pin unpin order"],
        ["apps", "Apps in search", "hide show hidden launcher"],
        ["reefapps", "Notes", "notes folder markdown obsidian vault editor font mono size first line"],
        ["reefapps", "Weather", "weather city cities location temperature celsius fahrenheit wind unit living sky rain snow cards open-meteo"],
        ["reefapps", "Photos", "photos pictures folders roots albums videos recordings thumbnails size slideshow edit copy"],
        ["reefapps", "Calendar", "calendar calendars ics events linked files folder link colors first day week reminder length hours"],
        ["reefapps", "Clock", "alarm alarms sound snooze ring timer timers island keep awake sleep stopwatch world"],
        ["reefapps", "Dive", "game overlay gaming cards capture replay record break reminder pinned game mode profiles crosshair clips tasks controller gamepad"],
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
        ["language", "Language", "translation spanish español english idioma locale region"],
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
        ["about", "About Reef", "version system"],
        ["about", "Reset", "reset defaults factory restore start over clear settings lock bars widgets"]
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
