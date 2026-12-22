import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services

// An app's icon (the Dock, search, the switcher, the overview, the apps widget, Settings).
// With Settings → Look → "Tint app icons" (look.tintIcons) it's drawn entirely in the
// scheme's colors: each pixel's brightness is mapped onto a ramp from a dark primary tone to
// a light one (assets/shaders/icontint.frag), so the shading stays and none of the
// original colors do. Notification images aren't app icons and stay as they are.
// Without a source it's a plain app glyph.
//
//   AppIcon { implicitSize: Tokens.dockAppIcon; source: Apps.iconFor(app) }
Item {
    id: root

    property string source: ""
    property real implicitSize: Tokens.iconLg
    readonly property bool tinted: Config.options.look.tintIcons && source !== ""

    implicitWidth: implicitSize
    implicitHeight: implicitSize
    Accessible.ignored: true

    IconImage {
        id: image
        anchors.fill: parent
        // Asked for at the size it's shown at where the window scales what it draws.
        implicitSize: root.implicitSize * (QsWindow.window?.contentScale ?? 1)
        source: root.source
    }

    // The icon theme has none for this app.
    Icon {
        anchors.centerIn: parent
        visible: root.source === ""
        name: "web_asset"
        size: root.implicitSize
    }

    // The tint eases in and out (effects-default) when the setting changes.
    Spring {
        id: tintAmount
        spec: Motion.effectsDefault
        target: root.tinted ? 1 : 0
    }
    readonly property bool effecting: tinted || tintAmount.value > 0.001

    ShaderEffectSource {
        id: texture
        sourceItem: root.effecting ? image : null
        hideSource: root.effecting
        visible: false
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.effecting
        property variant source: texture
        // The ramp: about tone 20 to tone 90 of primary, in either mode.
        property color dark: Colors.dark ? Colors.on.primary : Colors.on.primaryContainer
        property color light: Colors.dark ? Colors.on.primaryContainer : Colors.primaryContainer
        property real amount: Math.max(0, Math.min(1, tintAmount.value))
        fragmentShader: Qt.resolvedUrl("../assets/shaders/icontint.frag.qsb")
    }
}
