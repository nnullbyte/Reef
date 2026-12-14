# Colors and themes

Reef's colors come from your wallpaper. When you change it, the whole desktop recolors itself with a crossfade: the shell, the terminal, GTK apps and Hyprland's window borders.

## Colorfulness

Settings → Look → Colorfulness sets how much of the wallpaper's color comes through:

| Setting | Surfaces | Accents | Feels like |
| --- | --- | --- | --- |
| **Mono** | Neutral grays | Grays too | E-ink |
| **Neutral** | Lightly tinted | One quiet accent | Quiet glass with one color |
| **Tinted** (default) | Tinted by the wallpaper | The wallpaper's accent, and a second color when there is one | Reef's signature |
| **Vivid** | More tint | Stronger, keeping a vivid wallpaper's strength | Full volume |
| **Deep** | Pure black (pure white in light) | One accent | OLED: black glass with one bright color |

Every text color is checked to keep at least 4.5:1 contrast, whatever the wallpaper.

## Palettes

Instead of the wallpaper, Settings → Look → Palette can use a classic palette: **Gruvbox**, **Catppuccin**, **Nord**, **Tokyo Night**, **Rosé Pine**, **Everforest**, **Solarized** or **Dracula**, each in light and dark.

To pick one color yourself, use "Use static color" on the wallpaper card.

## Light and dark

**Auto** (follows sunset and sunrise, or a schedule), **Light** or **Dark**. The Dark theme tile in the control center and `reef theme auto|light|dark` switch it too.

## Moving wallpapers

Pick a video or a GIF as your wallpaper (Settings → Look → Change wallpaper, or edit mode's wallpaper switcher). It plays silently in a loop, and your colors come from a still frame of it. To save power it pauses while windows are open, when the screen is locked, and in Performance mode; Settings → Look → **Moving wallpaper** lets it play under windows (pause only in fullscreen) or never pause.

## Shape

Settings → Look → **Shape**: Rounded (the default) or **Squared**, which makes every corner in the shell nearly square (4px): buttons, pills, cays, the Island, panels, the screen corners and, with Reef's Hyprland config, the windows.

## Frosted

Settings → Look → Transparency → **Frosted** makes the shell's chrome see-through over a blur: the cays, the unified bar, menus, the control center, edit mode, the OSD, toasts, the switcher and the lock screen's pills. Cards inside panels stay solid so text keeps its contrast. The Island is never frosted.

**Frosted apps** (on with Frosted) makes app windows slightly see-through too. Fullscreen windows, video and image viewers, games and kitty stay solid.

Frosted needs blur, so it stays solid while Blur is off in Settings → Power & performance, or while Performance mode is on.

## Island color

The Island is black by default. If that disappears into a dark wallpaper, Settings → Island → Island color offers **Graphite**, **Tinted** or **Light**.

## Apps that follow along

The installer sets these up, and Settings → Look → Apps turns each on or off:

- **kitty**: its colors, including the 16-color palette, follow the scheme live.
- **GTK apps**: themed with adw-gtk3 in Reef's colors.
- **Hyprland**: window borders, shadows and group bars follow the scheme ("Color Hyprland's borders").
- **fastfetch**: the logo (Reef's or your distro's) in the scheme's colors.
- **Tint app icons** (off by default): draws every app icon in the scheme's colors.

## Fonts

Reef uses **Google Sans Flex** for text, **Google Sans Code** for monospace text and **Material Symbols Rounded** for icons. The installer installs them for every app.

## Sounds

Reef has a small set of interface sounds (lock, unlock, notifications, the Shelf, Coral). Turn them on or off one by one in Settings → Sound → Sounds.

## Motion

Every animation is a spring and can be interrupted. Settings → Accessibility has **Reduce motion** and **Animation speed**.
