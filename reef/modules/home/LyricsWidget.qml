import QtQuick
import qs.theme
import qs.services

// The lyrics home widget: just the current song's lyrics (LyricsView) on a MusicSurface,
// Small, Medium or Large like the music widget. Option: the background (the album art's
// color or the theme).
MusicSurface {
    id: root

    Accessible.role: Accessible.Grouping
    Accessible.name: I18n.tr("Lyrics")

    LyricsView {
        anchors.fill: parent
        anchors.margins: root.padding
        ink: root.ink
        fadeColor: root.color
    }
}
