.pragma library

// Reading a local file on the login screen (sddm/): XMLHttpRequest, which Qt allows only
// with QML_XHR_ALLOW_FILE_READ=1 in the greeter's environment (reef install sets it in
// /etc/sddm.conf.d/reef.conf). `done(text)` gets "" when it can't.
function read(path, done) {
    const x = new XMLHttpRequest();
    x.onreadystatechange = () => {
        if (x.readyState === XMLHttpRequest.DONE)
            done(x.responseText ?? "");
    };
    try {
        x.open("GET", "file://" + path);
        x.send();
    } catch (e) {
        done("");
    }
}
