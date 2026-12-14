pragma Singleton
import QtQuick

// The shell's I18n on the login screen: English for now (the greeter has no translations
// copied yet), so tr() hands its text back with the arguments filled in.
QtObject {
    readonly property string language: "en"
    function tr(text, ...args) {
        let out = text;
        for (let i = 0; i < args.length; i++)
            out = out.split("%" + (i + 1)).join(String(args[i]));
        return out;
    }
}
