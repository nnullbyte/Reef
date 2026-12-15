pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Audio levels from cava (raw ASCII output), for the Island's mini waveform, the Pearl, the
// Visualizer home widget and the strip under the bar. One cava runs for all of them, only
// while something asks for it (`users` > 0), while media plays, and while Settings → Power &
// performance → Audio visualizer is on. While a wide consumer shows (`wideUsers` > 0) cava
// splits the sound into visualizer-wide-bars bands (`wideLevels`) and the five-bar `levels`
// are averaged from them; otherwise it runs five bands.
//
//   Component.onCompleted: Visualizer.users++ ; Component.onDestruction: Visualizer.users--
//   (a wide one also does wideUsers++ / wideUsers--)
Singleton {
    id: root

    property int users: 0
    property int wideUsers: 0
    readonly property int narrowBars: 5
    readonly property int wideBars: Tokens.visualizerWideBars
    readonly property int bars: wideUsers > 0 ? wideBars : narrowBars
    readonly property bool enabled: Performance.visualizer
    readonly property bool running: enabled && users > 0 && Media.playing
    // 0..1 each
    property var levels: new Array(narrowBars).fill(0)
    property var wideLevels: new Array(wideBars).fill(0)

    readonly property string configPath: Config.cacheDir + "/cava.conf"
    readonly property string configText: `[general]
bars = ${bars}
framerate = ${Performance.visualizerFps}
autosens = 1

[input]
method = pipewire
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 100
bar_delimiter = 59
frame_delimiter = 10
channels = mono
`

    // cava starts only once its config is on disk: started at once, it read the previous
    // one (five bands while the wide bars waited for more) and stood still until restarted.
    property bool _starting: false
    function _start() {
        cava.running = false;
        _starting = true;
        conf.setText(configText);
        launchFallback.restart();
    }
    // In case a write that changes nothing reports no `saved`.
    Timer {
        id: launchFallback
        interval: 400
        onTriggered: root._launch()
    }
    function _launch() {
        if (!_starting)
            return;
        _starting = false;
        if (running)
            cava.running = true;
    }
    onRunningChanged: {
        if (running) {
            _start();
        } else {
            _starting = false;
            cava.running = false;
            levels = new Array(narrowBars).fill(0);
            wideLevels = new Array(wideBars).fill(0);
        }
    }
    // A different number of bands needs cava started again with its new config.
    onBarsChanged: {
        if (running)
            _start();
    }

    FileView {
        id: conf
        path: root.configPath
        printErrors: false
        onSaved: root._launch()
        onSaveFailed: root._launch()
    }

    Process {
        id: cava
        command: ["cava", "-p", root.configPath]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";").filter(s => s !== "").map(n => Number(n) / 100);
                if (v.length < root.narrowBars)
                    return;
                if (v.length >= root.wideBars) {
                    root.wideLevels = v.slice(0, root.wideBars);
                    // Five bands averaged from the wide ones (for the Island's waveform).
                    const n = root.narrowBars, per = root.wideBars / n, out = [];
                    for (let i = 0; i < n; i++) {
                        let sum = 0, c = 0;
                        for (let k = Math.floor(i * per); k < Math.floor((i + 1) * per); k++, c++)
                            sum += v[k];
                        out.push(c > 0 ? Math.min(1, sum / c * 1.4) : 0);
                    }
                    root.levels = out;
                } else {
                    root.levels = v.slice(0, root.narrowBars);
                }
            }
        }
    }
}
