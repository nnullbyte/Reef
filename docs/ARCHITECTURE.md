# Architecture

This is a proposed implementation plan for Reef on **Quickshell (Qt 6 / QML)** and **Hyprland**. It's a starting point: adjust it as the code teaches you things. Quickshell's APIs change between versions, so check every module name against the docs for the installed version (`qs --version`, quickshell.org/docs) before relying on it.

## Principles

1. **Tokens are the single source of truth.** `design/tokens.json` is converted into QML singletons by `reef/scripts/gen-tokens.py` (run it after every token change). It covers color, type, spacing, radius, size, shadow and motion (springs, stagger, fades). No hex colors, radii, spacing values or durations may appear in component code.
2. **Colors are live.** The wallpaper drives the color scheme, which drives every surface. Changing the wallpaper re-themes Reef without a restart.
3. **Motion is centralized.** Every animation uses the `Motion` singleton (springs and curves from MOTION.md), multiplied by the Animation speed setting. Reduce motion swaps springs for short crossfades in one place.
4. **Shapes are reusable.** The M3E shapes (cookie-4/6/9, clover, sunny, flower, pill, circle) live in one `Shapes` module that can draw any of them and **morph** between them.
5. **Every feature has a setting** and can be enabled per monitor.
6. **Services are separate from UI.** System state lives in singletons under `services/`, and UI modules only bind to them.
7. **Light at rest.** What isn't on screen isn't built, and nothing polls that doesn't have to:
   - **Font instances.** Every distinct set of variable-font axes is a separate font instance in Qt (about 6 MB for Google Sans Flex, about 30 MB for Material Symbols), kept while any text uses it. Text and icons get their axes from `Type.textAxes` / `Type.iconAxes`, which leave out axes at the font's default and snap icon `opsz`, so equal looks share one instance. Don't set `font.variableAxes` directly. Icons go further: at the default weight and grade they draw from static instances of Material Symbols (`design/fonts/symbols/`, one per fill and optical size, cut by `reef/scripts/gen-icon-fonts.py`), about 2 MB each instead of 30; `Type.iconFamily` picks one, and any other weight or grade falls back to the variable font. They're TTF because Qt keeps a decompressed copy of every WOFF2 face.
   - **Hidden content.** Parts of a surface that only show sometimes (a panel's cards, the Island's other tabs, a widget's edit chrome, a face that isn't chosen, the Pearl while it's tucked away) sit in a `Loader` that's active only while they show. Icons build no glyph while hidden. A surface that is rarely open (the polkit dialog) is built by a `LazyLoader` while it's needed; `Spring.from` starts its springs closed so it still animates in.
   - **Images** decode at the size they're shown, and never before their item has a size (a `sourceSize` of 0 decodes the whole picture).
   - **Polling** reads files in-process (`FileView` on /proc and sysfs; it reads once when its path is set, then on `reload()`) and keeps one long-lived process where a program must report (`nvidia-smi --loop-ms`), instead of starting programs on a timer.
   - **The allocator.** Quickshell uses jemalloc, which by default keeps an arena per core's worth of threads and holds freed pages for a while. Reef starts it with `MALLOC_CONF=narenas:1,tcache_max:1024,background_thread:true,dirty_decay_ms:200,muzzy_decay_ms:0` (bin/reef, hypr/reef.lua, hypr/config/reef/binds.lua): one arena, small thread caches, and freed pages returned within 200 ms. About 125 MB less resident, no measurable CPU cost.
   - **Numbers that update** use tabular figures and cays size to whole pixels, so a new reading doesn't set the bar's springs going.
   - **Surfaces.** Every mapped surface costs its own render thread, graphics context and buffers (about 15 MB of memory and, full-screen, about 30 MB of video memory), so a surface that only shows sometimes (the overview, the switcher, panels, OSDs) is mapped only while it shows; Reef's layers have no compositor animation (`no_anim` in hypr/reef.lua), so mapping one plays nothing on top of Reef's own motion. Don't split one surface into several small ones to save buffer space: the extra render threads cost more than they save.
   - **Animation starts.** Qt repaints every mapped surface once whenever any animation starts, so nothing should start one that wouldn't show: meters spring to whole pixels, so a reading that moves a fill less than a pixel doesn't animate.

## Layout

Built in M0 (✓) and planned:

```
reef/                         # the Quickshell config; symlink to ~/.config/quickshell/reef, run `qs -c reef`
  shell.qml                   ✓ ShellRoot: per-screen Variants, Commands, the dev window (LazyLoader)
  theme/
    Tokens.qml                ✓ GENERATED: spacing, radius, size, type, shadows, reference schemes, motion;
                                spacing/radius/type already include the Scale multipliers (raw* don't)
    ColorRoles.qml            ✓ GENERATED: one color property per role (base type of Colors)
    Colors.qml                ✓ live roles: Colors.primary, Colors.surfaceContainer, … and Colors.on.surface,
                                Colors.on.primary, … (QML reserves on<Name>, so "on-*" roles live under `on`)
    Motion.qml                ✓ spring specs, bezier fallbacks, speed, reduceMotion, shapeMorphs, stagger()
    Shapes.qml                ✓ M3E shapes as polar radius functions + mix() for morphing
    Type.qml                  ✓ FontLoaders (assets/fonts) + every style from tokens; Type.font(name, axes)
  components/
    Spring.qml                ✓ interruptible spring for one number (MOTION.md route 1)
    ColorSpring.qml           ✓ the same for colors (effects springs, no overshoot)
    MotionAnimation.qml       ✓ bezier fallback for Behaviors
    StyledText.qml            ✓ Text in a type style, with animatable wght/ROND/wdth
    Icon.qml                  ✓ Material Symbols Rounded; FILL animates with effects-fast
    ShapeItem.qml             ✓ draws one shape (QtQuick.Shapes, CurveRenderer)
    ShapeMorph.qml            ✓ morphs between shapes; crossfade with Reduce motion / morphs off
    Cay.qml                   ✓ a bar pill: width springs to its content, shadow-float
    CayButton.qml             ✓ round button inside a cay (hover tint, press squash, focus ring, label)
    AppWindow.qml             ✓ the window Reef's apps share: zoom-fit size, sidebar (search, main action, rows, rail when narrow), content, close, keys
    AppNavRow.qml             ✓ a sidebar row: tinted icon circle, group corners, current pill, trailing slot
    Logo.qml                  ✓ the Reef mark from assets/logo, colored with a token
    EdgeFillet.qml            ✓ concave corner piece (screen corners, Tide panels)
    WavyProgress.qml          ✓ M3E wavy progress with seek
    ShapeImage.qml            ✓ album art clipped to an M3E shape
    MiniWaveform.qml          ✓ five-bar cava waveform
    Card  Tile  ExpressiveSlider  Switch  Chip  ListRow  MenuButton   ✓ (M3)
    ButtonGroup.qml           ✓ M3E button group: shared width, the pressed one widens
    WindowThumb.qml           ✓ a window's live picture (ScreencopyView), rounded, icon fallback
    PasswordField.qml         ✓ (M5) black pill; each character a shape, pop-in, wrong-password shake + tint
    PillButton.qml            ✓ (M5) full-width dialog button (Cancel, Authenticate)
    AnalogClock.qml           ✓ (M5) the power-actions clock (and the clock home widget)
    SwitchRow  SegmentedButtons  SliderRow  TextFieldRow   ✓ (M7) settings rows, shared by edit mode
                                and Settings; SettingsSection (label + card), OptionCard (Home logo)
    HomeLogo.qml              ✓ (M7) Reef mark, distro logo or custom image (Settings → Look)
    IconButton.qml  Toggle.qml  Slider.qml  TidePanel.qml
  modules/
    ScreenScope.qml           ✓ one per monitor; surfaces get added here
    Commands.qml              ✓ IpcHandler "reef" (run, dev, scheme, status) + GlobalShortcut "reef:<action>"
    frame/ScreenCorners.qml   ✓ rounded-screen overlay (no input, no reserved space)
    bar/                      ✓ Bar (PanelWindow on any edge, input mask = the cays; lays the cays out by zone
                                from BarCays: start / center / end, the center split around a Notch), Dock,
                                Navigator, Spotlight, Status (grows into a quick menu), StatusItem
                                (M7) WorkspacesCay + WorkspaceNumbers (shared with the Navigator), BarCays
                                (singleton: the cays on the bar, their zones, add / remove / save), CayOrder
                                (drag-to-reorder chips with remove badges), CayPicker (add pills),
                                AppMenu (right-click a Dock tile or a search app: pin, hide, actions)
                                ClockCay, HelmCay, FlotsamCay (+ its DBus menu), SonarCay, LagoonCay,
                                ShantyCay, SpacerCay: built by Loaders only while they're on the bar.
                                Each bar reports its room and cay lengths to BarCays (report), folds what
                                doesn't fit (Bar.fit), and the editor reads BarCays.fits / isFolded
    island/                   ✓ Island (one morphing body), IslandState (singleton: activities in priority
                                order, swap, simulate), Activity (one activity's data), IslandActivity,
                                IslandPeek, NowTab, IslandTabs (circles), NotchTabs + NotchNowTab (the
                                Notch style's header pills and wide Now row), IslandActivities + ActivityRow
                                (the pill under the expanded Island), IslandButton
                                (M6) ShelfTab, ClipboardTab, ToolsTab (calculator, emoji, color, screenshot),
                                IslandTextButton, IslandSearchField
                                (M8) CoralTab (the conversation, actions, Ask field)
    coral/                    ✓ (M8) VoiceWindow (voice mode: the Pearl pulse, transcript, buttons; one per monitor),
                                CoralApp (on components/AppWindow: conversations, model menu), CoralMessage, CoralComposer,
                                CoralToolButton
    notes/                    (M15) NotesApp (on components/AppWindow), NoteEditor (RichText TextEdit restyled from the
                                plain text after each edit; its own undo), SummaryCard, markdown.js (styling)
    weather/                  (M16) WeatherApp (on components/AppWindow), Sky (the living backdrop: Shapes,
                                textures rendered once and QtQuick.Particles), CloudLayer, MoonShape, GlassCard,
                                CityRow, HourlyCard, DailyCard, DetailCard + Details
    clock/                    (M14) ClockApp (on components/AppWindow), AlarmsPage + AlarmCard (grows into its
                                editor), SpinField, TimersPage + TimerCard (Shapes ring), StopwatchPage, WorldPage
    dive/                     (M13) DiveOverlay (the overlay layer: scrim, bar, drawer, cards; pinned cards
                                click-through), DiveBar, DiveCard (drag, snap, pin), DeviceMenu,
                                *Content (Capture, Audio, Performance, Music, Note, Timer, Coral, Status, Clips,
                                Crosshair, Window, Tasks), Crosshair, RangeBar, LibraryView
    controlcenter/            ✓ ControlCenter (Tide panel), NotificationCard
    menus/                    ✓ MenuContent (one menu by name) + CalendarMenu, WifiMenu, BluetoothMenu,
                                AudioMenu; hosted by the Status cay and the control center
    PanelState.qml            ✓ which panel/menu is open, on which monitor, and the menu's home
    osd/                      ✓ floating OSD
    toasts/                   ✓ Toast window
    search/                   ✓ SearchView (results + field, inside the Navigator cay), SearchRow
    overview/                 ✓ Overview (workspace cards with live windows, Super+Tab)
    switcher/                 ✓ Switcher (Alt+Tab, most recently used windows)
    lock/                     ✓ (M5) LockScreen (WlSessionLock + preview overlay), LockSurface (one monitor: the
                                locked and password stages, the pills, the windows), LockClock (the Pixel-like clock
                                faces, four digits), LockActivity (the activity pill), LockSideWindow (a side
                                window's widget grid), tiles/ (the lock widgets: Weather, Media, Notifications,
                                Photo, Calendar, Meter, Network; their base is components/LockTile), Pearl (shape, color, face, the Island's main activity; also behind the power actions),
                                PearlCompanion (the line under the locked Pearl). The login screen (sddm/) is this
                                folder too: LockSurface with Lock.greeter on adds who and which session
    polkit/                   ✓ (M5) AuthDialog (one per monitor, shown on the one that had focus)
                                Power actions live in the bar: the Navigator's "power" form + Bar's scrim/clock
    home/                     ✓ (M7) Desktop (bottom layer: widgets, edit chrome, drops), HomeWidget (one widget +
                                outline, badge, wiggle, drag, size, options, selection), Clock/Weather/Media/
                                System/Calendar/Date/Battery/Notes/Photo/AppsWidget, Wallpaper (background, optional)
    editmode/                 ✓ (M7) EditMode (the edit island in the bar's place: sections for home widgets
                                with hover cards and carried adds, the control center, bar toggles and cay
                                order, the wallpaper switcher; PanelState.editSection)
    controlcenter/QuickTiles  ✓ (M10) the sixteen tiles: definitions, which are shown, order and sizes
    controlcenter/TileEditor  ✓ (M10) the control center's edit state: drag, resize, remove
    pearl/
  services/                   # singletons
    Config.qml                ✓ ~/.config/reef/config.json (FileView + JsonAdapter, live reload, write-back)
    Scheme.qml                ✓ the color scheme (schemegen.js: wallpaper seeds, M3 tones, classic palettes),
                                caches ~/.cache/reef/scheme.json
    DefaultApps.qml           ✓ default apps through xdg-mime; the terminal in ~/.config/xdg-terminals.list
    Actions.qml               ✓ named actions shared by keybinds, IPC, search's commands and buttons
    Workspaces  Apps  Audio  Network  Battery  Media  Time   ✓ (M1)
    Countdown  Recording  Brightness  Toasts  Visualizer     ✓ (M2; Countdown holds several timers from M14)
    Privacy  Stopwatch  KeepAwake  BluetoothNotice           ✓ (M2 activities)
    Notifications  NightLight  Calendar  Focus  BluetoothState  Screenshot   ✓ (M3)
    Clipboard  Shelf  Calculator  Emoji  ColorPicker   ✓ (M6) cliphist + pins, the Shelf's items,
                                a safe expression parser, assets/emoji.json + recents, grim/slurp pixel pick
    Lock  Session  Keyboard  Polkit   ✓ (M5) lock state + PAM + lid (logind) + the desktop's picture for the blur
                                (grim per monitor) + the user's name and picture, power actions, keyboard layouts
                                (read with hyprctl devices, applied with hyprctl eval, switched with
                                switchxkblayout; the xkb catalog from evdev.lst), polkit agent
    ActiveWindow  Tray        ✓ the focused window and its actions (Helm cay); background apps (Flotsam cay)
    Lyrics                    ✓ lyrics for the playing track while a widget shows them: an .lrc beside a
                                local file (FileView), xesam:asText, else lrclib.net through curl (/api/get, then
                                /api/search); LRC parsed with [offset:], position smoothed every lyrics-tick.
                                Media reads the album art's color (ColorQuantizer; remote art fetched with curl)
    Home  Weather  SystemStats  OsInfo   ✓ (M7) widget layouts per monitor, Open-Meteo through curl (M16), /proc +
                                nvidia-smi/hwmon readings (CPU and GPU temperature and load; only while a widget
                                holds them), /etc/os-release. Their parsing (weather.js, stats.js, and battery.js
                                for Battery's glyph) is pure JS the login screen's shims share
    Search                    ✓ (M4) results for search: calculator (Calculator's parser; qalc for "=" when
                                installed), run (">"), apps (+ Reef's Settings and Coral), commands (a named list),
                                settings index, files (find), Coral
                                Apps also keeps when each app was last opened (~/.cache/reef/launches.json)
    Coral                     ✓ (M8) OpenAI-compatible streaming chat (curl, server-sent events), actions
    CoralVoice                ✓ (M8) ffmpeg (record + level), whisper-cli, piper, ffmpeg (play + level)
    CoralWake                 ✓ (M8) wake word: ffmpeg ring buffer + level, whisper-server (tiny) or the cloud
    Sounds                    ✓ (M9) plays assets/sounds/<name>.wav with pw-play (paplay fallback), per Config.sounds
    Performance               ✓ (M9) what the heavy effects may do now: performance.* switches, all off in
                                Performance mode (on, or on battery / Power saver); surfaces read this, not Config
    Monitors                  ✓ (M9) connected names, the focused one (with a fallback), showing("bar"|"island")
    CompositorTheme           ✓ (M9) pushes the settled scheme to Hyprland: `hyprctl eval reef_apply_colors(mode, roles)`
    AppTheme                  ✓ apps follow the scheme: kitty (~/.config/kitty/reef-colors.conf: surface, text, 16 ANSI
                                colors from schemegen.terminal + tokens color.terminal, accents in 256-color slots 16–20,
                                opacity; SIGUSR1 reloads every kitty) and GTK (gsettings light/dark, adw-gtk3,
                                ~/.config/gtk-{3,4}.0/reef-colors.css with libadwaita's named colors)
    Idle                      ✓ IdleMonitors: lock, screens off (hl.dsp.dpms), sleep; idle.* in Config, respects inhibitors
    GreeterExport             ✓ the login screen's copy of your look: on each change (greeter-export-delay) writes
                                theme.conf.user (base64 JSON of the lock options, scheme, your name and picture;
                                df's reading), the wallpaper and your picture to /var/lib/reef/greeter; greeter.look
                                "own" swaps in its face, password style and wallpaper (and colors from it)
  dev/                        ✓ DevWindow (M0 inspector) + its small helpers
  settings/                   ✓ (M7) Settings (on components/AppWindow, sidebar + search), SettingsState (singleton: open,
                                page, search index), one *Page.qml per page, loaded by a Loader
  assets/fonts → ../../design/fonts (symlink)   assets/logo/ (copied from design/logo)
  assets/pam.d/reef           ✓ (M5) the lock's PAM service: pam_unix (falls back to /etc/pam.d/login)
  assets/sounds/              ✓ (M9) GENERATED: the UI sounds (wav)
  scripts/                    ✓ gen-tokens.py, gen-emoji.py (assets/emoji.json from
                                Unicode's emoji-test.txt; oh-my-zsh ships a copy), gen-sounds.py
                                (tokens.json → sound into assets/sounds/, standard library only), check-contrast.py
                                (text pairs in tokens.json at 4.5:1; run after changing colors), gen-icon-fonts.py
                                (static Material Symbols instances → design/fonts/symbols/; needs fonttools + brotli),
                                build-sddm.py (the login screen: see sddm/ below)
bin/reef                      ✓ the CLI: install (packages via pacman + paru/yay, /usr/share/reef, the shell link, fonts,
                                Hyprland's config with your keyboard/monitors/cursor carried over, kitty/fastfetch/
                                starship/fish/bash/GTK, services, the login screen), update (git pull + refresh, never a file you
                                changed: checksums in ~/.local/state/reef), doctor, uninstall (restores *.reef-bak.*),
                                greeter-sync, greeter-test, restart, ipc, binds, prefix DIR (packaging). REEF_ROOT stages the system
                                side under a folder for testing. install.sh runs it. It also drives the running shell
                                (M10): search, overview, settings, coral, record, volume, layout, widget, config get/set…
                                each a call to an IPC target in modules/Commands.qml (SURFACES.md → The reef command).
session/applications/         ✓ (M10) reef-settings.desktop and reef-coral.desktop (`reef settings`, `reef coral app`),
                                installed to /usr/local/share/applications (or /usr/share with the package)
packaging/arch/PKGBUILD       ✓ (M9) reef-git: package() is `bin/reef prefix "$pkgdir"` (/usr/share/reef, /usr/bin/reef,
                                reef-session, the session entry, /etc/xdg/quickshell/reef, the login screen in
                                /usr/share/sddm/themes/reef)
config/                       ✓ kitty.conf, fastfetch (config.jsonc + reef.txt, the mark from scripts/gen-logo-text.py),
                                starship.toml, fish/reef.fish and bash/reef.bash (starship + a fastfetch greeting per window)
session/                      ✓ reef-session (uwsm → start-hyprland → Hyprland) and reef.desktop
sddm/                         ✓ the login screen, an SDDM theme built from the lock screen by
                                reef/scripts/build-sddm.py OUT: it copies modules/lock/LockSurface and everything it
                                reaches, puts shims/ in place of what needs a session (Quickshell's Singleton,
                                SystemClock, FileView, IconImage and shellPath; Config reading theme.conf.user over
                                defaults.js, made from Config.qml; Lock logging in with sddm.login, userModel and
                                sessionModel; Session, Keyboard from SDDM; Clock with only its beat; Weather, Battery and SystemStats with
                                XMLHttpRequest; Media, Notifications, Calendar and the Island with nothing), turns
                                `import qs.x` into folder imports with a qmldir each, and adds Main.qml,
                                metadata.desktop, theme.conf and the fonts. It stops with an error when a file it copies (not a shim)
                                makes a Quickshell.Io type the shims lack (Process, StdioCollector…). reef.conf is /etc/sddm.conf.d/zz-reef.conf
hypr/
  reef.lua                    ✓ Hyprland snippet (gaps, rounding, start command, binds)
  config/                     ✓ (M9) a whole Hyprland config around Reef (`install.sh --hypr-config`):
    hyprland.lua                entry: user/ templates, settings (reef/variables.lua + user/variables.lua),
                                Reef's snippet (reef-shell/ link, or /usr/share/reef/hypr), the modules, user/user.lua
    reef/                       lib (helpers), variables (every setting), env, monitors, input (+ gestures),
                                look (gaps/corners from tokens, blur, layouts, groups, misc), animations (Reef's
                                springs), colors (scheme → borders; reef_apply_colors), rules, binds, autostart;
                                tokens.lua → ../../tokens.lua; defaults/ (the user/ templates)
  check-binds.lua             ✓ loads a config with a stand-in `hl` and fails on two binds sharing a key (reef doctor)
  tokens.lua                  ✓ GENERATED: spacing/radius, the M3E springs (ratio + bezier fallback) and the
                                reference scheme (rrggbb per role, dark and light) for reef.lua and hypr/config
```

## Key technical pieces

| Area | Approach |
| --- | --- |
| Windows | `PanelWindow` (layer-shell) per screen through `Variants`. The bar reserves its height with an exclusive zone. The Island, OSD and toasts use an overlay layer that **doesn't** reserve space. |
| Rounded screen | One overlay `PanelWindow` per screen anchored to all edges, with no input (empty mask), drawing four black concave corner pieces of `radius-xl`. |
| Tide panels | A `PanelWindow` anchored top, bottom and one side, full height, plus `EdgeFillet`s at the top and bottom of the inner edge. Content is a column of `Card`s. Use a focus grab (`HyprlandFocusGrab`) so a click outside closes the panel. |
| Hyprland | `Quickshell.Hyprland` for workspaces, the active window and `GlobalShortcut` keybinds (appid `reef`). Hyprland 0.57 is configured in **Lua**, so the snippet is `hypr/reef.lua`: load it with `dofile(…)`. It sets gaps (`gaps_in` = space-2, `gaps_out` = space-4) and `rounding` = radius-lg from the generated `hypr/tokens.lua`, starts `qs -c reef -n -d`, and binds keys to `hl.dsp.global("reef:<action>")`. |
| Colors | `services/Scheme` builds the scheme in Reef with `services/schemegen.js` (no external tool; matugen isn't needed). The wallpaper's colors come from Quickshell's `ColorQuantizer` (16 buckets); `seeds()` groups them into 30° hue families and ranks them by coverage and vividness. `generate(seed, tertiarySeed, colorfulness)` applies the M3 tone recipe in CIE LCh (L* = M3 tone), cutting chroma to fit sRGB; the Colorfulness levels are chroma tables (Neutral and Deep use one accent hue; Deep makes every surface black on dark). Classic palettes (`Tokens.palettes`) go through `classic()`, which derives containers and on-colors and enforces 4.5:1 text. The result is cached in `~/.cache/reef/scheme.json` so the next start is instant. `Colors.qml` falls back to the reference scheme in tokens, keeps the Island roles and scrim fixed, and crossfades every change with `effects-slow`. Hyprland's borders (CompositorTheme), kitty and GTK (AppTheme) follow the scheme; Qt apps don't yet. The wallpaper path is `look.wallpaper` in Config. |
| Audio | `Quickshell.Services.Pipewire`. Bluetooth headset mode: `scripts/bt-profile.py <device.id> headset\|music` reads the device's profiles from `pw-dump` and sets the best `headset-head-unit*` or `a2dp-sink*` one with `wpctl set-profile` (indexes differ per device). The input listed for a headset is WirePlumber's stand-in source (`bluez_input.<address>`), which stays put across profile switches; `Audio/Source/Internal` nodes are hidden. |
| Media | `Quickshell.Services.Mpris`. Pull the album art's color for `island-accent`. |
| Notifications | `Quickshell.Services.Notifications`. Reef **is** the notification server. Only one program can own `org.freedesktop.Notifications`: while another shell (Caelestia) runs, Reef receives none. Test with `dbus-run-session` and an isolated `XDG_CONFIG_HOME`. |
| Tray | `Quickshell.Services.SystemTray` through `services/Tray` (non-passive items), shown by the Flotsam cay; item menus are read with `QsMenuOpener` and drawn as Reef rows. |
| Focused window | `services/ActiveWindow`: `Hyprland.activeToplevel` (falling back to the toplevel first in Hyprland's focus history until the first focus event) and its IPC object for floating / pinned / fullscreen, refreshed on Hyprland's events; actions dispatch in Lua or classic syntax per `Hyprland.usingLua`. |
| Battery | `Quickshell.Services.UPower` |
| Network / Bluetooth | Quickshell's networking and Bluetooth modules if your version has them, otherwise `nmcli` and `bluetoothctl` through `Process`. Pairing needs an agent, which Quickshell's Bluetooth module doesn't provide: `services/BluetoothState` runs `bluetoothctl --agent KeyboardDisplay` (plus `default-agent`) with stdin open while scanning or pairing, reads its prompts (colors stripped) and writes the answers. |
| Lock | `WlSessionLock` plus `Quickshell.Services.Pam`. Idle: `services/Idle` (Quickshell's `IdleMonitor`; no hypridle). Lid: `gdbus monitor` on logind (`LidClosed`, `PrepareForSleep`) and a `systemd-inhibit --mode=delay` sleep lock released once the lock is secure; both ship with glib2 and systemd, which Qt and Hyprland already need. |
| Login screen | An SDDM theme (Qt 6 greeter, `sddm-greeter-qt6`) that is the lock screen's own QML: `reef/scripts/build-sddm.py` copies `modules/lock` with `sddm/shims` behind it into `/usr/share/sddm/themes/reef`. SDDM can't read the user's config, so `services/GreeterExport` writes it to `/var/lib/reef/greeter/theme.conf.user`, which the theme links to. |
| Polkit | Quickshell's polkit agent if available, otherwise a small agent process that the UI talks to. |
| Clipboard | `cliphist` plus `wl-clipboard`. The Clipboard tab lists, searches and pins entries. |
| Shelf | Files and text dropped on the Island (`DropArea`) are kept in `$XDG_RUNTIME_DIR/reef/shelf` and dragged back out as file URIs. |
| Screenshot / recording | `grim` plus `slurp` (or `hyprshot`), and `wf-recorder` / `gpu-screen-recorder`. The lock screen's blurred desktop is a `grim -o` picture per monitor taken just before locking, blurred with `MultiEffect`. |
| Calculator in search | Reef's own parser (`services/Calculator`); `qalc` (libqalculate, optional) for `=` queries it can't read. |
| Audio visualizer | `cava` (raw output) feeding the Pearl and the Island waveform. Its frame rate is capped by the performance setting. |
| Coral | An OpenAI-compatible HTTP client (streaming, configurable base URL, model and key). Optional voice: speech-to-text with whisper.cpp, text-to-speech with piper. Coral's "actions" (for example switching to Neutral) map to Reef IPC commands. |
- **Coral (M8).** `services/Coral.qml` posts `/chat/completions` with `stream: true` through `curl -N` (one `Process` per request, so a stopped request's late output is ignored) and reads the server-sent events line by line. Quickshell's `SplitParser` leaves the blank line between events stuck to the next one (`"\ndata: …"`), so lines are split and trimmed again. The key is read from `coral.apiKeyEnv` and given to curl as a header file on fd 3 (`-H @/dev/fd/3`), never as an argument, since any process can read argv. With no model set, the first id from `/models` is used. Actions are written by the model as `[[Label|action:value]]`; Coral keeps only the ones in its `tools` table with valid values, shows them as buttons, and runs them (the same handlers as Reef's IPC and keybinds) only when pressed. IPC: `coral ask|open|app|voice|stop|clear`. Conversations are kept in `~/.local/share/reef/coral/chats.json` (`{ version, chats: [{ id, title, titled, created, updated, model, messages }] }`, written 400 ms after a change through a `FileView` with atomic writes); after the first reply a quiet non-streaming request asks the model for a 2–6 word title. Attachments: `file --mime-type` decides; images are scaled to 1536 px (ffmpeg) into `coral/files/<chat>/` and sent as base64 `image_url` parts (read with `base64 -w0` just before sending, so the JSON stays small), text and code are inlined as fenced blocks (200 KB), PDFs through `pdftotext`. Reasoning models' `delta.reasoning` / `reasoning_content` is kept with the reply. The app's message list is a `ListView` over `Coral.messages.length` whose delegates read `Coral.messages[index]`, so a streaming reply updates bindings instead of rebuilding every message. Local or cloud: chat goes to `coral.local` or `coral.cloud` (Groq by default: `openai/gpt-oss-120b`), per `coral.chat`; `Coral.curl(cloud, endpoint, path, args)` is the one place requests are built (the key file, else `keyEnv`, on fd 3; endpoints pasted whole are trimmed to their base), and voice uses it too. Groq's chat stream also carries a `reasoning` field, which is ignored. When `/models` is used to pick a model, speech, moderation and embedding models are skipped.
- **Notes (M15).** `services/Notes.qml` lists the folder with `scripts/notes.py index` (Python's standard library: Markdown files, hidden folders skipped, the first line of text after any front matter), searches text with `notes.py search`, and while the app is open runs `notes.py watch` (recursive inotify, one "changed" line per 300 ms burst) to list again. Pins and the last note are kept per folder in `$XDG_STATE_HOME/reef/notes.json`. New notes, renames and the widgets' migration are `sh` with `set -C` / `mv -n`, so no file is ever written over. `components/NoteFile` is one note on disk: a `FileView` with `watchChanges` and `atomicWrites`; what it last read or wrote is `text`, so its own writes are told apart from outside changes. The editor is a `RichText` `TextEdit` whose HTML comes from `modules/notes/markdown.js`: one paragraph per line (empty lines as `-qt-paragraph-type:empty` paragraphs) holding every character of the note once, so `getText()` (paragraph separators back to newlines) is the file and cursor positions carry over when it restyles after each edit (`Qt.callLater`, never while an input method composes); restyling clears Qt's undo, so the editor keeps its own. Summarize with Coral posts one streaming `chat/completions` through `Coral.curl` with Coral's endpoint and model.
- **Weather (M16).** `services/Weather.qml` fetches Open-Meteo's forecast API (no key) with curl: one request for the home city while only widgets hold it, or for every saved city while the app is open (`latitude=a,b&longitude=…` returns a list), every `weather-refresh`. `services/weather.js` builds the URLs, reads the replies (`timeformat=unixtime`, °C, km/h, mm; converted for display), maps WMO codes to the scenes in `tokens.json → weather.conditions`, and computes the sun's elevation and hour angle (low-precision solar position) and the moon's phase; the login screen's shim (XMLHttpRequest) shares it. Places come from Open-Meteo's geocoding; the old `home.weatherLocation` is looked up once (`weather.migrated`). The sky (`modules/weather/Sky`) is a stack of Items: a three-stop gradient interpolated from the sky keyframes, the sun and moon as `Shape`s with radial gradients, stars painted once into three `Canvas`es whose opacity twinkles, clouds as puffs in `layer`ed tiles (rendered once, then only moved), fog bands, a lightning `Shape` and flash, and QtQuick.Particles for rain, drizzle, snow, sleet and hail: per card an `Age` affector ends the near drops on its top edge and `Emitter`s make the splashes and drips, drawn by `ImageParticle`s reparented over the cards. Sprites are white PNGs from `scripts/gen-weather-sprites.py`, tinted by tokens. One `FrameAnimation` drives every drift and the snow settling; scene values are `Spring`s (`effects-slow`), so a change crossfades. **Particles vs shaders:** particles need no build step and know where the cards are; fragment shaders per layer would need precompiled `.qsb` and the cards passed in as uniforms, so none were added. The window counts as hidden when its Hyprland toplevel's workspace isn't active or the screen is locked; then no frame runs.
- **Clock (M14).** `services/Clock.qml` holds the alarms, the ringing, the world clock's cities and the state file (`$XDG_STATE_HOME/reef/clock.json`, a blocking atomic `FileView`, written 400 ms after a change) that also keeps `Countdown`'s timers and `Stopwatch`'s `saved()` state; it starts with the shell (shell.qml's loader reads `Clock.appOpen`). One `Timer` waits for the next alarm, at most a minute at a time, because Qt's timers don't count while the computer sleeps; an alarm more than the ring length overdue is notified as missed. Ringing plays `Sounds.playAlarm` (pw-play or paplay, Clock's own volume, not the UI sounds' toggles) every `alarm-beat` and emits `beat` (the Pearl hops) and `ringOpened` (IslandState opens the Island). Notifications go out with `notify-send -a Reef`. `services/Countdown` keeps `timers` ({ id, name, total, state, endsAt, left }) and still answers its single-timer API for the soonest one (`current`), so the Island, the Pearl, Dive's Timer card and `reef timer` didn't change. City offsets come from `TZ=<zone> date +%z` (read when the cities change and on the hour while the world clock shows); sunrise and sunset from NOAA's approximation in `Clock.sunHours`; places from `https://geocoding-api.open-meteo.com/v1/search` through curl. `components/ToneButton` (moved from Dive) and `components/EmptyState` are shared by the apps.
- **Dive (M13).** `services/Dive.qml` holds the state; `modules/dive/DiveOverlay` is one overlay-layer `PanelWindow` (namespace `reef-dive`), loaded by `ScreenScope` on Dive's monitor only while Dive is open, still closing (`Dive.drawing`) or has pinned cards. Open, it takes the keyboard (`WlrKeyboardFocus.Exclusive`) and a full input mask; closed, the mask is an empty item, so pinned cards let the pointer through. Cards live in `dive.cards` in Config as `{ id: { on, pinned, x, y } }`, x and y fractions of the screen; each card's content is a `Loader` that's only active while the card shows, and the Performance and Audio cards hold `SystemStats` and track the app streams (`PwNodeType.AudioOutStream`) only while they're shown. The replay buffer is `gpu-screen-recorder -r <seconds>` run as a `Process` only while `dive.replay` is on; `Process.signal(10)` (SIGUSR1) saves it into the recordings folder. Play time starts when an app first takes the focus fullscreen (ActiveWindow's signals, no polling). IPC: `dive toggle|open|close|card <id> <on|off|pin|unpin|toggle>|gameMode|saveProfile|replay|status`.
  Game mode (`services/GameMode`) reads Hyprland's `animations:enabled`, `decoration:blur:enabled` and `decoration:shadow:enabled` with `hyprctl getoption -j`, writes them with the DND, Keep awake and power-profile state to `$XDG_STATE_HOME/reef/gamemode.json` (a blocking, atomic `FileView`) and only then applies its parts (`hyprctl eval 'hl.config({ … })'`, or `keyword` on the classic config). A file found at start means game mode is still on: its parts are applied again. Profiles live in `dive.profiles` keyed by window class; `Dive.cards` and `Dive.crosshair` read the profile when the current game has one, so edits land there. Pin a window uses `hl.dsp.window.float/pin({ action, window })` and `hl.dsp.window.set_prop({ prop = "opacity", value, window })`. `services/Clips` lists the newest screenshots and recordings with `find -printf`, makes a still for each video with ffmpeg into `~/.cache/reef/clips`, trims with `ffmpeg -ss -to -c copy` into a new `-trim` file (written as `.part` and renamed) and trashes with `gio trash`. `services/Tasks` runs `ps` every `stats-refresh` while held; Force quit is `kill -KILL`.
  The Library (`services/GameLibrary`) runs `scripts/game-library.py` (Python's standard library only) each time it opens: Steam's `libraryfolders.vdf` and `appmanifest_*.acf` (name, `LastPlayed`; Proton and the Steam runtimes left out) with covers from `appcache/librarycache/<appid>/…library_600x900.jpg`, and Heroic's `legendaryConfig/legendary/installed.json`, `gog_store/installed.json` (titles from `store_cache/gog_library.json`), `nile_config/nile/installed.json`, `sideload_apps/library.json` and `store/timestamp.json`, in both the native and the Flatpak folders. Desktop entries in the Game category are added in QML, launchers and Steam's own shortcuts left out. Play opens `steam://rungameid/<id>` or `heroic://launch?appName=…&runner=…` with `xdg-open`, or runs the entry, and remembers the time in `dive.played`. The controller (`services/Gamepad`, while `dive.controller` is on) runs `scripts/gamepad.py` (standard library only): it opens the `/dev/input/event*` devices udev's database (`/run/udev/data/c13:N`) marks `ID_INPUT_JOYSTICK=1`, which systemd's uaccess rule lets the logged-in user read, and never a keyboard; it waits in `select()` on them, on stdin and on an inotify watch of `/dev/input` (hot-plugging), so nothing polls. It maps `BTN_SOUTH/EAST/NORTH`, `BTN_TL/TR`, `BTN_DPAD_*`, the hat axes and the left stick (on at 60 % of its range, off at 30 %), repeats a held direction (400 ms, then every 120 ms), and prints one button per line, `open` for the configured chord (`dive.padOpen`) and `#pads N` as they come and go. Its stdin takes `grab`/`release` (`EVIOCGRAB`, while Dive is open and `dive.padGrab` is on); it exits when stdin closes, so it never outlives the shell, and the service restarts it after a crash with a doubling wait (1 s to a minute). Each button reaches Dive as `Dive.pad(button)`; the overlay moves the focus spatially (the nearest focusable item in that direction, found by walking its items), calls `clicked()` on A, and moves a focused slider by its step.
- **Coral wake word (M8).** `services/CoralWake.qml`, started by `modules/Commands`. One ffmpeg (`-name 'Reef wake word'`) keeps a ring of 0.5 s raw chunks (`-f segment -segment_wrap 20 -segment_format s16le`, `-c:a pcm_s16le`) in `$XDG_RUNTIME_DIR/reef/wake` and prints the RMS level. A burst (louder than `coral.silenceDb`, ended by `coral.wakeGapMs` of quiet, `wakeMinMs`..`wakeMaxMs` long) is cut from the chunks by modification time (`stat -c %.9Y`; this system's `find` is bfs, which takes no epoch times) into `wake.wav` and written down by `whisper-server` (tiny model, `--prompt 'Hey Coral. Oye Coral.'`, on 127.0.0.1:`coral.wakePort`) or the cloud. Without the prompt tiny hears "Coral" as "Carl"; with it, it sometimes repeats the prompt next to real speech but never invents it from noise. Greetings come out mangled ("Oye Coral" → "Ajay Coral", "Ah, Coral"), so the match is on the name: "Coral" (or what tiny writes for it: corral, carol, carl…) as the first word, or the second after a short word that isn't an article. The request after the phrase is written down again by the main speech-to-text (`CoralVoice.fromClip`), with the phrase stripped. Helpers are started as `setpriv --pdeathsig TERM <program>` (or `exec` into it from `sh`), so the kernel ends them when Quickshell goes, a crash included, and stopping the `Process` stops the program itself; a `sh` wrapper that cleans up after its children leaked them on every reload (Quickshell kills the wrapper outright). A regex kept in a QML `var` property can come back as a new object on each read (lastIndex 0): copy it into a local before looping with `exec`.
- **Loudness from ffmpeg.** `ametadata=mode=print:file=-` buffers when stdout is a pipe: every reading arrives at once when ffmpeg exits. Add `:direct=1`. Speech is told from the room with an adaptive floor (`CoralVoice.isSpeech`): louder than `coral.silenceDb` and `coral.speechMarginDb` above a background level that follows quiet at once and noise slowly (~10 s); a fixed threshold failed on a laptop mic idling at −27 dB. Voice mode pauses playing media while it runs and resumes it after. Once speech has started, softer words count at half the margin (hysteresis), so a quiet syllable doesn't end a sentence. ffmpeg's `pulse` output drops what's still buffered when its input ends (by default up to ~2 s, measured as the last ~0.45 s of a reply going missing), so playback uses `-buffer_duration 150` and `apad=pad_dur=0.5`.
- **Coral voice (M8).** `services/CoralVoice.qml`. Listening: `ffmpeg -f pulse -i default` records 16 kHz mono to `$XDG_RUNTIME_DIR/reef/coral-in.wav` and, through `asplit` + `astats` + `ametadata=print:file=-`, prints the RMS level about 20 times a second (the Pearl's pulse and the end-of-speech detection: `coral.silenceDb`, `coral.silenceMs`). SIGINT lets ffmpeg finish the file. Transcribing (`coral.listen`): in the cloud, `POST /audio/transcriptions` (multipart, `response_format=verbose_json`; Groq's `whisper-large-v3-turbo` answers in about half a second; the language comes back as a name, "Spanish", mapped to a code); locally, `whisper-cli -l auto -oj` (the JSON gives the text and the detected language); its encoder window is sized to the clip (`-ac`, 50 frames a second) since the default 30 s window costs as much for a word as for a paragraph on a CPU, and the temperature fallback is off (`-nf`). Bracketed and parenthesized noise tags (`[BLANK_AUDIO]`, `(indistinct)`) are dropped. Speaking (`coral.speech`): in the cloud, `POST /audio/speech` (`response_format: wav`) when the cloud voice speaks the reply's language (`coral.cloud.speechLanguages`; Groq's Orpheus is English only and needs its terms accepted once in the Groq console), otherwise, or on any cloud error (shown as a toast), `piper -m <voice> -f coral-out.wav` (text on stdin, Markdown stripped); then `ffmpeg -re … -f pulse` plays it while printing the level. Models live in `coral.voiceDir` (default `~/.local/share/reef/voice`): the first `ggml-*.bin`, and one `*.onnx` (+ `.onnx.json`) voice per language prefix. Packages: `whisper-cpp` (extra), `piper-tts` (AUR; its command is `piper-tts`, since `extra/piper` is an unrelated mouse app, and a plain `piper` is used only if it takes `--model`; rendering a sentence takes 3–6 s, mostly Python starting); ffmpeg is already a dependency. On a 2-core i3-1115G4, `ggml-small-q5_1` takes roughly 10 s per encoder pass with language detection adding one; `ggml-base-q5_1` is about 3× faster.
| Displays | `services/Displays`: `hyprctl monitors all -j` lists every output (turned-off ones too); turning one off is `hyprctl eval 'hl.monitor({ output = …, disabled = true })'`, re-applied after `configreloaded`; turning one on is `hyprctl reload`. |
| File chooser | `services/FilePicker` runs `scripts/pick-file.py` (python-gobject), which asks the desktop portal's FileChooser and prints the paths. `config/xdg-desktop-portal/hyprland-portals.conf` prefers xdg-desktop-portal-gnome for it, which is Nautilus's picker (GTK's chooser without it); `hypr/config/reef/rules.lua` floats it small and centered. No Qt `FileDialog`. |
| Sounds | `services/Sounds`: `Sounds.play(name)` runs `pw-play --media-role Notification --volume <sounds.volume>` (or `paplay`) detached on `assets/sounds/<name>.wav`, if `sounds.enabled` and the sound's category are on. The services call it where the event happens (Lock, Shelf, Notifications, Coral, CoralVoice), and PanelState / IslandState for the power actions and the Island opening. The same sound within 80 ms plays once. The service starts on first use, so a sound asked for before it has found its player waits for it. |
| IPC | `IpcHandler` so scripts and keybinds can call `reef island open clipboard`, `reef power`, `reef panel controlcenter`, and so on. |

## Quickshell notes (0.3.2, checked 2026-11-23)

- Every module this plan names is in the installed build, including Bluetooth, Networking and Polkit, plus `IdleMonitor`, `IdleInhibitor`, `BackgroundEffect`, `ColorQuantizer` and `DesktopEntries`. No CLI fallbacks are needed.
- Imports use the config root as the `qs` module: `import qs.theme`, `import qs.services`, `import qs.components`.
- Singletons are created on first use, so a value read at startup may still be a default; bind to it rather than reading once.
- `FileView` creates missing parent directories when it writes. Its `loaded` stays false when a missing file is replaced by `writeAdapter()`, so `Config.loaded` is tracked separately.
- QML treats any name like `onSomething` as a signal handler: never name a property that way (hence `Colors.on.surface`).
- Fonts load straight from the `.woff2` files with `FontLoader`; `font.variableAxes` drives wght, ROND, wdth (Google Sans Flex). Icons load the static Material Symbols instances in `design/fonts/symbols/` (`.ttf`); the variable font's FILL, GRAD, opsz axes are used only for an icon with a non-default weight or grade.
- `Quickshell.Hyprland` fills in after it connects, and `Hyprland.usingLua` turns true then. In Lua mode, dispatches use Lua syntax: `hl.dsp.focus({ workspace = "3" })` (see services/Workspaces).
- `DesktopEntries` loads asynchronously and `byId()` isn't reactive: bindings that call it also read `DesktopEntries.applications.values.length` so they re-run.
- A layer surface gets keyboard focus only with `WlrLayershell.keyboardFocus`; pair Exclusive with `HyprlandFocusGrab` so a click elsewhere releases it, and arm the grab a moment after focusing, or Hyprland clears it at once.
- Debug service state with `qs -p ./reef ipc call reef status`.
- Resizing a layer surface under a resting pointer makes Hyprland send a leave and no enter until the pointer moves, so a surface that grows on hover (the bar, for the Status cay's menus) is created at full height up front with an input mask instead.
- **Performance.** Qt redraws a whole surface on every change and Hyprland then recomposites all of it, so keep surfaces that animate often small: the Island's window is only as wide as its widest form (not the screen). Build heavy content only while it's shown: the overview's window captures exist only while it's open, search computes nothing while closed and lists results in a lazy `ListView`. Avoid rebuilding paths every frame: the wavy progress draws its wave once and slides it inside a clip.
- **Never animate a variable-font axis.** Each new `font.variableAxes` value (FILL, wght, ROND, wdth) makes Qt build a new font instance, which blocks the GUI thread for 100+ ms: the Island ran at ~5 fps while its tab icons filled. `Icon` crossfades an outlined and a filled glyph instead, and the Navigator's active numeral crossfades two weights. Animate opacity between fixed axis values, never the axis itself.
- A child `Process` gets an open stdin pipe. `slurp` reads preset boxes from stdin when it isn't a terminal and never shows its overlay, so run it as `slurp </dev/null`. Send `wl-copy`'s output to `/dev/null`: its background child keeps the pipe open and the `Process` never reports `exited`.
- A `MouseArea` with `hoverEnabled` takes hover from a sibling `HoverHandler` beneath it; to know whether the pointer is anywhere on an item, check both.
- Qt Quick re-sends hover when items move under a still pointer. Where items re-form on hover (the Status row), compare positions in window coordinates and act only on real pointer movement.
- `clip` is rectangular; to clip to a rounded shape, mask a layer with `MultiEffect` (`maskEnabled`, `maskSource`), as the OSD's fill does.
- In Hyprland's Lua mode, `hyprctl dispatch "hl.dsp.cursor.move({x=…,y=…})"` moves the pointer and `hl.dsp.send_shortcut({mods='', key='t'})` types into the focused surface, handy for checking hover and search.
- A Repeater over a JS array hands each delegate a copy of its object, so `indexOf(modelData)` finds nothing; use the delegate's `index`.
- In a `Row`, shorter children sit at the top; cays that share a row with one that grows up (the Navigator into search) anchor to the bottom.
- Quickshell 0.3.2's `Process` has no `exec()`: to restart one, set `running = false` and start again from `exited`.
- Window thumbnails: `ScreencopyView { captureSource: hyprlandToplevel.wayland }`. A HyprlandToplevel's `lastIpcObject` (position `at`, `size`, `class`, `focusHistoryID`) only fills in after `Hyprland.refreshToplevels()`; `Workspaces.refresh()` does it when the overview or switcher opens. Focus a window with `Workspaces.focusWindow()`.
- `Spring.snap()` assigns `target`, which breaks a binding on it; to jump a bound spring, set `value` (and `velocity = 0`) instead.
- Hyprland animates a layer surface as it maps and unmaps (your `layers` animation, often a slide), on top of Reef's own motion. `hypr/reef.lua` sets `no_anim` for `reef-*` layers, so surfaces with their own open/close motion (overview, switcher) map only while they show and play just Reef's motion.
- When a surface that held the keyboard closes, Hyprland refocuses the previous window, which can switch back to its workspace. Switch workspaces or windows after `focus-handoff-delay` (`Workspaces.afterHandoff`). Focus a window by address (`hl.dsp.focus({ window = "address:0x…" })`); `Toplevel.activate()` doesn't change workspace.
- Holding Super: `hypr/reef.lua` binds Super's press to the `reef:superHold` global, and a `GlobalShortcut` gets both its press and release (Commands.qml). The tap-for-search bind is a separate release bind on the same key; PanelState skips that search when the release ends a hold.
- The switcher switches when Alt is released, which it sees because it holds the keyboard while open. A release that happens before the surface gets the keyboard (a very quick Alt+Tab tap) isn't seen; Enter or a click then finishes.
- `transient` is a reserved word in QML; don't use it as a property name.
- To add an Island activity: add an `Activity { … }` to `IslandState.all` at its priority, bind `live` to a service, and add a toggle under `island.activities` in Config. The pill, peek, secondary pill and Now row follow.
- QML's JavaScript engine lacks some newer built-ins (`String.prototype.matchAll`, `Object.fromEntries`); use `RegExp.exec` loops and `reduce`.
- Don't start a `Process` from a change handler with a bound `command`: the binding may not have updated yet. Set `command` right before `running = true`.
- The visualizer writes its cava config to `~/.cache/reef/cava.conf` and runs cava only while a waveform is visible and media plays.
- **Lock.** `services/Lock` checks the password with `PamContext` against `assets/pam.d/reef` (`auth required pam_unix.so`: the user's own password through the setuid helper). If that can't start it retries with the system `login` stack. `ipc call lock preview` shows the lock screen in an overlay without locking (Escape closes it); its power buttons do nothing. If Reef dies while locked, Hyprland shows its "lockdead" screen: from a TTY run `hyprctl --instance 0 'keyword misc:allow_session_lock_restore 1'` and start Reef again. Don't drive the lock screen with synthetic keys while testing: `send_shortcut` goes to the focused *window*, not the lock surface.
- **Island tabs (M6).** Clipboard lists `cliphist list` and refreshes on `wl-paste --watch echo`; pins and "first seen" times live in `$XDG_DATA_HOME/reef/clipboard.json` (cliphist has no times, so entries from before Reef ran show none). The Shelf keeps file paths and text in `$XDG_RUNTIME_DIR/reef/shelf.json`; tiles drag out with `Drag.Automatic` (`text/uri-list` or `text/plain`). The color picker reads one pixel with `grim -g "$(slurp -p)" -t ppm - | tail -c 3`, so it needs no extra tool. The calculator never uses `eval`. The Tools tab is `island-tools-width` (420), so the Island morphs width when you switch to it. To check tab layouts without a running shell, load them in a `FloatingWindow` with `QT_QPA_PLATFORM=offscreen` and save `grabToImage` results (layer-shell windows can't load offscreen).
- **Polkit.** Only one authentication agent can register per session. While polkit-gnome or hyprpolkitagent runs, Reef's `PolkitAgent` logs "An authentication agent already exists" and that agent keeps answering; stop it (and drop it from autostart) to get Reef's dialog. Test with `pkexec true`. Settings: `session.polkitAgent`.
- **Blur.** `BackgroundEffect.blurRegion: Region { item: … }` (attached, from `Quickshell.Wayland`; the ext-background-effect protocol) works on Hyprland 0.57: the compositor blurs what's behind that part of the surface. The power actions blur the whole screen; the overview blurs everything behind it, and the bar blurs its own strip to match. Point the region at an empty item to turn it off. Two things make Hyprland blur the **whole surface** instead: a region with nothing in it (every `FrostRegion` off, so each window keeps a `Region { item: noBlur }` on an empty item), and a region reaching past the surface (a bar sliding off the screen edge), so `FrostRegion` and `FilletRegion` take `bounds` (the window's rect) and stay inside it.
- **Dragging inside a list that reflows** (edit mode's tiles, the cay chips): keep where the drag started and add the drag offset to that, not to the item's current slot, which moves as the others make room.
- **DragHandler zeroes `activeTranslation` before `onActiveChanged(false)` runs.** Keep the last translation yourself (in `onActiveTranslationChanged`) and use it on release, or the drop lands where the drag started (the home widgets did).
- **Zoom.** `scale.zoom` multiplies spacing, corners, type and every pixel size token in `Tokens` (gen-tokens appends `* zoom` to px sizes; ratios and angles stay). Code that uses tokens zooms for free; raw numbers wouldn't. A `FloatingWindow` (Settings) keeps the size Hyprland gave it when it mapped, so changing `implicitWidth` later does nothing: Settings finds its own window in `hyprctl clients -j` (pid + title) and dispatches `hl.dsp.window.resize({ x, y, window = "address:…" })`. Its `minimumSize` must never exceed that size, or Qt draws the content past the window's edge (the old zoom bug).
- **The app menu** lives in the bar's own surface (the Dock and search both live there), like the Status cay's menus: a full-surface `MouseArea` joins the input mask while it's open so any click closes it, and the bar takes the keyboard (Exclusive) until then.
- **Default apps.** `DesktopEntry` has no MIME types, so `DefaultApps` greps `MimeType=` from the desktop files in the usual application folders to find candidates; `xdg-mime query default` / `xdg-mime default` read and set them (xdg-utils, already used for `xdg-open`).
- Testing Config from outside: write `~/.config/reef/config.json` in place. Replacing the file (write a temp file, then rename) drops `FileView`'s watch, and a non-atomic `json.dump` can be read half-written.
- An inline `component` whose root is a `QtObject`, declared in a `PanelWindow`, came up as "is not a type" in Quickshell 0.3.2; use plain objects (Bar.qml spells out one Spring per cay).
- **A Spring only moves when its target changes.** To fade something in again with the same target (a new Settings page), use `restartFrom(0)`; assigning `value` alone leaves it there.
- **New folders need a restart.** Hot reload picks up edits and new files in existing module folders (checked: new bar files loaded live), but a new folder under `reef/` (a new `qs.modules.x`) reports "module is not installed" until Quickshell starts again.
- **Pages loaded by path don't see their folder.** A file a `Loader` loads by `source` (the Settings pages) doesn't resolve types from its own folder by name ("X is not a type"); keep the pieces it shares in `components/` (SettingsSection, OptionCard), which it imports.
- **Unplugging a monitor** sets each per-screen delegate's `modelData` to null *before* the delegate is destroyed, so every binding on `modelData.name` or `.width` throws once. Per-screen surfaces read `modelData?.name ?? ""` and `modelData?.width ?? 0`, and anything registered by screen name keeps the name it registered with (Island's `_registeredAs`). Test hot-plug with `hyprctl output create headless REEF-TEST` and `hyprctl output remove REEF-TEST`.
- **Choosing a monitor.** Never read `Hyprland.focusedMonitor` directly: use `Monitors.focused` (falls back to the first screen while Hyprland names none, or names one Quickshell doesn't list) and `Monitors.showing("bar"|"island", name)` for things that live in the bar or the Island.
- **Performance.** Read `Performance.blur / shapeMorphs / visualizer / liveThumbnails / idleMotion`, never `Config.options.performance.*`: Performance mode overrides them. `Battery.unplugged` is UPower's `onBattery`.
- **Reduce motion** reaches every route: `Spring` snaps spatial values, `MotionAnimation` (Behavior fallback) takes 0 ms for spatial specs, list `Transition`s use 0 ms for spatial movement, and continuous decorative motion (the wave's travel, the edit-mode wiggle) stops.
- **Idle.** `IdleMonitor` (Quickshell.Wayland) with `respectInhibitors` honors Keep awake (the bar's `IdleInhibitor`), fullscreen windows (the `idle_inhibit` rule) and apps. Screens go off with `hl.dsp.dpms({ action = "disable" })` and back with `"enable"` (the togglable actions here are enable/disable, as Caelestia uses them).
- **Lua lists and nil.** `{ maybe_nil, a, b }` walked with `ipairs` stops at the nil: `lib.load_shell()` once listed `vars.reefHypr` (usually nil) first and so never loaded reef.lua from the whole config. Build such lists with `table.insert`.
- **The login screen** is an SDDM theme made from the lock screen's QML (`reef/scripts/build-sddm.py`), because SDDM runs its own Qt 6 greeter (`sddm-greeter-qt6`) as the `sddm` user, with no Quickshell and no `qs` module path. Folder imports with a generated qmldir stand in for `qs.*`: a directory import reads its qmldir's `singleton` lines, and module imports (`import qs.theme`) don't resolve from the theme's folder ("module is not installed"). SDDM gives the theme `sddm` (login, power), `userModel`, `sessionModel`, `keyboard` and `config` (theme.conf, then theme.conf.user over it) as context properties, which singletons see too; models are read through an `Instantiator`. `Qt.atob(string)` is deprecated in Qt 6.12 (it decodes as UTF-8 and warns), so the shimmed Config decodes base64 itself. XMLHttpRequest reads local files only with `QML_XHR_ALLOW_FILE_READ=1`, which `/etc/sddm.conf.d/zz-reef.conf` sets with `GreeterEnvironment`; without it the battery and system widgets stay empty and the rest works. Under `QT_QPA_PLATFORM=offscreen` (software rendering) `MultiEffect` draws nothing, so screenshots there lack the blurred wallpaper; that's the test, not the theme. Test it with `reef greeter-test` (`sddm-greeter-qt6 --test-mode --theme <dir>`: the password isn't checked); SDDM logs to the journal.
- **Hyprland's Lua config (hypr/config).** The API's authority is `/usr/share/hypr/stubs/hl.meta.lua` (names and types) and `/usr/share/hypr/hyprland.lua` (call shapes). `Hyprland --verify-config -c <file>` is strict: it rejects unknown option keys, wrong types, unknown rule fields and animation leaves (exit 1, errors listed after "Config parsing result"). Dispatcher arguments are checked when the dispatcher is built, so `hyprctl repl 'return tostring(hl.dsp.focus({ monitor = "+1" }))'` checks one without running it. `hl.timer` segfaults the checker (no event loop), so the config uses none. `require` resolves from the config's folder. Rule matches are regexes (`[0-9]`, `\\.`), not Lua patterns. `hyprctl eval '<lua>'` runs in the live config's state (its globals persist): that's how Reef recolors the borders with no reload. Hyprland reloads as soon as a file under ~/.config/hypr changes, so installing the config switches a running session at once.
- **Checking QML without the live shell.** A throwaway `ShellRoot` file at the config root (so `qs.*` resolves) can `Qt.createComponent()` each file and log `errorString()` (run on the real display with nothing instantiated for layer-shell files, or with `QT_QPA_PLATFORM=offscreen` for the rest), and render Items or a `FloatingWindow`'s first child with `grabToImage`. Isolate it with `dbus-run-session`, no `HYPRLAND_INSTANCE_SIGNATURE`, and scratch `XDG_*` folders.
- **Edit mode (M7).** Widgets live on a bottom-layer `PanelWindow` with `ExclusionMode.Normal` (it fits inside the bar's exclusive zone); its mask is the widgets' bounds, or the whole surface while editing so drops land. A thumbnail drags out of the panel with `Drag.Automatic` and the MIME type `application/x-reef-widget`; a click adds it too. The bar reserves its zone on the left by changing its anchors (top+bottom+left), so each cay has a `vertical` form.
- IPC (modules/Commands.qml; `reef help` lists the CLI over it): `reef run <action>`, `reef actions`, `reef get <key>`, `reef set <key> <json>`, `reef settings [page]`, `reef dev`, `reef status`, `reef scheme`, `reef timer <duration>`, `reef timerCancel`, `reef toast <text>`, `reef sound <name>`; `island open <tab>|close|toggle|swap|simulate <key>` (simulate shows an activity with its current values); `panel toggle|open <controlCenter|editMode|search|overview|power|calendar|wifi|bluetooth|audio>`, `panel close`, `panel edit` (the control center's edit state), `panel current`; `search open <text>|toggle`; `keyboard next|select <i>|current|list|add <layout> <variant>|remove <i>`; `record start <mode>|stop|toggle <mode>|status`; `screenshot take <region|screen|window>`; `audio volume <N|+N|-N>|mute|micMute`; `brightness set <N|+N|-N>`; `media toggle|next|previous|stop|status`; `look wallpaper <path>|theme <mode>|nightLight`; `home add <kind>|list|remove <id>|size <id> <size>|reset`; `calc evaluate <expr>`; `overview select <n>|go <n>` (drive the open overview without input, e.g. to record its motion with `grim` in a loop); `stopwatch start|pause|toggle|lap|reset`; `keepAwake on <duration>|off|toggle`; `focus start <minutes>|stop|toggle`; `superHold down|up`; `notifications dnd|clear`; `lock lock|preview`; `coral ask|open|app|voice|stop|clear`. Global shortcuts for every action in `Actions.shortcuts` (reef.lua binds them). With more than one Reef running, target one with `qs ipc --pid <pid> call …` (or `REEF_SHELL=<path> reef …`).

## Configuration

- User config lives in `~/.config/reef/config.json`. It's read and written by a `Config` singleton through `FileView` / `JsonAdapter` (or equivalent) and reloaded live.
- Settings groups match the Settings app:
  - **Look**: colorfulness, theme, transparency, seed or static color, home logo.
  - **Scale**: text, spacing and corner multipliers.
  - **Motion**: reduce motion, speed, Island hover reveal.
  - **Per monitor**: bar on/off, Island on/off, bar position (four edges), Island style.
  - **Performance**: `performance.mode` (off | battery | on), blur, shape morphs, visualizer FPS, live thumbnails.
  - **Idle** (Power & performance → When idle): `idle.enabled`, `lockMinutes`, `screenOffMinutes`, `suspendMinutes`, `suspendOnBatteryMinutes`, `whileMedia`.
  - **Apps** (Look → Apps): `appTheme.kitty`, `appTheme.kittyOpacity` (-1 = the token), `appTheme.gtk`. Recordings: `recordings.folder`, `recordings.fps`.
  - **Sound**: `sounds.enabled`, `sounds.volume`, and one switch per category (`lock`, `power`, `island`, `shelf`, `coralListen`, `coralReply`, `notification`).
  - **Coral**: endpoint, model, voice, keybind.
  - **Widgets and tiles**, as saved by edit mode and the control center's edit state: `home.layouts` (per monitor: `{ id, kind, x, y, size, options }`), `controlCenter.tiles` (the ones shown, in order), `controlCenter.sizes` (`small` | `large`), plus `home.temperatureUnit`, `home.wiggle` (and `home.weatherLocation`, read once into `weather.cities`).
  - **Bar**: `bar.cays` (the ids in bar order with two `"|"` zone dividers; `spacer1`…`spacer3` for Spacers), `bar.layoutVersion` (the migration from the old `workspacesCay` / `showSpotlight` switches and the clock inside Status: `Config._migrate()` rewrites `cays` once and saves), `bar.unified`, `bar.statusKeyboard`, `bar.spotlight.system` (`usage` | `temperature`), the cays' options (`clockDate`, `helmSecondary`, `flotsamVisible`, `sonarMetrics`, `sonarApp`, `lagoonTiles`), and the rest of `bar.*`. The bar's edge is per monitor (`monitors.<output>.barPosition`: bottom | top | left | right).
  - **Island**: `island.style` (`island` | `notch`; per monitor `monitors.<output>.islandStyle` overrides it), `island.notchShortcuts`, `island.color`, `island.activities.*` and the rest of `island.*`.
  - **Keyboard**: `keyboard.layouts` (`[{ layout, variant }]`; empty = Hyprland's `input.layout`), `keyboard.options`.
  - **Lock**: `lock.background` (`blur` | `wallpaper`), `lock.user`, `lock.status`, `lock.powerButtons`, `lock.pearl.*`.
  - **Search**: `search.files`, `search.calculator`, `search.run`, `search.commands`.
  - **Coral**: `coral.chat`, `coral.listen`, `coral.speech` (each `local` or `cloud`); `coral.local.{endpoint, model}`; `coral.cloud.{endpoint, keyEnv, model, listenModel, speechModel, speechVoice, speechLanguages}`; `coral.actions`, `coral.voice`, `coral.speak`, `coral.listenLanguage` and the listening thresholds. The cloud key is not in config.json: it's saved to `~/.config/reef/keys/cloud` (mode 600; Settings → Coral), or read from the variable named in `coral.cloud.keyEnv`.

## Fonts

- Google Sans Flex (UI) and Google Sans Code (mono) are under the SIL OFL. Material Symbols Rounded is under Apache-2.0, and so are its static instances in `design/fonts/symbols/` (regenerate them with `python3 reef/scripts/gen-icon-fonts.py`, which needs `pip install fonttools brotli`, after updating the variable font).
- Web copies are in `design/fonts/` for the HTML mockups. For the shell, install the TTF/variable fonts system-wide, either from the font projects' GitHub releases or from AUR packages such as `ttf-material-symbols-variable-git`.
