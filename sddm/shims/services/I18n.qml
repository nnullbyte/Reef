pragma Singleton
import QtQuick

// The shell's I18n on the login screen: English for now (the greeter has no translations
// copied yet), so tr(), trc() and trn() hand back the English with the arguments filled in.
QtObject {
    readonly property string language: "en"
    function _fill(text, args) {
        for (let i = args.length; i >= 1; i--)
            text = text.split("%" + i).join(String(args[i - 1]));
        return text;
    }
    function tr(text, ...args) {
        return _fill(text, args);
    }
    function trc(context, text, ...args) {
        return _fill(text, args);
    }
    function trn(one, many, n, ...args) {
        return _fill(Number(n) === 1 ? one : many, [n].concat(args));
    }
}
