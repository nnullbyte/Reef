import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// Battery quick menu: the charge (a large percentage over a thin meter, in `error` when low),
// what it's doing and the time left, the power mode (with power-profiles-daemon), and
// Power settings. Grown out of the Battery cay, or inside the control center.
Column {
    id: root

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

    StyledText {
        style: "cardTitle"
        text: I18n.tr("Battery")
    }

    Row {
        spacing: Tokens.space3
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: Battery.icon
            size: Tokens.iconMd
            color: Battery.low ? Colors.error : Colors.on.surface
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "numeralLg"
            color: Battery.low ? Colors.error : Colors.on.surface
            text: Battery.present ? Battery.percent : "—"
        }
    }

    // The charge as a thin meter.
    Rectangle {
        visible: Battery.present
        width: parent.width
        height: Tokens.space1
        radius: Tokens.pill(height)
        color: Colors.surfaceContainerHighest
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, Battery.level))
            height: parent.height
            radius: Tokens.pill(height)
            color: Battery.low ? Colors.error : Colors.primary
        }
    }

    StyledText {
        width: parent.width
        style: "bodyMd"
        color: Colors.on.surfaceVariant
        wrapMode: Text.Wrap
        text: Battery.timeLeft !== "" ? `${Battery.stateText} · ${Battery.timeLeft}` : Battery.stateText
    }

    StyledText {
        visible: Battery.powerSaverAvailable
        style: "labelMd"
        color: Colors.on.surfaceVariant
        text: I18n.tr("Power mode")
    }
    SegmentedButtons {
        visible: Battery.powerSaverAvailable
        width: parent.width
        label: I18n.tr("Power mode")
        options: [{ value: "saver", label: I18n.tr("Saver") }, { value: "balanced", label: I18n.tr("Balanced") }]
            .concat(Battery.hasPerformance ? [{ value: "performance", label: I18n.tr("Performance") }] : [])
        current: Battery.profile
        onSelected: v => Battery.setProfile(v)
    }

    Item {
        id: stretch
        width: 1
        height: Math.max(0, root.minHeight - root.natural - root.spacing)
        visible: height > 0
    }

    MenuButton {
        width: parent.width
        text: I18n.tr("Power settings")
        onClicked: {
            // Act first: closing unloads this menu, and its handler with it.
            Actions.openSettings("power");
            PanelState.closeAll();
        }
    }
}
