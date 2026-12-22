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
        { id: "mods", title: I18n.tr("Mods"), icon: "extension" },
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
        { title: I18n.tr("Personalize"), tint: "primary", pages: ["look", "widgets", "bar", "island", "lock", "presets", "mods"] },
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
        ["look", I18n.tr("Icons in menus"), "right-click context menu icons"],
        ["look", I18n.tr("Compact menus"), "right-click context menu dense smaller rows"],
        ["notifications", I18n.tr("Muted apps"), "mute unmute app notifications silence"],
        ["look", I18n.tr("Wallpaper"), "background image picture"],
        ["look", I18n.tr("Seed color"), "accent static color wallpaper colors"],
        ["look", I18n.tr("Palette"), "gruvbox catppuccin nord tokyo night rose pine everforest solarized dracula theme scheme classic"],
        ["look", I18n.tr("Colorfulness"), "mono neutral tinted vivid deep scheme"],
        ["look", I18n.tr("Theme"), "dark light auto appearance"],
        ["look", I18n.tr("Transparency"), "solid frosted blur"],
        ["look", I18n.tr("Home logo"), "reef distro custom image"],
        ["look", I18n.tr("Draw the wallpaper"), "background"],
        ["displays", I18n.tr("Bar on this monitor"), "per monitor"],
        ["displays", I18n.tr("Island on this monitor"), "per monitor"],
        ["displays", I18n.tr("Bar position"), "left bottom"],
        ["displays", I18n.tr("Home widgets"), "desktop clock weather"],
        ["displays", I18n.tr("Rounded screen corners"), "corners"],
        ["displays", I18n.tr("Night light"), "warm temperature blue light"],
        ["bar", I18n.tr("Now Playing cay"), "media special widget spotlight"],
        ["bar", I18n.tr("Status menus on hover"), "quick menus"],
        ["bar", I18n.tr("Cay order"), "reorder rearrange move apps dock home navigator status"],
        ["bar", I18n.tr("Workspaces in their own cay"), "numbers workspace cay"],
        ["bar", I18n.tr("Bluetooth in the Status cay"), "status bar"],
        ["bar", I18n.tr("Magnify apps on hover"), "dock magnification macos zoom apps cay"],
        ["bar", I18n.tr("Charge beside the battery"), "battery cay percent percentage"],
        ["bar", I18n.tr("Clock cay shows"), "date time clock cay day month"],
        ["bar", I18n.tr("Date format"), "date clock cay day month"],
        ["bar", I18n.tr("Now Playing"), "special widget media timer event weather system default spotlight"],
        ["bar", I18n.tr("Panels push the bar"), "tide control center"],
        ["bar", I18n.tr("Workspaces"), "navigator count"],
        ["bar", I18n.tr("Clock format"), "24-hour 12-hour time"],
        ["island", I18n.tr("Island position"), "left center right corner place where move"],
        ["island", I18n.tr("Move out of the way"), "avoid obstruct covering widgets move below"],
        ["island", I18n.tr("Island color"), "black graphite tinted light visibility contrast"],
        ["island", I18n.tr("Island peek"), "hover"],
        ["island", I18n.tr("Hide the Island over apps"), "reveal"],
        ["island", I18n.tr("Activities"), "recording timer media battery bluetooth"],
        ["widgets", I18n.tr("Edit home"), "widgets edit mode"],
        ["widgets", I18n.tr("Weather cities"), "location city temperature unit"],
        ["notifications", I18n.tr("Volume and brightness OSD"), "overlay"],
        ["notifications", I18n.tr("Toasts"), "popups"],
        ["notifications", I18n.tr("Do not disturb"), "dnd notifications"],
        ["search", I18n.tr("Clipboard history"), "cliphist"],
        ["search", I18n.tr("Search files"), "find"],
        ["bar", I18n.tr("Unified bar"), "backdrop edge hug strip"],
        ["bar", I18n.tr("Now Playing system"), "cpu ram gpu usage temperature spotlight"],
        ["search", I18n.tr("Calculator in search"), "math qalc"],
        ["search", I18n.tr("Run commands from search"), "shell terminal"],
        ["search", I18n.tr("Commands in search"), "actions slash"],
        ["search", I18n.tr("Focus session"), "pomodoro break"],
        ["presets", I18n.tr("Presets"), "save load import export setup profile theme layout backup share"],
        ["mods", I18n.tr("Mods"), "mod extension plugin addon sdk store"],
        ["mods", I18n.tr("Allow unsigned mods"), "mod security signature"],
        ["mods", I18n.tr("Safe mode"), "mod off crash"],
        ["apps", I18n.tr("Default apps"), "browser terminal files editor mail images video music pdf open with"],
        ["apps", I18n.tr("Dock"), "pinned apps pin unpin order"],
        ["apps", I18n.tr("Apps in search"), "hide show hidden launcher"],
        ["reefapps", I18n.tr("Notes"), "notes folder markdown obsidian vault editor font mono size first line"],
        ["reefapps", I18n.tr("Weather"), "weather city cities location temperature celsius fahrenheit wind unit living sky rain snow cards open-meteo"],
        ["reefapps", I18n.tr("Photos"), "photos pictures folders roots albums videos recordings thumbnails size slideshow edit copy"],
        ["reefapps", I18n.tr("Calendar"), "calendar calendars ics events linked files folder link colors first day week reminder length hours"],
        ["reefapps", I18n.tr("Clock"), "alarm alarms sound snooze ring timer timers island keep awake sleep stopwatch world"],
        ["reefapps", I18n.tr("Dive"), "game overlay gaming cards capture replay record break reminder pinned game mode profiles crosshair clips tasks controller gamepad"],
        ["widgets", I18n.tr("Find lyrics online"), "music song lrclib synced karaoke"],
        ["widgets", I18n.tr("Clock"), "analog face"],
        ["widgets", I18n.tr("Clock shape"), "circle squircle cookie sunny flower clover"],
        ["widgets", I18n.tr("Clock numbers"), "numerals hours quarters background"],
        ["widgets", I18n.tr("Second hand"), "seconds"],
        ["widgets", I18n.tr("Hour ticks"), "marks"],
        ["widgets", I18n.tr("Clock color"), "face primary tertiary"],
        ["lock", I18n.tr("Locked face"), "lock screen clock pearl"],
        ["lock", I18n.tr("Clock style"), "stacked bold thin narrow line overlap pixel font"],
        ["lock", I18n.tr("Clock color"), "primary secondary tertiary neutral"],
        ["lock", I18n.tr("Password style"), "minimal windowed windows"],
        ["lock", I18n.tr("Side windows"), "widgets lock screen weather calendar media battery order"],
        ["lock", I18n.tr("Weather and battery"), "status lock screen"],
        ["user", I18n.tr("Your picture"), "avatar profile photo face lock screen"],
        ["user", I18n.tr("Picture shape"), "circle cookie squircle avatar"],
        ["user", I18n.tr("Your name"), "username display name lock screen"],
        ["user", I18n.tr("Show your login"), "handle username @"],
        ["lock", I18n.tr("Pearl"), "lock screen clock preview"],
        ["lock", I18n.tr("Lock screen background"), "blur wallpaper desktop"],
        ["lock", I18n.tr("You on the lock screen"), "user name picture avatar keyboard"],
        ["lock", I18n.tr("Show the current activity"), "media music player timer pearl"],
        ["lock", I18n.tr("Pearl face"), "digital analog clock system stats"],
        ["lock", I18n.tr("Pearl color"), "black primary secondary tertiary"],
        ["lock", I18n.tr("Pearl shape"), "circle squircle cookie sunny flower clover"],
        ["lock", I18n.tr("Hop on the minute"), "bounce animation"],
        ["lock", I18n.tr("Lock when the lid closes"), "laptop lid suspend"],
        ["lock", I18n.tr("Lock before sleep"), "suspend"],
        ["lock", I18n.tr("Power buttons"), "sleep restart power off"],
        ["lock", I18n.tr("Below the Pearl"), "companion date greeting weather battery text"],
        ["lock", I18n.tr("Your window"), "windowed alignment left right center"],
        ["lock", I18n.tr("Login screen"), "greeter sddm login display manager"],
        ["lock", I18n.tr("Login screen look"), "greeter sddm same own wallpaper face password"],
        ["sound", I18n.tr("Volume"), "audio"],
        ["sound", I18n.tr("Output"), "speakers headphones"],
        ["sound", I18n.tr("Mute microphone"), "mic input"],
        ["sound", I18n.tr("Sounds"), "sound effects chime beep ui feedback"],
        ["sound", I18n.tr("Sound volume"), "sound effects quiet loud"],
        ["network", I18n.tr("Wi-Fi"), "wireless internet networks"],
        ["bluetooth", I18n.tr("Bluetooth"), "devices pair headphones"],
        ["bluetooth", I18n.tr("Paired devices"), "headphones speaker connect forget"],
        ["bluetooth", I18n.tr("Pair new device"), "add scan pairing nearby"],
        ["coral", I18n.tr("Coral's logo"), "mark icon colors gradient rainbow animation moves bloom"],
        ["coral", I18n.tr("Endpoint"), "api openai url server"],
        ["coral", I18n.tr("Model"), "llm"],
        ["coral", I18n.tr("Voice"), "speech"],
        ["keyboard", I18n.tr("Shortcuts"), "keybinds keys"],
        ["language", I18n.tr("Language"), "translation spanish español english idioma locale region"],
        ["keyboard", I18n.tr("Keyboard layouts"), "language add remove switch super space"],
        ["power", I18n.tr("Authentication dialog"), "polkit"],
        ["power", I18n.tr("Low battery"), "battery level"],
        ["look", I18n.tr("Color Hyprland's borders"), "window border hyprland theme compositor"],
        ["look", I18n.tr("Color the terminal"), "kitty terminal palette ansi"],
        ["look", I18n.tr("Terminal opacity"), "kitty transparency see-through"],
        ["look", I18n.tr("Color GTK apps"), "gtk libadwaita dark light theme"],
        ["displays", I18n.tr("Use this display"), "disable turn off monitor screen output enable"],
        ["look", I18n.tr("Terminal logo"), "fastfetch distro reef greeting logo"],
        ["look", I18n.tr("Frosted apps"), "transparent windows opacity blur glass"],
        ["look", I18n.tr("Tint app icons"), "themed icons monochrome color dock launcher"],
        ["power", I18n.tr("Lock after"), "idle away screen lock timeout"],
        ["power", I18n.tr("Screens off after"), "idle display dpms blank"],
        ["power", I18n.tr("Sleep after"), "idle suspend timeout"],
        ["power", I18n.tr("Performance mode"), "battery saver fast slow laptop lighter effects"],
        ["power", I18n.tr("Blur"), "frosted performance"],
        ["power", I18n.tr("Shape morphs"), "performance animation"],
        ["power", I18n.tr("Audio visualizer"), "cava waveform"],
        ["power", I18n.tr("Live window thumbnails"), "overview switcher"],
        ["accessibility", I18n.tr("Reduce motion"), "animations"],
        ["accessibility", I18n.tr("Animation speed"), "motion"],
        ["accessibility", I18n.tr("Zoom"), "scale size bigger smaller whole shell"],
        ["accessibility", I18n.tr("Text size"), "scale font"],
        ["accessibility", I18n.tr("Spacing"), "scale density"],
        ["accessibility", I18n.tr("Corner roundness"), "scale radius"],
        ["about", I18n.tr("About Reef"), "version system"],
        ["about", I18n.tr("Reset"), "reset defaults factory restore start over clear settings lock bars widgets"]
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
