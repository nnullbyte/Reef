import QtQuick
import Quickshell
import qs.services
import qs.modules.frame
import qs.modules.bar
import qs.modules.island
import qs.modules.osd
import qs.modules.toasts
import qs.modules.controlcenter
import qs.modules.menus
import qs.modules.overview
import qs.modules.switcher
import qs.modules.firstrun
import qs.modules.home
import qs.modules.editmode
import qs.modules.coral
import qs.modules.dive

// One per monitor. Each surface can be turned off per monitor (Settings → Displays).
Scope {
    id: root

    required property ShellScreen modelData
    readonly property var settings: Config.monitor((modelData?.name ?? ""))

    LazyLoader {
        active: root.settings.showCorners
        ScreenCorners { modelData: root.modelData }
    }

    // The wallpaper, when Reef draws it (background layer).
    LazyLoader {
        active: Config.options.look.drawWallpaper
        Wallpaper { modelData: root.modelData }
    }

    // Home widgets on the desktop (bottom layer, under windows).
    Desktop { modelData: root.modelData }

    // The visualizer strip along the main bar's inner side.
    LazyLoader {
        active: root.settings.showBar && root.settings.barVisualizer && BarLayout.firstEdge(root.modelData?.name ?? "") !== ""
        BarVisualizer { modelData: root.modelData }
    }

    // The bar's components (BarLayout): one window each, keyed by id so changing one's options
    // keeps its window. Each side they take is reserved once (EdgeReserve).
    Variants {
        id: bars
        // With every bar removed, a hidden host (no cays) keeps the power actions and search.
        model: !root.settings.showBar ? [] : BarLayout.ids.length > 0 ? BarLayout.ids : [BarLayout.hostId]
        Scope {
            id: barScope
            required property string modelData
            readonly property alias window: barWindow
            Bar {
                id: barWindow
                modelData: root.modelData
                compId: barScope.modelData
            }
        }
    }
    // The window with the screen-wide parts (the control center and the overview work with it).
    readonly property var primaryBar: bars.instances.find(s => s.window?.primary)?.window ?? null
    readonly property var barWindows: bars.instances.map(s => s.window).filter(w => !!w)
    Variants {
        model: BarLayout.edges
        Scope {
            id: reserveScope
            required property string modelData
            LazyLoader {
                active: BarLayout.reserve(root.modelData?.name ?? "", reserveScope.modelData) > 0
                EdgeReserve {
                    modelData: root.modelData
                    side: reserveScope.modelData
                }
            }
        }
    }

    LazyLoader {
        active: root.settings.showIsland
        Island { modelData: root.modelData }
    }

    // Panels open on one monitor at a time (PanelState). Quick menus live in the
    // Status cay and the control center.
    ControlCenter {
        modelData: root.modelData
        // The bar stays clickable while the panel is open (it moves aside, not under it).
        barWindow: root.primaryBar
        barWindows: root.barWindows
    }

    // Edit mode is built only while it's open on this monitor (or still fading away).
    Scope {
        id: editScope
        property bool showing: false
        LazyLoader {
            active: (PanelState.panel === "editMode" && PanelState.screenName === (root.modelData?.name ?? "")) || editScope.showing
            EditMode {
                modelData: root.modelData
                onVisibleChanged: editScope.showing = visible
                Component.onCompleted: editScope.showing = visible
            }
        }
    }

    // Coral's voice mode (the Pearl at the top center, on the monitor it started on).
    VoiceWindow { modelData: root.modelData }

    // The edge waves, dictation's island (screens/Dictation) and Coral in control's
    // (screens/ComputerUse): built only while dictating or talking to Coral here, or while
    // Coral uses the computer, and until they've faded away.
    Scope {
        id: edgeScope
        property bool showing: false
        readonly property string here: root.modelData?.name ?? ""
        LazyLoader {
            active: (Dictation.active && Dictation.screen === edgeScope.here) || (CoralVoice.active && CoralVoice.screen === edgeScope.here)
                || (CoralAgent.inControl && (Config.options.coral?.control?.sign ?? true)) || edgeScope.showing
            EdgeWindow {
                modelData: root.modelData
                onVisibleChanged: edgeScope.showing = visible
                Component.onCompleted: edgeScope.showing = visible
            }
        }
    }

    // First run (modules/firstrun): the welcome and the tour, on their monitor while they're
    // open and until they've faded away.
    Scope {
        id: firstRunScope
        property bool welcomeShowing: false
        property bool tourShowing: false
        readonly property string here: root.modelData?.name ?? ""
        LazyLoader {
            active: (FirstRun.welcomeOpen && FirstRun.screen === firstRunScope.here) || firstRunScope.welcomeShowing
            Welcome {
                modelData: root.modelData
                onVisibleChanged: firstRunScope.welcomeShowing = visible
                Component.onCompleted: firstRunScope.welcomeShowing = visible
            }
        }
        LazyLoader {
            active: (FirstRun.touring && FirstRun.screen === firstRunScope.here) || firstRunScope.tourShowing
            CoachMarks {
                modelData: root.modelData
                onVisibleChanged: firstRunScope.tourShowing = visible
                Component.onCompleted: firstRunScope.tourShowing = visible
            }
        }
    }

    Overview {
        modelData: root.modelData
        barWindow: root.primaryBar
    }
    Switcher { modelData: root.modelData }

    // Dive, the game overlay: on its monitor while it's open or closing, or has pinned cards.
    LazyLoader {
        id: dive
        readonly property bool here: Dive.pinScreen === (root.modelData?.name ?? "")
        active: here && (Dive.open || Dive.pinnedCards.length > 0 || Dive.drawing)
        DiveOverlay { modelData: root.modelData }
    }

    // OSD and toasts appear on whichever monitor has focus.
    Osd { modelData: root.modelData }
    Toast { modelData: root.modelData }

    // Context menus (ContextMenus), last so they're above edit mode on the Overlay layer.
    ContextMenuHost { modelData: root.modelData }
}
