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
//   I18n.trc("weather", "Clear")       the same English in another sense: the file's key is
//                                      "weather|Clear", the English is the fallback
//   I18n.trn("%1 window", "%1 windows", n)   a count: %1 is n, more arguments are %2, %3…
//                                      The file keeps the forms under the singular
//                                      ({ "%1 window": ["%1 ventana", "%1 ventanas"] }) and
//                                      picks one with its "_plural" rule ("n != 1": 0 or 1).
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
    // The language's plural rule as a function of n giving the form's index.
    readonly property var _form: {
        const rule = typeof _map._plural === "string" ? _map._plural : "n != 1";
        try {
            return new Function("n", "return Number(" + rule + ");");
        } catch (e) {
            console.warn("I18n: bad _plural rule", rule, e);
            return n => Number(n != 1);
        }
    }

    function _fill(text, args) {
        // Highest number first, so %1 doesn't eat the start of %10.
        for (let i = args.length; i >= 1; i--)
            text = text.split("%" + i).join(String(args[i - 1]));
        return text;
    }

    function tr(text, ...args) {
        const t = _map[text];
        return _fill(typeof t === "string" && t !== "" ? t : text, args);
    }

    function trc(context, text, ...args) {
        const t = _map[context + "|" + text];
        return _fill(typeof t === "string" && t !== "" ? t : text, args);
    }

    function trn(one, many, n, ...args) {
        const forms = _map[one];
        let out = Number(n) === 1 ? one : many;
        if (Array.isArray(forms) && forms.length > 0) {
            const f = forms[Math.max(0, Math.min(forms.length - 1, _form(Number(n)) | 0))];
            if (f) out = f;
        }
        return _fill(out, [n].concat(args));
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
