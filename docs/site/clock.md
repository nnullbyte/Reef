# Clock

![Clock](../../design/mockups/apps/Clock.png)

Clock has your alarms, timers, a stopwatch and world clocks. Open it with "Clock" in search or the Dock, the alarm button in the bar clock's calendar menu, "Open Clock" on the clock widget's menu, or `reef clock`. `Ctrl + 1` to `Ctrl + 4` switch pages.

> **Alarms don't wake a suspended computer.** Reef rings them only while your session is running. If the computer is asleep or off at that time, you get a "Missed alarm" notification when you're back. To keep it from going to sleep while an alarm is on, turn on **Keep the computer awake while an alarm is on** in Settings → Apps → Clock.

## Alarms

**Add alarm** makes one an hour from now and opens it. Click an alarm to edit it in place: the hour and minute (type them, use the arrow keys or scroll), the label, the sound (Tide, Chime, Ripple, or a sound file of your own), and how long Snooze waits (5, 10 or 15 minutes). The day circles choose which days it rings; with none chosen it rings once and then turns itself off. The switch turns it on or off, and **Delete** removes it.

When an alarm rings, the Island opens with **Stop** and **Snooze**, the sound slowly gets louder, and the Pearl hops along. If nobody answers, it snoozes once by itself, and after the second ring it stops and leaves a "Missed alarm" notification. In the hour before an alarm, the Island shows it, with a button to turn it off.

## Timers

The chips start a timer right away (1, 3, 5, 10, 15 or 25 minutes). **Custom** takes hours, minutes and seconds. Several timers can run at once. Each card shows its name (click it to rename), the time left in a ring, and pause or resume, **+1 min** and reset. Resetting a timer that's already at its full length removes it.

A finished timer turns yellow and rings until you stop it (or for the ring length in Settings). The Island shows "done" with **Stop** and **+1 min**. While timers run, the Island shows the soonest, with a badge counting the others.

## Stopwatch

**Start**, **Lap**, **Pause** and **Reset**, or `Space` to start and pause and `L` for a lap. The laps are listed newest first; with three or more, the fastest and slowest are marked.

## World clock

The first card is this computer's time. **Add city**, at the top right, opens into a search for places (from Open-Meteo, the same list Weather uses); pick one from the list under it, or press `Escape` to close it. Each card shows how far ahead or behind the city is, its time, and a bar of its day with the real sunrise and sunset and a dot at now. Hover a card (or focus it and press `Delete`) to remove it.

## What's kept

Alarms, timers (with when they end), the stopwatch and its laps, and your cities are saved in `~/.local/state/reef/clock.json`. Restarting Reef picks them up where they were. A timer that ended while Reef wasn't running sends a notification when it comes back.

## Settings

Settings → Apps → Clock: the alarm sound and volume, how long Snooze waits for new alarms, how long an alarm rings, whether timers show in the Island, and keeping the computer awake while an alarm is on. Settings → Bar & Island → Activities can turn off the alarm and timer activities.

## From the command line

```bash
reef clock                    # open or close Clock
reef clock timers             # open a page: alarms, timers, stopwatch, world
reef clock alarm 07:30 Gym    # an alarm that rings once
reef clock ring               # ring a test alarm
reef clock stop               # stop what's ringing (snooze to snooze it)
reef timer 10m                # start a timer
```
