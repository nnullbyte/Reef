# The Island

![The Island at rest](../../design/mockups/parts/Island-Rest.png)

The Island is the black pill at the top center of the screen. It shows what's happening right now and opens into a small set of tabs.

## When it shows

- **On the home screen** (no windows open), it's always there. Hover it to see a peek of the current activity with its main control.
- **Over an app**, it hides. Point at the top center for a moment and it drops in over the app; move away and it leaves. It never takes space from your windows.

Press `Super + I` or click it to open it. Escape, the same keys or a click elsewhere close it.

## Where it rests

At the top **center** by default; Settings → Island → **Position** (or per monitor in Displays, or right-click the Island) puts it at the **left** or **right** corner instead. With a bar along the top it sits in the bar's line where none of its cays is, else under the bar.

**Move out of the way** (on by default): if widgets, a bar's cays, the control center or edit mode's islands are where it would rest, it moves to another of its three places, and as a last resort just below whatever is there. It only moves while you aren't using it.

Right-click it for a menu to open a tab, change its style or position, or open its settings.

## Live activities

The Island shows the most important thing happening:

1. **Alarm or finished timer**: it opens the Island by itself, with Stop and Snooze (or +1 min for a timer). See [Clock](clock.md).
2. **Recording**: a red dot and the elapsed time, with Stop.
3. **Screen sharing**: which app is capturing your screen.
4. **Microphone or camera in use**: which apps.
5. **Low battery**, with a button for Power saver.
6. **Charging**: a short notice with the battery level.
7. **Bluetooth device connected**: a short notice with its battery.
8. **Timer**: the soonest timer's time left, with pause, resume and cancel; a badge counts the others.
9. **Stopwatch**: elapsed time, with pause, lap and reset.
10. **Media**: the artwork and a small waveform.
11. **Keep awake**: the time left while the screen is kept on.

It also shows progress from notifications (downloads, copies, installs), your next calendar event in the 15 minutes before it, a focus session, Coral thinking or replying, and your next alarm in the hour before it.

**A second activity** appears as a small black circle beside the Island. Click it, or press `Super + Shift + I`, to swap it onto the Island. When the Island is open, every other activity sits in its own row below it.

Each activity can be turned off in Settings → Island → Activities.

## Notifications

![Notifications in the Island](../../design/mockups/screens/Notifications.png)

Notifications appear inside the Island on the monitor you're using, with a reply field when the app supports it, or its buttons. They stay for six seconds (longer while you hover or type), then move to the control center. Critical notifications stay until you dismiss them.

Click a notification to run its default action. Escape or the close button dismisses it. **Do not disturb** (`Super + Shift + N`) holds back everything but critical notifications.

## Tabs

Open the Island and choose a tab from the small circles to its left, or scroll over it.

### Now

![Now](../../design/mockups/parts/Island-Now.png)

The media player: artwork, a wavy progress bar you can drag to seek, and the controls. The speaker button picks the audio output.

### Shelf

![Shelf](../../design/mockups/parts/Island-Shelf.png)

A temporary place for files, images and text. Drop anything onto the Island to keep it here, then drag it out into another app later. `Super + Shift + V` opens it.

### Clipboard

![Clipboard](../../design/mockups/parts/Island-Clipboard.png)

Your clipboard history, with search and pinned items. `Super + V` opens it. Settings → Search & tools sets how many entries it keeps.

### Tools

![Tools](../../design/mockups/parts/Island-Tools.png)

A calculator, an emoji picker (`Super + .`), a color picker (`Super + Shift + P`), screenshots, a timer and the stopwatch, and screen recording: the screen, with sound, or a region. While recording, the Stop button shows the time. `Super + T` opens it.

### Coral

![Coral in the Island](../../design/mockups/parts/Island-Coral.png)

A chat with Coral, the assistant. See [Coral](coral.md).

## Island color

The Island is black, so it looks like part of the screen's edge. If it disappears into a dark wallpaper or bar, Settings → Island → Island color offers **Graphite**, **Tinted** (from the wallpaper) or **Light**.

## Per monitor

The Island can be turned off everywhere in Settings → Island (the first switch), or on one monitor in Settings → Displays. With it off everywhere, notifications come as toasts; **Show** opens the control center.
