# Photos

![Photos](../../design/mockups/apps/Photos.png)

Photos shows your pictures, screenshots and recordings by date. Open it with "Photos" in search or the Dock, a click on the photo widget, "Choose from Photos" in Settings → Look, or `reef photos`.

## Your library

The library is the folders in Settings → Apps → Photos (`~/Pictures` and `~/Videos` to start with), plus Reef's screenshot and recording folders. Photos keeps nothing of its own besides a cache: thumbnails go in `~/.cache/thumbnails`, where other apps find them too. A change made by another program shows up while Photos is open.

**All photos**, **Screenshots** and **Recordings** are at the top of the sidebar. **Search photos** finds pictures by name or date ("december", "saturday", "2025").

## Albums are folders

Every folder inside your library folders is an album. A folder with folders inside it opens into them when you click it.

- **New album** (or `Ctrl + N`) makes a folder, inside the album you're looking at.
- **Rename** (the pencil at the top, or double-click the album) renames the folder.
- **Move to album…** moves the selected pictures' files into another folder. You can also drag pictures onto an album in the sidebar.

Moves and renames never replace a file: if the name is taken, the new one gets " (2)". Each one shows **Undo** for a few seconds, and `Ctrl + Z` undoes the last ones while Photos is open.

## Choosing pictures

**Select**, `Ctrl + click` or a long press puts circles on the pictures. The bar at the top then has **Copy**, **Add to Shelf**, **Move to album…**, **Trash** and a button to stop selecting. `Ctrl + A` selects everything shown and `Delete` moves the selection to the trash.

The zoom buttons (or `Ctrl + =` and `Ctrl + -`) make the pictures larger or smaller.

## The viewer

Click a picture to open it. Scroll or pinch to zoom (up to 800%), drag to look around, double-click to zoom in or back out, and use `←` and `→` (or the filmstrip) to go through the album. The buttons at the top fade away when you leave the mouse still: **Edit**, **Set as wallpaper**, **Add to Shelf**, **Copy**, **Info** (date, size, camera and folder; `I`), **Slideshow** (`Space`) and **Trash** (`Delete`).

The slideshow fills the screen and changes picture every few seconds. `Space` or a click pauses it, and `Escape` ends it.

Videos show their length and play right in the viewer, with play/pause, seeking, mute and a button to open them in your video player. GIFs and animated WebPs move. Photos also opens camera RAW files (Canon, Nikon, Sony, Fujifilm, Olympus, Panasonic, Pentax, Samsung, DNG), HEIC/HEIF, AVIF, JPEG XL, SVG, PSD, GIMP and Krita files, among others.

## Editing

**Edit** (`E`) can crop (free, the original shape, square, 16:9, 4:3, 3:2 or your screen's), straighten (up to 45° either way), rotate and flip. Drag the corners to crop and drag inside to move the crop. **Save a copy** saves "name (edited).png" next to the picture. **Save over** replaces the picture and puts the original in the trash. Settings can make Save over the default.

## Settings

Settings → Apps → Photos: the library folders, whether videos are included, the thumbnail size, how long the slideshow stays on each picture, and whether edits are saved as a copy.

## From the command line

```bash
reef photos                          # open or close Photos
reef photos ~/Pictures/Trip          # open an album
reef photos ~/Pictures/Trip/a.jpg    # open a picture in the viewer
reef photos undo                     # undo the last move or rename
reef photos status                   # the library, as JSON
```
