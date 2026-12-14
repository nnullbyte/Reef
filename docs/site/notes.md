# Notes

![Notes](../../design/mockups/apps/Notes.png)

Notes keeps your notes as **plain Markdown files** in a folder you choose. It can be an Obsidian vault: Reef adds no files and no settings to it, and your notes stay ordinary files that any editor can open. Open Notes with "Notes" in search or the Dock, "Open in Notes" on the note widget, or `reef notes`. Search also finds notes by title.

## Choosing the folder

The first time, Notes asks you to pick a folder (`~/Documents/Notes` is a good place). Change it later in Settings → Apps → Notes. Hidden folders such as `.obsidian` and `.trash` are left alone.

## Writing

**New note** (`Ctrl + N`) makes `Untitled.md` in the folder you're looking at. Once you've typed a first line and the note has saved, it's renamed after that line. A new note you leave empty goes to the trash.

The editor styles Markdown as you type but never changes what you wrote: the `#`, `**` and other marks stay visible, just dimmed. Headings are larger; bold, italic, strikethrough and `code` are styled; and `[ ]` / `[x]` task boxes tick when you click them. `Ctrl + click` opens a link, or the note a `[[wikilink]]` names. `Ctrl + Z` undoes, `Ctrl + Shift + Z` or `Ctrl + Y` redoes.

Right-click the text (or press the `Menu` key) for the format menu: bold, italic, strikethrough, code and links; plain text or a heading; bulleted, numbered and checklists, quotes and code blocks; and cut, copy and paste. It writes the Markdown for you, and picking a style that's already there takes it off. `Ctrl + B`, `Ctrl + I`, `Ctrl + E` (code) and `Ctrl + K` (link) work too.

Notes save themselves a moment after you stop typing, and when you switch notes or close the window. Every save goes to a temporary file that then replaces the note, so a note is never left half-written.

## Changes from other apps

If a note changes in another app (Obsidian, a sync tool, a text editor) while it's open, Notes loads the new version in place. If you were typing at that moment, a bar asks: **Reload** takes the other version, and **Keep mine** saves yours and moves the other version to the trash, so nothing is lost. New, moved and removed notes show up in the list while Notes is open.

## Finding and organizing

The sidebar has **All notes**, **Pinned**, and your folder's first-level folders, each with a count. **Search notes** looks through titles and text and highlights the matches. The pin button in a note's header pins it. Its menu renames it, shows it in Files, copies it as text, or moves it to the trash (never deletes it). Pins are remembered for each folder.

## Summarize with Coral

The button in a note's header asks Coral for a short summary, using the model set in Settings → Coral. It appears in a card above the note. **Insert at top** adds it to the note, **Copy** copies it, and closing the card discards it. Nothing is written to the file unless you press Insert.

## The note widget

A note widget on the home screen keeps its own text, or shows one of your pinned notes (in edit mode, set **Shows** to "A note from Notes" and choose the **Pinned note**). Typing in it edits that note's file. When you first choose a notes folder, the text of your existing note widgets is saved there as `Widget note.md` (then `Widget note 2.md`…), pinned, and shown by its widget.

## Settings

**Preview** (the eye button in a note's header, or Ctrl+Shift+E) shows the note read-only with its Markdown hidden; task boxes and links still work. The pencil goes back to editing.

Settings → Apps → Notes: the folder, whether the list shows each note's first line, the editor's font (Sans or Mono) and text size, and whether notes open in Edit, Preview or the mode you used last. There's no spell check.
