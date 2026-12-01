import QtQuick

// Quickshell.Widgets' IconImage for the login screen (sddm/): a square picture.
Image {
    property real implicitSize: 0
    width: implicitSize
    height: implicitSize
    sourceSize.width: implicitSize
    sourceSize.height: implicitSize
    fillMode: Image.PreserveAspectFit
    asynchronous: true
}
