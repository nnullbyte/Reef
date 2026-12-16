import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import qs.modules

// Wi-Fi quick menu (screens/QuickMenus): switch, networks (connected one on
// primary-container), and Network settings. A secured network that isn't saved
// opens a password field under its row.
Column {
    id: root

    property bool active: false
    // Inside Settings → Network the button opens the advanced tools instead of Settings.
    property bool inSettings: false
    property var asking: null       // network waiting for a password
    readonly property bool holdOpen: asking !== null
    // Stretches a taller menu (minHeight) so the button sits at its bottom.
    property real minHeight: 0
    readonly property real natural: {
        let h = 0, n = 0;
        for (const c of children)
            if (c !== stretch && c.visible) {
                h += c.height;
                n++;
            }
        return h + Math.max(0, n - 1) * spacing;
    }

    width: Tokens.menuWifiWidth - Tokens.space4 * 2
    spacing: Tokens.space2_5

    onActiveChanged: Network.scan(active)
    Component.onCompleted: Network.scan(active)
    Component.onDestruction: Network.scan(false)

    Row {
        width: parent.width
        spacing: Tokens.space3
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - toggle.width - parent.spacing
            style: "cardTitle"
            text: I18n.tr("Wi-Fi")
        }
        Switch {
            id: toggle
            label: I18n.tr("Wi-Fi")
            checked: Network.wifiEnabled
            onToggled: Network.setWifiEnabled(!Network.wifiEnabled)
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.spaceHalf
        visible: Network.wifiEnabled

        Repeater {
            model: ScriptModel {
                values: Network.networks.slice(0, 8)
                objectProp: "name"
            }

            ListRow {
                id: row
                required property var modelData
                width: root.width
                icon: Network.signalIcon(modelData)
                title: modelData.name
                subtitle: modelData.connected ? I18n.tr("Connected") : modelData.stateChanging ? I18n.tr("Connecting…") : ""
                selected: modelData.connected
                trailingIcon: modelData.connected ? "check" : Network.secured(modelData) && !modelData.known ? "lock" : ""
                onClicked: {
                    if (!modelData.connected && !modelData.known && Network.secured(modelData))
                        root.asking = root.asking === modelData ? null : modelData;
                    else {
                        root.asking = null;
                        Network.connect(modelData);
                    }
                }

                Rectangle {
                    visible: root.asking === row.modelData
                    width: parent.width
                    height: visible ? Tokens.replyFieldHeight : 0
                    radius: Tokens.pill(height)
                    color: Colors.surfaceContainerLowest
                    border.width: password.activeFocus ? 2 : 1
                    border.color: password.activeFocus ? Colors.primary : Colors.outlineVariant

                    TextInput {
                        TypingSounds {}
                        id: password
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.space4
                        anchors.rightMargin: Tokens.space4
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: Colors.on.surface
                        font: Type.font("bodyMd")
                        clip: true
                        focus: parent.visible
                        Accessible.role: Accessible.EditableText
                        Accessible.name: I18n.tr("Password for %1", row.modelData.name)
                        onVisibleChanged: if (visible) forceActiveFocus()
                        onAccepted: {
                            Network.connect(row.modelData, text);
                            text = "";
                            root.asking = null;
                        }
                    }
                    StyledText {
                        anchors.left: parent.left
                        anchors.leftMargin: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        visible: password.text === ""
                        style: "bodyMd"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Password")
                    }
                }
            }
        }

        StyledText {
            visible: Network.networks.length === 0
            width: parent.width
            height: Tokens.listRowHeight
            horizontalAlignment: Text.AlignHCenter
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: Network.wired ? I18n.tr("Connected by cable") : I18n.tr("Looking for networks…")
        }
    }

    Item {
        id: stretch
        width: 1
        height: Math.max(0, root.minHeight - root.natural - root.spacing)
        visible: height > 0
    }

    MenuButton {
        width: parent.width
        text: root.inSettings ? I18n.tr("Advanced network settings") : I18n.tr("Network settings")
        onClicked: {
            // Act first: closing unloads this menu, and its handler with it.
            if (root.inSettings)
                Quickshell.execDetached(["sh", "-c", "nm-connection-editor || $TERMINAL -e nmtui || kitty nmtui || foot nmtui"]);
            else
                Actions.openSettings("network");
            PanelState.closeAll();
        }
    }
}
