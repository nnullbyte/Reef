pragma Singleton
import QtQuick

// The lock screen's Sounds, on the login screen (sddm/): only the password's typing ticks,
// through QtMultimedia's SoundEffect when the greeter has it (qt6-multimedia); without it
// the login screen stays quiet. Volume and the Typing switch come from Settings → Sound
// (exported with your look).
QtObject {
    id: root

    readonly property var options: Config.options.sounds ?? ({})
    readonly property bool on: (options.enabled ?? true) && (options.typing ?? true)
    property int _key: 0
    property var _effects: ({})

    function _effect(name) {
        if (name in _effects)
            return _effects[name];
        let e = null;
        try {
            e = Qt.createQmlObject('import QtMultimedia; SoundEffect {}', root, "Sounds");
            e.source = Qt.resolvedUrl(`../assets/sounds/${name}.wav`);
            e.volume = Math.max(0, Math.min(1, options.volume ?? 0.6));
        } catch (err) {
            e = null;
        }
        const all = Object.assign({}, _effects);
        all[name] = e;
        _effects = all;
        return e;
    }
    function play(name) {}
    function keystroke(erased) {
        if (!on)
            return;
        let name = "keystroke-erase";
        if (!erased) {
            _key = (_key + 1) % 3;
            name = `keystroke-${_key + 1}`;
        }
        _effect(name)?.play();
    }
}
