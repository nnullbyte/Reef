# Music

Music shows what's playing in any app that supports media controls (Spotify, browsers, mpv and most players). Open it from search ("Music"), your app launcher, or `reef music`.

- **Now playing**: the album art, the song, a wavy progress bar you can click or drag to seek, the controls (shuffle, previous, play/pause, next, repeat), the player's own volume when it has one, and a visualizer along the bottom.
- **Lyrics**: the song's lyrics, following along when they're synced (`reef music lyrics`).
- **Library**: the music files in your folders (`~/Music` unless you change it in Settings → Apps → Music), as **Songs**, **Albums** and **Artists**. Click a song to play from there, or open an album or artist and press **Play** or **Shuffle**. The search box filters the library. Your library plays in mpv, so it shows on the Island and answers the media keys like any player.
- **Players**: every app that's playing or paused. Pick one to control it; the Island and widgets follow it until another app starts playing.

Settings → Apps → Music: your music folders, taking the page's color from the album art, and showing or hiding the visualizer. The library needs `mpv` and `mpv-mpris` (`reef install` adds them).

The visualizer anywhere in Reef (the widget, the strip under the bar) can also take its color from the album art: choose **Artwork** as its color.
