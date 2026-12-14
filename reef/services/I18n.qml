pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Reef's languages (Settings → Language; region.language). Every string a person reads is
// written in English and passed through tr(), which looks it up in reef/i18n/<code>.json
// ({ "English": "translation" }) and falls back to the English. Bindings that call tr()
// follow a language change at once. scripts/i18n.py keeps the files in step with the code.
//
//   I18n.tr("Open")                    "Abrir"
//   I18n.tr("%1 of %2", a, b)          numbered arguments, after translating
//   I18n.language                      the code in use ("en", "es", …)
Singleton {
    id: root

    // Languages with a file in reef/i18n (English needs none). Keep in step with the folder.
    readonly property var languages: [
        { code: "en", name: "English" },
        { code: "es", name: "Español" }
    ]
    readonly property string systemLanguage: (Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || Qt.locale().name).slice(0, 2).toLowerCase()
    readonly property string language: {
        const set = Config.options.region.language;
        const want = set === "" || set === "system" ? systemLanguage : set;
        return languages.some(l => l.code === want) ? want : "en";
    }
    property var _map: ({})

    function tr(text, ...args) {
        let out = _map[text] || text;
        for (let i = 0; i < args.length; i++)
            out = out.split("%" + (i + 1)).join(String(args[i]));
        return out;
    }

    FileView {
        path: root.language === "en" ? "" : Quickshell.shellPath("i18n/" + root.language + ".json")
        onPathChanged: if (path === "") root._map = {}
        onLoaded: {
            try {
                root._map = JSON.parse(text());
            } catch (e) {
                console.warn("I18n: can't read", path, e);
                root._map = {};
            }
        }
        onLoadFailed: root._map = {}
    }
}
