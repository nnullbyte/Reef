# Troubleshooting

Start with `reef doctor`. It checks the programs Reef needs, its config files, its services and the keybinds, and tells you what to fix.

## The shell doesn't start, or disappeared

- Press `Ctrl + Super + R`, or run `reef restart`.
- To see its errors, run it in a terminal: `qs kill -c reef; qs -c reef`.
- Check that `~/.config/quickshell/reef` exists (`reef doctor` does). If not, run `reef install --no-packages`.
- Check your versions: Reef needs Hyprland 0.57+ and Quickshell 0.3.2+ (`hyprctl version`, `qs --version`).

If it started after you added a mod, run `reef --safe`: it restarts Reef with every mod off, and Settings → Mods lets you remove the one at fault.

## The lock screen failed or went blank

Press `Super + Alt + L`. It restarts the shell and locks again. If you can't get past it, switch to a text console (`Ctrl + Alt + F3`), log in, and run `loginctl unlock-sessions`.

## The desktop is a flat color, with no wallpaper

"Draw the wallpaper" is off in Settings → Look, so Reef expects another program (hyprpaper, swww…) to draw it. Turn it back on, or start your wallpaper program.

## My wallpaper program's picture is hidden, or the colors don't match it

Reef draws its own wallpaper on top. Turn off Settings → Look → "Draw the wallpaper", and tell Reef which picture you use with `reef wallpaper ~/Pictures/my.jpg` so the colors come from it.

## Notifications or the password prompt go to another program

Another notification daemon (mako, dunst, swaync) or polkit agent is running and got there first. `reef doctor` names it. Remove it from your autostart and log in again. Dunst, mako and swaync also start on their own (D-Bus starts them when an app sends a notification before Reef is up), so masking them is what keeps them away: `systemctl --user mask --now dunst.service` (`reef install` does this; `unmask` undoes it).

## Tapping Super doesn't open search

- Make sure Reef's Hyprland config is loaded (`reef doctor` checks `~/.config/hypr/reef-shell/`).
- If you installed with `--keep-hypr`, check that your `hyprland.lua` loads Reef's `reef.lua`.
- If you'd rather use a key, set `shellKeys = { search = "SUPER + F1" }` in `~/.config/hypr/user/variables.lua`.

## A key does nothing, or does the wrong thing

Two binds may share it. `reef doctor` lists clashes, and `reef binds` shows every bind. See [Changing keys](configuration.md#changing-keys).

## Coral says it can't connect

- **Coral**: `reef coral status` shows whether the daemon answers and what's loaded; `systemctl --user status coral` and `journalctl --user -u coral` show why it didn't start. Build llama.cpp with `reef coral setup` and download a model in `reef coral tui` (F3).
- **Another server**: make sure the server is running (`ollama serve`) and has a model (`ollama pull <model>`). Check the endpoint in Settings → Coral → This computer.
- **Cloud**: check the endpoint and that a key is saved (or that the environment variable named there is set in your session).
- Errors show in the chat with an **Open Settings** button.

## Something Coral did went wrong

- **"No such session"** on a new session's first message: send it again. It can happen while the side pane is on Changes.
- **A skill or another extension Coral made isn't in Extensions**: its command wrote to a folder the sandbox hides, and that isn't kept. Ask Coral to make it with its edit tool, or save the file yourself in `~/.config/coral`.
- **Coral says it's done, but a test fails**: it can take another command for the check. Ask it to run the tests, or run them yourself.
- **The Dashboard shows 0 on the GPU and in RAM**: a recent llama.cpp no longer says how it split the model. The model itself runs the same.
- **"DuckDuckGo isn't taking searches from here for now"**: it limits how many it takes. Wait a while, or set your own SearXNG in Settings → Coral → Agent.
- **A page can't be read**: some sites refuse programs, or need scripts or a sign-in. Coral says which, and looks elsewhere.

## Coral's voice mode doesn't work

Settings → Coral lists what's missing. Locally you need whisper.cpp, piper, `ffmpeg`, a `ggml-*.bin` whisper model and at least one piper voice; Coral sets all but `ffmpeg` up in `~/.local/share/coral` when its daemon starts (or run `coral setup voice` to see it happen). Press **Look again** after adding them. See [Coral → Voice on this computer](coral.md#voice-on-this-computer).

Listening takes longer (10 to 20 seconds) while a large model fills the GPU, since it moves to the CPU. A smaller whisper model is faster.

## Screen recording does nothing

Install `gpu-screen-recorder`. Recordings are saved to `~/Videos/Recordings`; change it with `reef config set recordings.folder ~/somewhere`.

## The login screen doesn't show Reef's look

- Run `reef install --greeter` to set up SDDM with Reef's theme.
- `reef greeter-sync` copies your current look to it; `reef greeter-test` shows it in a window.
- Settings → Lock screen → Login screen says if SDDM isn't set up for it.

## Everything feels slow

Turn on Settings → Power & performance → **Performance mode**. It turns off blur, shape morphs, the visualizer and live thumbnails. "On battery" does it only when unplugged.

## An update didn't work

`reef update` checks the new version before it changes anything, and puts the old one back if the new one doesn't start, so your desktop stays as it was. The last screen says why. Everything it did is in `~/.cache/reef/last-update.log` (`last-install.log` and `last-uninstall.log` for the others). Run `reef update` again once the cause is fixed.

If its screen doesn't draw well in your terminal, `reef update --plain` does the same in plain text.

## Undoing Reef

`reef uninstall` puts back what Reef replaced. Backups are also next to the originals as `*.reef-bak.<date>`.

## Reporting a bug

Open an issue at [github.com/ccorchooo/Reef/issues](https://github.com/ccorchooo/Reef/issues) with:

- what you did, what you expected and what happened (a screenshot or recording helps);
- the output of `reef doctor`;
- `reef version`, `qs --version` and `hyprctl version`;
- any errors from running `qs -c reef` in a terminal.

Security problems go privately through GitHub's **Report a vulnerability** instead; see [SECURITY.md](../../SECURITY.md).
