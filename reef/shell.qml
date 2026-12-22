// One render loop on the GUI thread, sharing one GPU context across every window, instead of
// a render thread and context per window: about a quarter less memory with Reef's many
// layer surfaces, and no slower (measured with scripts/measure-memory.py). Set
// QSG_RENDER_LOOP=threaded in the environment to go back.
//@ pragma DefaultEnv QSG_RENDER_LOOP=basic
// No depth or stencil buffer for the windows: a quarter less GPU memory. Without them a
// `clip` inside something rotated doesn't clip; give the rotated item a layer (HomeWidget).
//@ pragma DefaultEnv QSG_NO_DEPTH_BUFFER=1
//@ pragma DefaultEnv QSG_NO_STENCIL_BUFFER=1
import QtQuick
import Quickshell
import qs.modules
import qs.modules.lock
import qs.modules.coral
import qs.modules.clock
import qs.modules.notes
import qs.modules.music
import qs.modules.weather
import qs.modules.calendar
import qs.modules.photos
import qs.modules.store
import qs.modules.taskmanager
import qs.modules.polkit
import qs.services
import qs.settings
import qs.dev

ShellRoot {
    // Per-monitor surfaces (bar, Island, screen corners… from M1 on).
    Variants {
        model: Quickshell.screens
        ScreenScope {}
    }

    Commands {}

    // After a crash Quickshell starts again as the same process, so its old helpers never see
    // their parent go: they'd run twice (two microphones, two whisper-servers). Stop them.
    Component.onCompleted: Quickshell.execDetached(["sh", "-c", 'ps -o pid=,etimes=,comm= --ppid "$1" | awk \'$2 > 3 && $3 !~ /^(qs|quickshell)/ { print $1 }\' | xargs -r kill', "sh", String(Quickshell.processId)])

    // Hyprland's borders follow Reef's colors (a singleton starts on first use).
    readonly property bool _compositorTheme: CompositorTheme.enabled
    // The outputs list (Settings → Displays) is read at start, so the page opens filled in.
    readonly property var _displays: Displays.outputs
    // The small copy of the wallpaper is made at start, so the overview's first open has it.
    readonly property string _wallpaperPreview: WallpaperPreview.url

    // Session (M5): the lock covers every monitor; the polkit dialog opens on the focused one.
    LockScreen {}
    // The polkit dialog is built only while a request is up (and until it has faded away).
    Variants {
        model: Quickshell.screens
        Scope {
            id: authScope
            required property ShellScreen modelData
            // The dialog is on screen (open, or still fading away).
            property bool showing: false
            LazyLoader {
                active: Polkit.active || authScope.showing
                AuthDialog {
                    modelData: authScope.modelData
                    onVisibleChanged: authScope.showing = visible
                    Component.onCompleted: authScope.showing = visible
                }
            }
        }
    }

    // The Coral app (M8): its own window, built only while open.
    LazyLoader {
        active: Coral.appOpen
        CoralApp {}
    }

    // The Clock app (M14): its own window, built only while open. Clock's service runs from
    // the start (alarms ring with the app closed).
    LazyLoader {
        active: Clock.appOpen
        ClockApp {}
    }

    // The Music app: its own window, built only while open (a front end for MPRIS players).
    LazyLoader {
        active: Media.appOpen
        MusicApp {}
    }

    // The Notes app (M15): its own window, built only while open.
    LazyLoader {
        active: Notes.appOpen
        NotesApp {}
    }

    // The Weather app (M16): its own window, built only while open.
    LazyLoader {
        active: Weather.appOpen
        WeatherApp {}
    }

    // The Calendar app (M17): its own window, built only while open. Calendar's service runs
    // from the start (the quick menu, widgets, Island and reminders use it).
    LazyLoader {
        active: Calendar.appOpen
        CalendarApp {}
    }

    // The Photos app (M18): its own window, built only while open (and nothing indexed before).
    LazyLoader {
        active: Photos.appOpen
        PhotosApp {}
    }

    // The Store: its own window, built only while open (the catalog is fetched only then).
    LazyLoader {
        active: Store.appOpen
        StoreApp {}
    }

    // Task Manager: its own window, built only while open (TaskManager reads only then).
    LazyLoader {
        active: TaskManager.appOpen
        TaskManagerApp {}
    }

    // The Settings app (M7): its own window, built only while open.
    LazyLoader {
        active: SettingsState.open
        Settings {}
    }
    Connections {
        target: Actions
        function onSettingsRequested(page) { SettingsState.show(page); }
    }

    LazyLoader {
        active: Config.options.debug.devWindow
        DevWindow {}
    }
}
