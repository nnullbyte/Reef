# Changelog

All notable changes to Reef are listed here. Reef follows [Semantic Versioning](https://semver.org).

## [Unreleased]

### Added
- **Change a picture with Ideogram 4.6**: add one in Coral's Images page (or right-click one of yours → Change this picture), or attach it in a chat, and say what to change. The rest stays as it was, and the original isn't touched.

### Fixed
- Workflows from ComfyUI's editor with its newer nodes (a choice with settings of its own, inputs that grow) lost some of their values in Coral.

## [1.8.0] - 2026-12-25

Coral goes from a chat window to a workspace: it works in your projects with undo, a sandbox and checks, looks things up on the web, and has a logo.

### Added
- **The Coral app is a workspace**: sessions grouped by project in a slim sidebar, a small prompt box with the project on its edge, and a side pane with what changed, the project's files, a terminal and Coral's plan. What Coral does shows as one quiet line each, code in its answers has blocks of its own, and a session goes on working while you look at another.
- **Undo**: a project is recorded before Coral changes it (apart from your own git). Undo the last turn, go back to an earlier one, put one file back, or redo.
- **A sandbox** (bubblewrap) for the commands Coral runs: only the project can change, with no network and without your keys, your desktop, or the profiles of Firefox, Chrome, Chromium and Brave. A command that needs more asks.
- **Modes**: Plan (only looks), Build, Auto (nothing inside the sandbox asks) and Allow everything; and **permission rules** per command or path, checked before the mode.
- **The web**: Coral searches it (DuckDuckGo, or your own SearXNG) and reads pages and PDFs, in projects and in chats. An address it made up itself, or one on your network, asks first. Settings → Coral → Agent → Use the web.
- **Checking**: after changes Coral runs the project's tests or build and fixes what fails.
- **Extensions**: skills, commands (`/review`, `/test`, `/commit`, `/init`, `/explain` and yours), subagents, rules for certain files, hooks, plugins, MCP servers and memory, all plain files, listed and managed in the app. A project's own hooks, servers and rules are off until you trust it.
- **Scheduled and headless runs**: `coral run "…"` for scripts and CI, `coral schedule` and the app's Scheduled page for work at a time.
- **A model for each task** and providers added from Settings; `/` for commands and `@` for files in the prompt box; something said while Coral works reaches it at its next step.
- **`coral image run`** starts Coral's ComfyUI by itself, with its editor, until Ctrl+C. **Workflows are shared** between the two: what you save, change, rename or delete in ComfyUI's editor or in Coral is the same in the other (Settings → Coral → Images turns it off).
- `coral eval`, twelve small tasks to compare models, quants and prompts with, and `coral runs`, what each run did.
- **Coral has a logo**: a shape that opens like a flower, in a moving gradient, in the app, the Island, search, voice mode and its icon. Settings → Coral → Coral's logo sets its colors and when it moves.

### Changed
- **Coral's agent holds up with small local models**: four tools instead of nine (six with the web), calls repaired or asked again under their schema, a check that the model's chat template carries tools (else they go in the prompt), loops noticed and stopped, long output cut with its start and end kept, old turns summed up, and a prompt that doesn't change so it isn't read again every turn.
- **The Images page** has its prompt box at the bottom and your pictures as a carousel that goes round; a press shows one fullscreen.
- Coral's permissions are now modes: Ask first and Edits allowed became Build (Settings → Ask before edits), Anything goes became Auto. In Auto, leaving the sandbox and MCP tools that change things still ask.
- "Always allow" covers that kind of command (`git commit`), not every command.
- A project's `.mcp.json` starts its servers only once you trust the project.
- Coral's daemon wants a key (kept in `~/.config/coral/token`, readable only by you) for anything that can run something, so other users of the computer and sandboxed commands can't drive it.

### Fixed
- A picture attached in a conversation with tools was read as text.
- After stopping Coral in the middle of a step, the next message could fail.
- A command that ran out of time could leave what it had started running.
- The first message of a new session could fail with "no such session" while the side pane was on Changes.
- A command in the sandbox that wrote to a hidden folder, such as `~/.config/coral`, said it worked though nothing was kept. It fails now, so Coral knows to do it another way.
- Coral skipped its check after changes when it had run something that only looked like it, and `coral run` could exit with 0 while a test failed. Only the project's own check counts now, what a command changed is checked too, and so is the last fix.

### Known issues
- A ComfyUI workflow with subgraphs shows in Coral but can't run from it, unless you export it with Workflow → Export (API) and import that.
- The sandbox doesn't hide other browsers' profiles (Zen, LibreWolf, Vivaldi) or Flatpak apps' data. It has no network unless you turn it on.
- With a recent llama.cpp, the Dashboard shows 0 for what sits on the GPU and in RAM.
- Short recordings in Spanish can be written down wrong, and listening is slow while a large model fills the GPU.

## [1.7.1] - 2026-12-22

### Fixed
- `reef restart`, `reef --safe` and Ctrl+Super+R could leave you without a shell: the new one started before the old one had closed, and gave up.
- An update waits until the old shell is really gone, also when Quickshell crashes as it closes and starts itself again, so the old version can't come back halfway through.

## [1.7.0] - 2026-12-22

### Added
- **`reef install`, `reef update` and `reef uninstall` have a screen of their own** in the terminal: what will change and what you can leave out, the steps as they happen, and what went wrong if something did. Ctrl+C stops between two steps, never halfway through one. A pipe, a very small window, `--yes` or `--plain` gets plain text, as before.
- **Installing and updating can't leave the desktop broken.** The new files are checked first (the shell's QML and the Hyprland config with Hyprland itself), then everything changes at once while Hyprland's reloading is paused. If the new shell doesn't start, the version you had comes back, and so does your Hyprland config. A locked screen is waited for, and mods stay as they were.
- **New in the Store**: 31 wallpapers in 4K (18 pictures and 13 moving ones, from NASA and Wikimedia Commons), 12 presets, and its first mods: Moon, Water and Breathe.
- **Mods**: Reef loads widgets, cays and control-center tiles from `~/.local/share/reef/mods` (Settings → Mods, `reef mods`). They're off until you turn them on, unsigned ones need **Allow unsigned mods**, a broken one is turned off and named, and `reef --safe` starts with none.
- **The Store** (`reef store`): presets and wallpapers from [ReefStore](https://github.com/nnullbyte/ReefStore), installed, updated and removed from its own app. A preset can be tried on your desktop first, with Go back and Keep on the Island. Its mods are signed, and say what they may do before they're installed and when an update wants more. `reef mod check|pack|publish` sends yours.
- **Make your own**: in edit mode, describe a widget or a cay and Coral writes it, live on your desktop or bar. Ask for changes, undo them, and save it as a mod (Settings → Mods → Change it to go on later).
- **Ratings in the Store**: thumbs up and down on what you've installed, counted from GitHub (Settings → Mods → Ratings).

### Fixed
- `reef uninstall` left the `coral` command and its service behind, took the shell's files away while it was running, and could leave Hyprland with a config that loaded files it had just removed. A notification daemon that Reef had kept from starting can start again.
- Going from one moving wallpaper to another left the new one standing still.
- A mod that saved a setting as it started could write over the ones it had saved before.
- Round buttons with only an icon drew it a little to the left.
- A mod with the network permission couldn't reach the hosts it named, and what its commands and requests answered came back empty.
- In edit mode, the dashed outlines around bars had square corners.
- Loading a preset replaced a `config.json` that is a symlink (dotfiles) with a plain file, and the desktop didn't follow it.

## [1.6.0] - 2026-12-21

### Added
- A welcome on first start (your look, your layout, Coral) and a tour of tips that points at the real Island and bar; `reef welcome [tour]` and Settings → About → Show the introduction again.
- The Reef SDK for mods (`reef/sdk/`, `docs/SDK.md`) and a template mod; Reef doesn't load mods yet.
- Coral can use the computer (Settings → Coral → Use the computer): in a folder conversation it looks at the screen and uses the pointer and keyboard, asking before every step.
- Coral downloads a vision model's mmproj with it (and fetches it for ones already downloaded), so local models can look at images.
- **Model settings** in the Coral app: each model's context (with what it costs on this computer), thinking, creativity, KV cache, longest reply and llama-server options; Thinking and Model settings in the chat's model menu; reasoning effort for cloud models.
- With Use the computer on, Coral can use the computer in any conversation, not only one with a folder. The Coral app now tiles like other windows, and dates follow Reef's language even when LC_TIME is another.
- While Coral uses the computer, the screen's edges wave and a small black island shows what it's doing, with Stop (and Super+Shift+Escape) to stop it at once; its questions can be answered there too, and it's left out of Coral's screenshots.
- **Coral, Reef's own local AI** (from Nox): a daemon on 127.0.0.1:8098 that runs models with llama.cpp on NVIDIA, AMD, Intel or the CPU, a terminal app and a CLI (`reef coral tui`, `setup`, `pull`), and other providers (Groq, OpenRouter, Anthropic, Ollama) through one API. Coral is the default for chat in new setups.
- **Dictation**: hold Super+K and speak, and it's typed where you are (tap to keep listening). The screen's edges wave in the shell's colors while you speak, and while Coral's voice mode listens and talks.
- **The Coral app runs Coral**: **Models** (what fits this computer, with each quant's speed, downloads, load and unload), a **Dashboard** (speed, context, where the model sits, the GPU) and **agent mode** (a conversation works in a folder with tools and MCP servers, asking before edits and commands, with the diff).
- **Music**: a Reef app with Now playing, Lyrics, the players, and a **local library** (Songs, Albums, Artists from your music folders, played with mpv). The visualizer can take its color from the album art.
- **Photos plays videos** (play, seek, mute), animates GIFs and WebPs, and opens RAW, HEIF, AVIF, JXL, PSD, XCF and more.
- **Allow everything**, a fourth permission mode for Coral (the shield button, Settings → Coral, `/mode all`): nothing asks, not even using the screen, pointer and keyboard or changing an image workflow.
- Coral sets up its own voice: the first time it starts, it builds whisper.cpp for your graphics card, installs piper and downloads a whisper model and English and Spanish voices into its folder (no root, no packages to install); `coral setup voice` does it by hand. Listening moves to the CPU when a model fills the GPU.
- **Images in Coral**: Coral installs and runs its own ComfyUI. The Coral app gets an Images page (prompt, size, steps, seed, Improve with Coral, a live preview, your pictures) and Workflows & models (Z-Image Turbo, FLUX.2 klein, Ideogram 4.6, Juggernaut XI, RealVisXL Lightning, your own imported, models downloaded in one click), and Coral can make pictures in a chat, asking before it changes a workflow.
- **Moving wallpapers**: a video or GIF as the wallpaper, its colors from a still frame, pausing with windows open, in fullscreen or never (Settings → Look).
- **Clock faces**: the lock screen's six expressive clocks (Pixel, Inflate, Metro, Overlap, Thin, Line) on the desktop clock, and a shape of its own for analog and digital clocks.
- **Behind the subject**: a widget can sit between the wallpaper and its subject (on by default for clocks; `reef depth install` fetches the model).
- **Languages**: Spanish, and Settings → Language (System, English, Español). Counts, times and names inside sentences are translated too ("3 ventanas", "Quitar Notas"), dates follow the language ("miércoles, 16 de diciembre"), and the login screen speaks it too.
- **Island off** (all monitors or one), **Squared** shape (Settings → Look, windows included), **search in the center** (Settings → Search & tools), and a **preview mode** in Notes (Ctrl+Shift+E).

### Changed
- About a fifth less memory: Reef's windows share one render loop, and a paused video wallpaper is unloaded. Opening Photos no longer loads the video drivers until a video is shown, so less stays in memory after closing apps.
- `reef update` installs the packages a new version needs, and only those (this one: `qt6-multimedia` and three Python libraries for Coral).
- Rows of choices wrap onto a second line instead of squeezing their labels.
- Lighter: about a quarter less GPU memory (no depth or stencil buffers), less CPU at rest (the Sonar cay no longer redraws the bar as its numbers change width, screen recordings are looked for less often), and the wake word uses about half the CPU to listen and a third less to check what it heard.

### Fixed
- Reef crashed when the overview or the switcher closed, now and then.
- After a crash the old helpers kept running next to the new ones: two microphones and two whisper-servers for the wake word.
- "Hey Coral" followed by a request in the same breath was rarely noticed.
- Music did nothing when asked to play the songs it had played last, after mpv had quit.
- Night light could load the shader from before its temperature changed.
- The weather's sky kept the shade it opened with, and in the Squared shape the moon sat on a square.
- Text and icons on the accent were black on the clocks, the music widget and the lock screen's Pearl; the overview's labels were unreadable in the light theme.
- Cover art sent as data (mpv) gave the music widgets no color.
- The switcher's windows shrank to a sliver as it closed, and its selection ring was cut off.
- Settings and the apps didn't scroll their sidebar to the open page, and could show their first frame at the wrong size.
- Apps without an icon showed an empty space.
- A click below a note's text put the cursor at its start.
- The lock screen's pictures of the desktop stayed in memory after unlocking.
- Many labels stayed in English in Spanish, the settings found by search included.
- When Coral used the computer from voice mode, the voice Pearl covered the screen and took the keyboard; Coral would press Escape to close it, which stopped its own task. While Coral is in control the Pearl now shrinks to a small orb at the top center that takes no keys or clicks and hides from Coral's screenshots.
- Coral couldn't move the pointer, click, drag or scroll when using the computer: it sent Hyprland the old dispatcher syntax, which a Lua config refuses. It now uses the Lua one (and the old one on older setups), sees a fresh screenshot with the pointer after every step, and can watch the screen for a few seconds.
- `reef photos <file>` (opening a picture from a file manager), `reef notes`, `clock`, `music`, `depth`, `calendar`, `tasks` and `weather` said "unknown option" instead of opening the app; CI now checks every shell command is routed.
- In Spanish, icons asked for a font name that doesn't exist.
- The visualizer could stand still until its style was changed.
- Squared windows could stay round after Reef started.

## [1.5.0] - 2026-12-11

### Added
- **Task Manager**: a Reef app like Windows' Task Manager. **Processes** (apps and background processes with live CPU, memory, PID and user; sortable; End task and End now), **Performance** (CPU, memory, disk, network and GPU graphs with details), **Startup apps** (turn XDG autostart entries on or off) and **Services** (start, stop and restart user or system services). Ctrl+Shift+Escape, search, the System widget and `reef taskmanager` open it.
- **Visualizer** home widget: see-through cava bars, a mirror or a soft wave on the wallpaper, in four colors, at any rotation, and resizable to any size in edit mode (its corner handle or Shift+arrows). **Under the bar** (Settings → Widgets → Visualizer, per monitor in Displays) runs a strip of it along the main bar.
- **Mechanical sounds**: rounded tactile clicks on every button, cay, row, tile, switch, menu item and slider step, brighter mechanical keys for typing into any of the shell's text fields (Settings → Sound → Clicks and Typing), and the lock, power, Island, Shelf, Coral and notification sounds remade as soft thocks, knocks and pops instead of tones.
- **Font** setting (Settings → Look → Font): Google Sans, **Space Grotesk**, **Space Mono** (both bundled) or any installed font.

### Changed
- **Lagoon-blue colors**: Reef's own colors, its default wallpaper and the color logo are a calm blue with a seafoam accent instead of coral and brown.
- **Widget grid**: every widget size is whole widget cells (Small, Medium and Large are the same size for every widget of a shape), and every widget snaps to the same home-grid, so their edges line up. The default layout has a Large clock.
- **Right-click menus everywhere**, in one Pixel-style design: grouped cards, a header for the thing they're about, checks, submenus and full keyboard use. The desktop, widgets, apps, the System menu, the tray, Notes, Coral, Calendar and Dive menus now all share it, and cays, a unified bar's empty part, the Island, notifications, control-center tiles, Shelf and clipboard items gained one. Settings → Look → Menus: Icons in menus and Compact menus. `reef menu …` opens one from the keyboard.
- **Mute an app's notifications** from a notification's menu (until tomorrow or always); Settings → Notifications lists muted apps.
- **Island position**: Left, Center or Right (Settings → Island, edit mode's Island card: click the Island while editing the bars). With **Move out of the way** on, it moves to another place when widgets, a top bar's cays, the control center or edit mode's islands are where it rests, and below its position as a last resort. A Notch in a top bar keeps its place and the bar makes room at either end.
- `reef status` shows where each Island rests and what it keeps clear of.
- **Reset** (Settings → About): put everything, or just the look, the bars and Control Center, the widgets, the Island, the lock screen, notifications or sounds, back to their defaults. Your name and accounts survive a full reset. Also `reef config reset all|<group> …`.
- **New cays**: System Menu, Date, Wi-Fi, Bluetooth, Sound, Battery, Notifications, Keyboard and Power, each one thing from the Status cay as its own cay. Wi-Fi, Bluetooth, Sound, Battery and Date grow into their quick menu like the Clock; System Menu opens its list on a click. The Status cay leaves out anything that has its own cay.
- **Battery menu**: the charge, time left and the power mode. **System menu**: a list apart from the logo, opened with a click: About, Settings, Edit home, Lock, Sleep, Restart, Log out, Power off.
- `reef run batteryMenu` and `reef run systemMenu`.
- **Bar components**: add more bars from presets (Bar, Menu Bar, Dock, Panel, Empty) in Settings → Bar & Island → Bars, each with its own edge, width (full or fit) and alignment, style (separate or unified), floating or attached backdrop, surface (theme, solid, frosted, clear), visibility (always, hide over windows, auto-hide) and reserved space. Your bar becomes the main component and looks the same.
- A **Dock** style for bars: taller, with squircle corners, the cays bare on it and large app tiles (the Dock preset uses it).
- **Height** for every bar (Compact, Regular, Large), any bar can be removed (the main one too), and **Magnify on hover** for the Apps cay.
- The **Clock** cay shows the time, the date or both (it replaces the Date cay).
- The **Island** sits in a top bar's line when nothing is in its way, and stays shown while a top bar does.
- Every cay that's one button now has the same hover (the M3 state layer); items inside cays all light the same way.
- **Presets**: save your whole setup (bars, widgets, colors, wallpaper and the rest) as one file, load it back, import and export it (Settings → Presets). The wallpaper travels inside the file.
- Settings has shorter pages: Bars, Island, Notifications, Search & tools, Apps and Reef apps (from Bar & Island and Apps), Presets, and You under System.
- Bars along the top and bottom run between side bars instead of under them.
- Cays can repeat across bars (all but Home). In edit mode the cays to add are a palette with names on the left and the selected bar's card on the right.
- **Edit mode → Bars**: drag bars from the tray onto free places on any edge, drag cays onto, between and off the bars, select a bar to open its card with every option, and move a selected cay with the arrow keys. The old cay chip editor stays in Settings.

### Performance
- **Search opens about 6× lighter** (CPU to open it, measured): result rows build only the icon they show, only the search field in use builds rows, rows that stay while you type are kept instead of rebuilt, app icons are looked up only for rows in view, and app names are prepared once per app list. File results start 80 ms after a key instead of 200 ms, and the notes folder is re-read at most every 30 s.
- **Shapes are worked out once** and shared (search rows, password dots, clock faces).
- **The overview opens about 2.5× lighter**: its cards and Settings' previews use a small copy of the wallpaper made once per wallpaper, instead of decoding the full picture every time.
- **Edit mode is built only while it's open** on a monitor, instead of always.
- **The lock screen comes up faster**: the picture of the desktop is an uncompressed PPM in `$XDG_RUNTIME_DIR` (in memory, never on disk; old ones in the cache folder are removed), and the wallpaper is decoded only when there's no picture. The bar's Sonar and the System widget stop reading stats while locked.
- Detecting other screen recorders runs one `pgrep` every 2 s instead of three programs.
- Edit mode → Bars: the island's name keeps the width of its longest label, so pointing at the bars to add no longer moves the tiles.

### Fixed
- **Notifications drawn by dunst** (plain grey boxes) instead of Reef: D-Bus could start dunst, mako or swaync at login before Reef was up, and they kept the notifications. `reef install` now masks them and `reef doctor` warns when they can still start.
- Settings → Look: the wallpaper buttons wrap instead of running past their card.
- Compact and Large bars and Small and Large widgets are as sharp as the regular size (text, icons and app icons used to blur when scaled), and the app and Tray menus line up with scaled bars.
- Quick menus grown out of a cay (Status, Clock, Wi-Fi…) stay open while the pointer is on the menu (they closed after a moment), and the Window cay's buttons stay out while pointed at.
- The power actions on a unified bar: the bar keeps its color instead of being dimmed under the scrim.
- Search opening at the bottom stands on the bars along the bottom instead of behind them.
- Bars set to hide over windows (or auto-hide) no longer slide away while the pointer is on their Apps tiles, and the Status cay's hover no longer flickers between its items.
- Edit mode: the Island's Done works while editing the bars, the edit islands and the bar card keep clear of every bar.
- **Typing**: after a click on the desktop with a Note widget on it, the keyboard no longer stays stuck on the desktop (typing went nowhere until search was opened and closed).

## [1.1.0] - 2026-12-10

### Added
- **Clock**: alarms, several timers, the stopwatch and world clocks, with alarms ringing on the Island (Stop, Snooze) even with the app closed. Opens from search, the calendar menu, the clock widget and `reef clock`.
- **Weather**: forecasts for your saved cities under a living sky that follows the real sun, moon, clouds, rain and snow. The widgets, the lock screen and the login screen use the same forecast (Open-Meteo). `reef weather`.
- **Notes**: Markdown notes in a folder you choose (an Obsidian vault works), saved as you type, with pins, search and Summarize with Coral; the home screen's note can show a pinned note. `reef notes`.
- **Photos**: pictures, screenshots and recordings by date, albums that are your real folders (new, rename, move, with Undo), a viewer with zoom, a filmstrip and a slideshow, and crop, straighten, rotate and flip saved as a copy. Set as wallpaper, Add to Shelf, Copy and Trash. Opens from search, the Dock, the photo widget, Settings → Look and `reef photos`.
- **Calendar**: month, week and agenda views; events in your own Personal calendar (an `.ics` file) with repeats and reminders; linked `.ics` files, folders and links, read-only, each in its own color. Opens from search, the Dock, the calendar quick menu, the clock and date widgets, and `reef calendar`.
- A soft typing tick for each character of the lock screen's password (and a lower one for erasing), with its own switch in Settings → Sound; the login screen ticks too when SDDM's greeter has QtMultimedia.
- Settings → Lock screen → Windows: the windowed password edited in place, a scaled copy of the real windows where you click to align your window, select, drag and resize widgets, and add new ones.
- **Dive**, the game overlay (`Super + G`): capture, audio, clips, a crosshair, a pinned window, tasks, game mode with profiles, and a library of your Steam and Heroic games that a controller can drive. Window grouping moved to `Super + Alt + G`.
- **New cays**: Clock, Tray (background apps), Window (the focused window, with pin, float, fullscreen and close), System Monitor (live graphs), Toggles (up to five control-center toggles), Lyrics and Space. Cays that don't fit fold away instead of overlapping.
- **The bar on any edge**: top and right as well as bottom and left, per monitor.
- **Island style → Notch**: the Island hanging from the top edge, sitting in a top bar's line.
- **Special workspaces** in the bar: while one is shown, the workspace numbers blur behind a list of them with their apps.
- **Music** (`Super + M`) and **Messaging** (`Super + D`) special workspaces.
- Edit mode's **wallpaper switcher**, and adding widgets from tiles that follow the pointer to where they go.

### Changed
- Cays have plain names and no descriptions: Apps, Home, Now Playing, Tray, Window, System Monitor, Toggles, Lyrics and Space (with Workspaces, Clock and Status as before).
- **Edit mode** is a row of small islands (Home widgets, Control center, Bar, Wallpaper, Settings, Done) in place of the bar.
- Home is `Super + H` and the Island `Super + I` only (`Super + D` and `Super + M` open Messaging and Music).

### Fixed
- **Installer**: `reef install` no longer stops silently after printing the version when no other display manager is enabled, so the session, the shell and the login screen are set up again. It shows its plan and asks once, asks for the password once up front and keeps sudo fresh (no more "permission denied" halfway), says which step failed and why, hands back files an earlier `sudo ./install.sh` left owned by root, carries on as your user when started with sudo, offers to install SDDM if it's missing, and accepts every install option straight from `./install.sh` (`--greeter`, `--no-packages`, …).
- **Bar on the left**: the Status cay's quick menus open to the right of the column instead of above it.
- **Unified bar**: the cays on it are solid; with Frosted only the backdrop is glass, at a lighter frost.
- **Top-left corner**: clicks there reach the desktop and windows again (the bar's closed app menu was still catching them).
- **OSD**: sliding away it no longer leaves a blurred rectangle behind with Frosted transparency; nor do toasts, the control center, the home menu or the switcher.
- **Panels push the bar**: the middle cays move aside too instead of being covered, opening the control center no longer folds cays away, and a bar too full to make room isn't pushed (the setting says "Not enough room on the bar").
- Bluetooth devices connecting and reconnecting reliably.
- Login screen (SDDM) errors.

## [1.0.0]

The first release: a complete desktop shell for Hyprland 0.57+ and Quickshell 0.3.2+.

### The desktop
- **The bar**: four cays (Dock, Navigator, Spotlight, Status) with live data, quick menus that grow out of the Status cay (calendar, Wi-Fi, Bluetooth, audio), reorderable cays, an optional workspaces cay, a unified bar, and the bar on the left, per monitor.
- **The Island**: live activities (recording, screen sharing, microphone and camera in use, battery, Bluetooth, timer, stopwatch, media, keep awake, notification progress, upcoming events, focus sessions, Coral), a second activity beside it, notifications with inline reply, and the Now, Shelf, Clipboard, Tools and Coral tabs.
- **Control center**: notifications, sixteen quick tiles that can be added, removed, resized and reordered in place, and volume and brightness sliders. A floating OSD and toasts.
- **Search**: apps, commands, settings, files, a calculator (with qalc), running commands, and Ask Coral.
- **Workspace overview** with live thumbnails, and an **Alt+Tab switcher**.
- **Home screen**: eleven widgets (clock, weather, music, lyrics, system, calendar, date, battery, note, photo, apps) in three sizes, and edit mode with a snapping grid.
- **Lock screen**: six clock styles or the Pearl, minimal or windowed password with lock widgets, shaped password characters, lock on lid close and before sleep.
- **Login screen**: the lock screen as an SDDM theme, with its own look if you want it.
- **Power actions**, a **polkit dialog**, and **idle** locking, screen off and sleep.
- **Settings app** with fifteen pages and settings search.

### Coral
- Chat with any OpenAI-compatible service, local or cloud, in the Island and in a full app with saved conversations, attachments (images, text, PDFs), editing, regenerating and reasoning.
- Voice mode with whisper.cpp and piper locally, or cloud speech, and an optional "Hey Coral" wake word.
- Actions Coral can offer as buttons, which run only when pressed.

### Look and feel
- A wallpaper of its own, drawn by Reef until you pick another (or turn drawing off for another wallpaper program).
- Colors from the wallpaper with five levels of colorfulness, eight classic palettes, light, dark or automatic, and a Frosted material.
- Material 3 Expressive springs throughout, with Reduce motion, animation speed and a shell-wide zoom.
- Interface sounds, Performance mode, multi-monitor support, and text contrast of at least 4.5:1 everywhere.
- kitty, GTK apps, fastfetch, starship and Hyprland's borders follow the colors live.

### Installing
- `./install.sh` and the `reef` command install the whole desktop (packages, the shell, Hyprland's config, apps, fonts, the session and the login screen), with `reef update`, `reef doctor` and `reef uninstall`.
- `reef` drives every part of the shell from the terminal.
- PKGBUILDs for `reef` and `reef-git`.

[Unreleased]: https://github.com/ccorchooo/Reef/compare/v1.6.0...HEAD
[1.6.0]: https://github.com/ccorchooo/Reef/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/ccorchooo/Reef/compare/v1.1.0...v1.5.0
[1.1.0]: https://github.com/ccorchooo/Reef/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/ccorchooo/Reef/releases/tag/v1.0.0
