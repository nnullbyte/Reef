pragma Singleton
import QtQuick
import Quickshell
import qs.theme
import qs.services

// The Reef SDK's view of the shell (docs/SDK.md), sdk 1: what a mod may read. Everything here
// is read-only; a mod changes nothing in the shell except through its ModContext, whose calls
// check the permissions in its mod.json. The theme (qs.theme: Colors, Tokens, Type, Motion) and
// the shared components (qs.components) are imported directly.
//
//   import qs.sdk
//   StyledText { text: Reef.time }
Singleton {
    readonly property int sdk: 1

    // Time
    readonly property date now: Time.now
    readonly property string time: Time.time
    function date(d, format) {
        return I18n.date(d, format);
    }

    // Language: a mod's own strings go through its ModContext.tr (its i18n/<lang>.json).
    readonly property string language: I18n.language

    // What's playing
    readonly property var media: ({
            playing: Media.playing,
            title: Media.title,
            artist: Media.artist
        })

    // Power
    readonly property var battery: ({
            present: Battery.present,
            level: Battery.level,
            charging: Battery.charging
        })

    // Weather where you are (the first saved city)
    readonly property var weather: ({
            temperature: Weather.temperature,
            icon: Weather.icon
        })

    readonly property bool reduceMotion: Motion.reduceMotion
}
