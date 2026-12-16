import QtQuick
import qs.theme
import qs.services
import qs.components

// Welcome → Meet Coral: where Coral runs (On this computer, In the cloud, Not now) as three
// rows of one group (the chosen one on primary-container). On this computer, with no model
// yet, it offers the best model that fits (FirstRun.recommended, from Coral's catalog) and
// shows its download, which goes on after the welcome closes. In the cloud is finished in
// Settings → Coral (the endpoint and key), which opens when the welcome ends.
Column {
    id: root
    spacing: Tokens.space2

    property bool active: false
    onActiveChanged: CoralEngine.watch(active)
    Component.onDestruction: if (active)
        CoralEngine.watch(false)

    readonly property var rec: FirstRun.recommended
    readonly property var job: FirstRun.download

    StyledText {
        style: "headlineSm"
        text: I18n.tr("Meet Coral")
        Accessible.role: Accessible.Heading
    }
    StyledText {
        width: parent.width
        wrapMode: Text.Wrap
        style: "bodyLg"
        color: Colors.on.surfaceVariant
        text: KeyBinds.of("dictate") !== "" ? I18n.tr("Reef's assistant: chat, voice, dictation (%1) and help in your folders. It runs where you choose.", KeyBinds.of("dictate"))
            : I18n.tr("Reef's assistant: chat, voice, dictation and help in your folders. It runs where you choose.")
    }
    StyledText {
        topPadding: Tokens.space4
        style: "labelLg"
        color: Colors.on.surfaceVariant
        text: I18n.tr("Coral runs")
    }

    Column {
        width: parent.width
        spacing: Tokens.space1
        Accessible.role: Accessible.Grouping
        Accessible.name: I18n.tr("Coral runs")
        Choice {
            value: "local"
            first: true
            icon: "computer"
            title: I18n.tr("On this computer")
            subtitle: FirstRun.hasModel ? I18n.tr("Private. You already have a model.")
                : root.rec ? I18n.tr("Private. The best fit for this computer: %1, about %2 GB", root.rec.name, root.rec.best.size_gb)
                : CoralEngine.reachable ? I18n.tr("Private. Choose a model in Coral's Models.") : I18n.tr("Private. Coral's engine isn't installed yet (coral setup).")
        }
        Choice {
            value: "cloud"
            icon: "cloud"
            title: I18n.tr("In the cloud")
            subtitle: I18n.tr("An OpenAI-compatible service and your key; Settings opens after this")
        }
        Choice {
            value: "later"
            last: true
            icon: "block"
            title: I18n.tr("Not now")
            subtitle: I18n.tr("Settings → Coral when you want it")
        }
    }

    // The recommended model: Download, then its progress.
    Item {
        width: parent.width
        height: Tokens.dialogButtonHeight
        visible: FirstRun.coralChoice === "local" && !FirstRun.hasModel && root.rec !== null
        PillButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.job
            accent: true
            text: I18n.tr("Download %1", root.rec?.name ?? "")
            onClicked: FirstRun.downloadRecommended()
        }
        Row {
            anchors.fill: parent
            visible: !!root.job
            spacing: Tokens.space3
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - progress.implicitWidth - parent.spacing
                height: Tokens.coralBar
                radius: Tokens.pill(height)
                color: Colors.surfaceContainerHigh
                Rectangle {
                    width: parent.width * Math.min(1, (root.job?.done ?? 0) / Math.max(1, root.job?.total ?? 1))
                    height: parent.height
                    radius: parent.radius
                    color: Colors.primary
                }
            }
            StyledText {
                id: progress
                anchors.verticalCenter: parent.verticalCenter
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: root.job?.state === "error" ? I18n.tr("The download failed; try again in Coral's Models.")
                    : I18n.tr("Downloading, %1 of %2 GB. You can go on meanwhile.", ((root.job?.done ?? 0) / 1e9).toFixed(1), ((root.job?.total ?? 0) / 1e9).toFixed(1))
            }
        }
    }

    component Choice: Rectangle {
        id: choice
        property string value: ""
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property bool first: false
        property bool last: false
        readonly property bool chosen: FirstRun.coralChoice === value
        width: parent.width
        height: Math.max(Tokens.dialogButtonHeight, texts.implicitHeight) + Tokens.space4 * 2
        topLeftRadius: first ? Tokens.radiusXl : Tokens.radiusSm
        topRightRadius: first ? Tokens.radiusXl : Tokens.radiusSm
        bottomLeftRadius: last ? Tokens.radiusXl : Tokens.radiusSm
        bottomRightRadius: last ? Tokens.radiusXl : Tokens.radiusSm
        color: chosen ? Colors.primaryContainer : area.containsMouse || activeFocus ? Colors.surfaceContainerHigh : Colors.surfaceContainer
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: title + ". " + subtitle
        Accessible.checked: chosen
        Keys.onReturnPressed: FirstRun.useCoral(value)
        Keys.onSpacePressed: FirstRun.useCoral(value)
        readonly property color ink: chosen ? Colors.on.primaryContainer : Colors.on.surface
        Icon {
            id: lead
            x: Tokens.space5
            anchors.verticalCenter: parent.verticalCenter
            name: choice.icon
            filled: true
            size: Tokens.iconLg
            color: choice.chosen ? choice.ink : Colors.on.surfaceVariant
        }
        Column {
            id: texts
            anchors.left: lead.right
            anchors.leftMargin: Tokens.space4
            anchors.right: radio.left
            anchors.rightMargin: Tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                style: "bodyLg"
                color: choice.ink
                text: choice.title
            }
            StyledText {
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodyMd"
                color: choice.chosen ? choice.ink : Colors.on.surfaceVariant
                text: choice.subtitle
            }
        }
        Icon {
            id: radio
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space5
            anchors.verticalCenter: parent.verticalCenter
            name: choice.chosen ? "radio_button_checked" : "radio_button_unchecked"
            size: Tokens.iconLg
            color: choice.chosen ? choice.ink : Colors.on.surfaceVariant
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: FirstRun.useCoral(choice.value)
        }
    }
}
