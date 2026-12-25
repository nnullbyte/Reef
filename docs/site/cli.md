# The reef command

`reef` drives the running shell and looks after the installation. The installer puts it on your PATH. `reef help` lists everything.

Shell commands need Reef to be running. They're also what Reef's keybinds call, so anything you can do with a key you can do from a script.

## Surfaces

| Command | What it does |
| --- | --- |
| `reef search ["text"]` | Open search, optionally with text in it |
| `reef overview` | Workspace overview |
| `reef home` | The home screen |
| `reef island [tab]` | Open the Island, optionally on a tab (`now`, `shelf`, `clipboard`, `tools`, `coral`) |
| `reef edit` | Edit mode |
| `reef power` | Power actions |
| `reef lock [preview]` | Lock, or preview the lock screen without locking |
| `reef control-center [edit]` | The control center, or its tile editor (also `reef cc`) |
| `reef welcome [tour]` | The welcome again, or just the tour of tips |
| `reef settings [page]` | Settings, optionally on a page: `look`, `displays`, `bar`, `apps`, `widgets`, `sound`, `network`, `bluetooth`, `coral`, `keyboard`, `power`, `accessibility`, `about` |
| `reef clipboard`, `emoji`, `shelf`, `tools` | Open that part of the Island |
| `reef color-picker` | Pick a color from the screen |

## Coral

| Command | What it does |
| --- | --- |
| `reef coral ask "question"` | Ask in the Island |
| `reef coral app` | The Coral app |
| `reef coral work [folder]` | A new session in a folder, in the app |
| `reef coral images`, `extensions`, `scheduled` | Those pages of the app |
| `reef coral voice` | Voice mode |
| `reef coral stop` | Stop the current reply |
| `reef coral new` | Start a new conversation |
| `reef coral run "task"` | Work on something with nobody there: `--cwd`, `--mode plan\|build\|auto\|all`, `--model`, `--json`, `--yes` |
| `reef coral schedule` | Runs at a time: `add --at "daily 03:00" "task"`, `ls`, `on`, `off`, `run`, `log`, `rm` |
| `reef coral image run` | ComfyUI by itself, with its editor and Coral's workflows, until Ctrl+C: `--port`, `--no-browser`, `-- --lowvram` for ComfyUI's own options |
| `reef coral eval` | Compare models, quants and prompts on small tasks; `--results` |
| `reef coral runs [id]` | What past runs did |
| `reef coral plugin`, `mcp`, `memory` | Plugins, MCP servers, what Coral remembers: `ls`, `add`, `rm` |
| `reef coral extras`, `trust`, `template` | What this folder brings; let it run; whether the model's template carries tools |

## Capture

| Command | What it does |
| --- | --- |
| `reef screenshot [region\|screen\|window]` | Take a screenshot (default: region) |
| `reef record [screen\|sound\|region]` | Start recording (default: screen) |
| `reef record stop` | Stop recording |
| `reef record status` | Is it recording? |

## Levels and media

| Command | What it does |
| --- | --- |
| `reef volume [N\|+N\|-N\|mute]` | Set, raise, lower or mute the volume |
| `reef mic-mute` | Mute or unmute the microphone |
| `reef brightness [N\|+N\|-N]` | Set, raise or lower the brightness |
| `reef media [toggle\|next\|previous\|stop\|status]` | Control the player |

## Keyboard layouts

| Command | What it does |
| --- | --- |
| `reef layout next` | Switch to the next layout |
| `reef layout list` / `current` | List the layouts, or show the current one |
| `reef layout add <code> [variant]` | Add a layout, e.g. `reef layout add es` |
| `reef layout remove <n>` | Remove the n-th layout (from 1) |

## Toggles and time

| Command | What it does |
| --- | --- |
| `reef dnd` | Do not disturb |
| `reef night-light` | Night light |
| `reef dark-mode` | Dark theme |
| `reef keep-awake [30m\|off]` | Keep the screen on, for a while or until turned off |
| `reef focus [minutes\|stop]` | Start or stop a focus session |
| `reef timer <5m\|90s\|1h30m\|stop>` | Start a timer, or cancel the soonest |
| `reef notes [new\|open <file>]` | Open Notes (or close it), start a new note, or open a note |
| `reef weather [city]` | Open Weather (on a saved city), or close it |
| `reef weather scene <scene> [hh:mm] [wind]` | Force a sky to review it (`clear`, `partly-cloudy`, `rain`, `thunderstorm`, `heavy-snow`…; `off` goes back) |
| `reef photos [folder\|file]` | Open Photos (on an album, or a picture in the viewer), or close it |
| `reef photos undo\|refresh\|status` | Undo the last move or rename; read the folders again; the library as JSON |
| `reef calendar [month\|week\|agenda] [YYYY-MM-DD\|today\|tomorrow]` | Open Calendar (on a view and a day), or close it |
| `reef calendar refresh\|status` | Read the linked calendars again; calendars and the next event as JSON |
| `reef clock [alarms\|timers\|stopwatch\|world]` | Open Clock (on a page), or close it |
| `reef clock alarm <HH:MM> [label]` | Add an alarm that rings once |
| `reef clock ring\|stop\|snooze` | Ring a test alarm; stop or snooze what's ringing |
| `reef clock status` | Alarms, timers, the stopwatch and what's ringing, as JSON |
| `reef calc <expression>` | Work something out, e.g. `reef calc '2^10'` |

## Look and home

| Command | What it does |
| --- | --- |
| `reef wallpaper [image]` | Set the wallpaper (the colors follow) |
| `reef theme [auto\|light\|dark]` | Light or dark |
| `reef colors` | Make new colors from the wallpaper |
| `reef mods` | Your mods, and why one is off |
| `reef mods enable\|disable\|remove <id>` | Turn a mod on or off, or delete it |
| `reef mods safe [off]` | Every mod off until Reef restarts, or back on |
| `reef mod check\|pack\|publish <folder>` | Check a mod you made, zip it, or send it to the Store (it shows what it sends first) |
| `reef store [presets\|wallpapers\|mods\|installed]` | Open the Store (on a page), or close it |
| `reef store back\|keep` | Answer a preset you're trying |
| `reef widget list` | The widgets on the home screen, with their ids |
| `reef widget add <kind>` | Add a widget: `clock`, `weather`, `media` (music), `lyrics`, `system`, `calendar`, `date`, `battery`, `notes`, `photo`, `apps` |
| `reef widget remove <id>` | Remove one |
| `reef widget size <id> small\|medium\|large` | Resize one |
| `reef widget reset` | Back to the default layout |

## Settings and everything else

| Command | What it does |
| --- | --- |
| `reef config get [key]` | Print a setting, or all of them |
| `reef config set <key> <value>` | Change a setting, e.g. `reef config set bar.unified true` |
| `reef config reset all\|<group> …` | Put settings back to their defaults and reload the shell (`all` keeps you and your accounts), e.g. `reef config reset lock` |
| `reef config edit` | Open `config.json` in `$EDITOR` |
| `reef config path` | Where `config.json` is |
| `reef actions` | List every action |
| `reef action <name>` | Run one |
| `reef notifications clear` | Clear notifications |
| `reef status` | What the shell is doing |
| `reef binds` (or `reef keys`) | Every keybind |
| `reef ipc <target> <function> [args]` | Call any of the shell's IPC functions directly |

## Looking after Reef

| Command | What it does |
| --- | --- |
| `reef install [options]` | Set up the whole desktop; see [Installation](installation.md#installer-options) |
| `reef update` | Get the latest Reef and put it in place, leaving files you changed alone; see [Updating](installation.md#updating) |
| `reef doctor` | Check programs, services, config files and keybinds |
| `reef uninstall` | Remove Reef and put back what it replaced; see [Uninstalling](installation.md#uninstalling) |
| `reef restart` | Restart the shell |
| `reef greeter-sync` | Copy your look to the login screen now |
| `reef greeter-test` | Show the login screen in a window |
| `reef version` | Print Reef's version |

## Running from a checkout

`REEF_SHELL=<path to reef/>` sends shell commands to `qs -p <path>` instead of the installed shell, for working on Reef.
