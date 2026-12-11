# Calendar

![Calendar](../../design/mockups/apps/Calendar.png)

Calendar shows your events by month, week or as an agenda. Open it with "Calendar" in search or the Dock, the calendar button in the bar clock's calendar menu, a click on the clock, date or calendar widget, or `reef calendar`. `Ctrl + 1` to `Ctrl + 3` switch views, `Page Up` and `Page Down` go back and forward a month or a week, and `T` goes to today.

## Your calendars

**Personal** is Reef's own calendar: the events you make are kept in `~/.local/share/reef/calendars/personal.ics`, a standard iCalendar file other apps can read too. If another program changes that file, Calendar picks up the change.

**Add a calendar file** (at the bottom of the sidebar, or in Settings → Apps → Calendar) links an `.ics` file or a folder of them, for example a holidays calendar or one exported from work. You can also paste a calendar's "secret address in iCal format" there. Linked calendars are read-only (they show a lock) and aren't synced online: a linked file is read again when it changes, folders and links every 15 minutes.

Each calendar has a switch that shows or hides it, and a color: click its row to pick one of six. The colors are made from your color scheme, so they change with your wallpaper.

## Views

- **Month**: click a day to select it; double-click it (or press `Enter`) to add an event that day. Click an event to open it, or "+2 more" for that day's week.
- **Week**: drag on empty hours to sketch an event, or double-click an hour. Drag an event to move it (to another day too) and its bottom edge to change when it ends. Events from linked calendars don't move.
- **Agenda**: the next eight weeks, day by day.

**Search events** finds events by their title, place or notes.

## Events

**New event** (or `Ctrl + N`) opens the event dialog: the title, **All day**, when it starts and ends (type a date like "11 Dec" or a time like "930", or use the arrow keys or the scroll wheel), **Repeat** (every day, week, month or year, or **Custom**: every few days, weeks on chosen days, months or years, until a date or for a number of times), **Reminder** (several if you like), the place and notes. `Ctrl + Enter` saves.

Changing or deleting a repeating event asks whether it's for **This event**, **This and later** or **All events**. Deleting shows **Undo** for a few seconds. An event from a linked calendar opens read-only, with **Copy to Personal**.

## Reminders

Reminders come as notifications while you're signed in. If the computer was asleep or off when one was due, you get it as "Missed" when Reef starts again (for reminders from the last day).

## Settings

Settings → Apps → Calendar: linked calendars and their colors, which view it opens on, the first day of the week, the reminder and length new events get, and the hours the week view shows.

## From the command line

```bash
reef calendar                 # open or close Calendar
reef calendar week            # open a view: month, week, agenda
reef calendar agenda tomorrow # on a day: today, tomorrow or 2026-12-24
reef calendar refresh         # read linked calendars again
reef calendar status          # calendars and the next event, as JSON
```
