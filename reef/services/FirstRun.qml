pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// First run (screens/Welcome, parts/CoachMark): the welcome on a new config, and the tour of
// coach marks it offers at the end. Both are their own surfaces (modules/firstrun), so menus
// keep their rule of no how-to text, and each mark goes away for good once seen.
//
//   FirstRun.welcome()            // `reef welcome`, Settings → About → Show the introduction again
//   FirstRun.tour()               // `reef welcome tour`, or Take the tour at the end
//   FirstRun.setTarget(screen, "island", () => ({ x, y, w, h }))   // what a mark points at (screen px)
//
// State: Config.firstRun { version, welcomed, toured }. A config from before first run is
// marked done (Config), so only new installs see the welcome by themselves.
Singleton {
    id: root

    readonly property var state: Config.options.firstRun

    // ── the welcome ──────────────────────────────────────────────
    // hello · look · layout · coral · done
    readonly property var steps: ["hello", "look", "layout", "coral", "done"]
    property bool welcomeOpen: false
    property int step: 0
    property string screen: ""

    function welcome() {
        screen = Monitors.focused;
        step = 0;
        welcomeOpen = true;
    }
    function next() {
        if (step < steps.length - 1)
            step++;
    }
    function back() {
        if (step > 0)
            step--;
    }
    // Skip and Finish both count as welcomed.
    function finish(thenTour) {
        welcomeOpen = false;
        Config.options.firstRun.welcomed = true;
        // In the cloud is finished in Settings (the endpoint and key).
        if (coralChoice === "cloud")
            Actions.openSettings("coral");
        else if (thenTour)
            Qt.callLater(tour);
    }

    // Shown by itself once, on a new config, a moment after the shell is up.
    Timer {
        interval: Tokens.welcomeDelay
        running: Config.loaded && !(root.state?.welcomed ?? true) && !root.welcomeOpen
        onTriggered: root.welcome()
    }

    // ── what the steps change ────────────────────────────────────
    function useLayout(preset) {
        BarLayout.useMain(preset);
    }
    // local | cloud | later ("later" leaves Coral as it is: it only starts when asked).
    function useCoral(where) {
        coralChoice = where;
        Config.options.coral.chat = where === "cloud" ? "cloud" : "coral";
    }
    property string coralChoice: "local"

    // The model offered on this computer: the best that fits (GPU, then split, then tight),
    // the smartest among those, from Coral's catalog.
    readonly property var recommended: {
        const order = { GPU: 0, Hybrid: 1, Tight: 2 };
        const fits = CoralEngine.catalog.filter(m => m.best && order[m.best.fit] !== undefined);
        fits.sort((a, b) => (order[a.best.fit] - order[b.best.fit]) || ((b.iq ?? 0) - (a.iq ?? 0)));
        return fits[0] ?? null;
    }
    readonly property var download: recommended ? CoralEngine.downloadOf(recommended.key, recommended.best.quant) : null
    readonly property bool hasModel: CoralEngine.installedCount > 0
    function downloadRecommended() {
        if (recommended)
            CoralEngine.download(recommended.key, recommended.best.quant);
    }

    // ── the tour ─────────────────────────────────────────────────
    // Each mark: what it's about, and what it points at (a target key) or the action whose key
    // it names (as the config binds it: KeyBinds; a mark whose action has no key isn't shown).
    readonly property var marks: [
        { id: "island", target: "island", title: I18n.tr("The Island"), text: I18n.tr("Music, timers and notifications live here. Click it for the Shelf, the clipboard and Coral.") },
        { id: "search", action: "search", title: I18n.tr("Search everything"), text: I18n.tr("Press %1 and start typing: apps, files, settings, sums and Coral.") },
        { id: "windows", action: "overview", title: I18n.tr("Your windows"), text: I18n.tr("%1 shows every window and workspace; click one to go there.") },
        { id: "edit", action: "editMode", title: I18n.tr("Make it yours"), text: I18n.tr("%1 opens edit mode: move widgets, bars and cays, and change the wallpaper.") },
        { id: "cays", target: "cays", title: I18n.tr("Cays"), text: I18n.tr("Each little group in the bar is a cay. Click one for its quick menu.") }
    ]
    // The marks this screen can show (the Island's only while it's shown there).
    property var tourMarks: []
    property bool touring: false
    property int markIndex: 0
    readonly property var mark: touring ? (tourMarks[markIndex] ?? null) : null

    // The keys are read once, on first use: a tour asked for before that waits for them.
    property bool _tourWaiting: false
    Connections {
        target: KeyBinds
        function onLoadedChanged() {
            if (KeyBinds.loaded && root._tourWaiting) {
                root._tourWaiting = false;
                root.tour();
            }
        }
    }
    function tour() {
        if (!KeyBinds.loaded) {
            _tourWaiting = true;
            return;
        }
        screen = Monitors.focused;
        tourMarks = marks.filter(m => m.target ? targetRect(screen, m.target) !== null : KeyBinds.of(m.action) !== "")
            .map(m => m.action ? Object.assign({}, m, { key: KeyBinds.of(m.action) }) : m);
        markIndex = 0;
        touring = tourMarks.length > 0;
    }
    function nextMark() {
        if (markIndex < tourMarks.length - 1)
            markIndex++;
        else
            endTour();
    }
    function endTour() {
        touring = false;
        Config.options.firstRun.toured = true;
    }

    // What the marks point at: each place registers a function giving its rectangle on its
    // screen (the Island, the bar's cays).
    property var _targets: ({})
    function setTarget(screenName, key, rectFn) {
        const t = Object.assign({}, _targets);
        t[screenName + "|" + key] = rectFn;
        _targets = t;
    }
    // Only the one that registered it takes it away (bars are rebuilt; the new one may have
    // registered first).
    function clearTarget(screenName, key, rectFn) {
        if (_targets[screenName + "|" + key] !== rectFn)
            return;
        const t = Object.assign({}, _targets);
        delete t[screenName + "|" + key];
        _targets = t;
    }
    function targetRect(screenName, key) {
        const f = _targets[screenName + "|" + key];
        const r = f ? f() : null;
        // Off the screen (an Island moved out of the way): nothing to point at.
        return r && r.w > 0 && r.h > 0 && r.y + r.h > 0 && r.x + r.w > 0 ? r : null;
    }
}
