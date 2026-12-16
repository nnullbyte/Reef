pragma Singleton
import QtQuick
import "translations.js" as Translations

// The shell's I18n on the login screen (sddm/): the same lookups as services/I18n, from
// translations.js (made by the build from reef/i18n, cut to the strings the login screen
// uses) instead of a FileView. The language is the one Reef exported (region.language).
QtObject {
    id: root

    readonly property string language: {
        const want = Config.options.region?.language ?? "en";
        return want in Translations.languages ? want : "en";
    }
    readonly property var _map: Translations.languages[language] ?? ({})
    readonly property var locale: language === "en" ? Qt.locale() : Qt.locale(language)
    readonly property var _form: {
        const rule = typeof _map._plural === "string" ? _map._plural : "n != 1";
        try {
            return new Function("n", "return Number(" + rule + ");");
        } catch (e) {
            return n => Number(n != 1);
        }
    }

    function _fill(text, args) {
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
            if (f)
                out = f;
        }
        return _fill(out, [n].concat(args));
    }
    function date(d, format) {
        if (d === undefined || d === null || d === "")
            return "";
        const t = d instanceof Date ? d : new Date(d);
        return isNaN(t.getTime()) ? "" : t.toLocaleString(locale, tr(format));
    }
    function time(d, format) {
        return date(d, format);
    }
    function dayName(day, short) {
        return locale.dayName(day, short ? Locale.ShortFormat : Locale.LongFormat);
    }
    function monthName(month, short) {
        return locale.standaloneMonthName(month, short ? Locale.ShortFormat : Locale.LongFormat);
    }
}
