# Lock and login

## The lock screen

![The lock screen](../../design/mockups/screens/Lock.png)

Lock with `Super + L`, the power actions, or `reef lock`. Behind the lock is your desktop as it was, blurred (or your wallpaper, blurred: Settings → Lock screen → Background).

The lock screen has two stages, and each has two looks you choose in Settings → Lock screen.

### Locked

- **Clock**: a big clock of four digits tucked into each other, in one of six styles: **Pixel**, **Inflate**, **Metro**, **Overlap**, **Thin** and **Line**, with the date above it and whatever is playing below.
- **Pearl**: the Pearl in the middle showing the time (digital, analog or system stats) or what's playing, with one line below it: the date, a greeting, the weather, the battery or your own text.

Along the bottom: you, the weather and battery, and Sleep, Power off and Restart.

**Press any key or click** to go on to the password. The key you pressed becomes its first character.

### Password

- **Minimal**: the face stays and the bottom row becomes you, the password field and the power buttons.
- **Windowed**: three windows open: your picture, name and password in the middle, and lock widgets (weather, music, notifications, calendar, photo, system meters, network) in the side windows. Arrange them in Settings → Lock screen → Windows, a scaled copy of the real windows: click your window to align it, drag widgets between windows, and select one to resize or remove it.

Each character you type appears as a different shape. A wrong password shakes them back into circles.

The lock goes back to the Locked stage after a short while without typing, or on Escape.

### Your name and picture

Settings → You sets your picture (or uses your account's), its shape, and the name shown.

### Locking automatically

- **When the lid closes** (Settings → Lock screen). Reef holds the suspend until the lock covers every screen.
- **Before sleep**, and **when idle** (Settings → Power & performance → When idle): lock after a few minutes, turn the screens off, then sleep, with separate times on battery.

If the lock screen ever fails, `Super + Alt + L` restarts the shell and locks again.

## The login screen

Reef's login screen is the lock screen itself, running in SDDM, so logging in looks and moves the same way. It adds the session (Reef, or another) and, with more than one account, a button to switch user.

Set it up during install, or later with `reef install --greeter`. Then choose its look in Settings → Lock screen → Login screen:

- **Same as the lock screen**: your lock screen settings, wallpaper and colors.
- **Its own**: a separate face, password style and wallpaper.

SDDM can't read your home folder, so Reef copies what the login screen needs (your look, wallpaper and picture) to `/var/lib/reef/greeter` whenever you change it. `reef greeter-sync` does it right away, and `reef greeter-test` shows the login screen in a window.

## Power actions

![Power actions](../../design/mockups/screens/PowerActions.png)

`Ctrl + Alt + Delete`, `Super + Escape`, the power button, or the power button in the control center. The desktop blurs behind the Pearl and the time, and the Navigator offers **Lock**, **Log out**, **Sleep**, **Restart**, **Power off** and **Cancel**.

## Authentication dialog

![The authentication dialog](../../design/mockups/screens/AuthDialog.png)

When an app needs administrator rights (polkit), Reef asks for your password in its own dialog, with the same shaped password dots. It can be turned off in Settings → Power & performance if you'd rather use another polkit agent.
