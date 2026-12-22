import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar
import qs.modules.coral

// Make your own (screens/Maker, services/Maker): Widget or Cay, what you asked and what Coral
// said and did, what the version wants to be allowed, a widget's size, the field, and Undo and
// Save. Its conversation scrolls when it's taller than the room beside the islands.
Item {
    id: root

    property real room: 0
    property bool showing: false
    // The first press on Close with something unsaved asks; the draft goes on the second.
    property bool confirming: false
    signal saved(string id)
    onShowingChanged: {
        confirming = false;
        if (showing)
            focusField.restart();
    }
    Timer {
        id: focusField
        interval: 1
        onTriggered: Maker.ready ? field.forceActiveFocus() : setup.forceActiveFocus()
    }
    function send() {
        if (Maker.busy)
            return;
        Maker.ask(field.text);
        field.text = "";
    }

    width: Tokens.editMakerWidth
    height: heightSpring.value
    Spring {
        id: heightSpring
        spec: Motion.spatialDefault
        target: Math.min(root.room, head.height + log.want + foot.height + Tokens.space4 * 2 + Tokens.space3 * (log.want > 0 ? 2 : 1))
    }
    Accessible.role: Accessible.Pane
    Accessible.name: I18n.tr("Make your own")

    RectangularShadow {
        anchors.fill: parent
        radius: Tokens.radiusXl
        offset.x: Colors.shadowMenu.x
        offset.y: Colors.shadowMenu.y
        blur: Colors.shadowMenu.blur
        color: Colors.shadowMenu.color
        cached: true
        visible: !Colors.frosted
    }
    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusXl
        color: Colors.chrome(Colors.surfaceContainer)
        border.width: Colors.frosted ? 1 : 0
        border.color: Colors.frostEdge
    }

    Column {
        id: head
        x: Tokens.space4
        y: Tokens.space4
        width: root.width - Tokens.space4 * 2
        spacing: Tokens.space3
        Item {
            width: parent.width
            height: Tokens.coralButton
            Icon {
                id: mark
                anchors.verticalCenter: parent.verticalCenter
                name: "auto_awesome"
                filled: true
                size: Tokens.iconMd
                color: Colors.primary
            }
            StyledText {
                x: mark.width + Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                style: "cardTitle"
                text: I18n.tr("Make your own")
            }
            ToneButton {
                anchors.right: parent.right
                implicitHeight: Tokens.coralButton
                icon: root.confirming ? "" : "close"
                text: root.confirming ? I18n.tr("Discard") : ""
                label: root.confirming ? text : I18n.tr("Close")
                tone: root.confirming ? "error" : "neutral"
                onClicked: {
                    if ((Maker.unsaved || Maker.busy) && !root.confirming) {
                        root.confirming = true;
                        return;
                    }
                    Maker.discard();
                    Maker.open = false;
                }
            }
        }
        SegmentedButtons {
            readonly property bool fixed: Maker.turns.length > 0 || Maker.changing
            width: parent.width
            enabled: !fixed
            opacity: fixed ? Tokens.disabledOpacity : 1
            label: I18n.tr("What to make")
            options: [{ value: "widget", label: I18n.tr("Widget") }, { value: "cay", label: I18n.tr("Cay") }]
            current: Maker.kind
            onSelected: v => {
                Maker.kind = v;
                PanelState.editSection = Maker.section;
            }
        }
    }

    Flickable {
        id: log
        readonly property real want: Maker.turns.length > 0 ? turns.implicitHeight : 0
        x: head.x
        y: head.y + head.height + Tokens.space3
        width: head.width
        height: Math.max(0, foot.y - Tokens.space3 - y)
        visible: want > 0
        clip: true
        contentHeight: turns.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        // The newest words stay in sight.
        onContentHeightChanged: contentY = Math.max(0, contentHeight - height)
        onHeightChanged: contentY = Math.max(0, contentHeight - height)

        Column {
            id: turns
            width: log.width
            spacing: Tokens.space3
            Repeater {
                model: Maker.turns.length
                Column {
                    id: turn
                    required property int index
                    readonly property var said: Maker.turns[index] ?? ({ ask: "", text: "", steps: [], error: "" })
                    readonly property bool working: Maker.busy && index === Maker.turns.length - 1
                    width: turns.width
                    spacing: Tokens.space2
                    Rectangle {
                        anchors.right: parent.right
                        width: Math.min(turn.width - Tokens.space12, question.implicitWidth + Tokens.space3_5 * 2)
                        height: question.implicitHeight + Tokens.space2_5 * 2
                        color: Colors.secondaryContainer
                        radius: Tokens.coralBubbleRadius
                        bottomRightRadius: Tokens.coralBubbleTail
                        StyledText {
                            id: question
                            x: Tokens.space3_5
                            y: Tokens.space2_5
                            width: Math.min(implicitWidth, turn.width - Tokens.space12 - Tokens.space3_5 * 2)
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            style: "bodyMd"
                            color: Colors.on.secondaryContainer
                            text: turn.said.ask
                        }
                    }
                    Repeater {
                        model: turn.said.steps
                        Step {
                            required property var modelData
                            icon: modelData.icon
                            text: modelData.text
                        }
                    }
                    StyledText {
                        visible: text !== ""
                        x: Tokens.space1
                        width: parent.width - Tokens.space1 * 2
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        style: "bodyMd"
                        text: turn.said.text.trim()
                    }
                    Step {
                        visible: turn.working
                        icon: "progress_activity"
                        current: true
                        text: Maker.now
                    }
                    Step {
                        visible: turn.said.error !== "" && !turn.working
                        icon: "error"
                        text: turn.said.error
                    }
                }
            }
        }
    }

    component Step: Item {
        id: step
        property string icon
        property string text
        property bool current: false
        width: parent?.width ?? 0
        height: line.implicitHeight
        Icon {
            x: Tokens.space1
            name: step.icon
            size: Tokens.iconSm
            color: step.current ? Colors.primary : step.icon === "error" ? Colors.error : Colors.on.surfaceVariant
            RotationAnimator on rotation {
                running: step.current && step.visible && !Motion.reduceMotion
                from: 0
                to: 360
                loops: Animation.Infinite
                duration: Tokens.coralBeat * 2 / Motion.speed
            }
        }
        StyledText {
            id: line
            x: Tokens.space1 + Tokens.iconSm + Tokens.space2
            width: parent.width - x
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            style: "bodyMd"
            color: step.current ? Colors.on.surface : Colors.on.surfaceVariant
            text: step.text
        }
    }

    Column {
        id: foot
        x: head.x
        y: root.height - height - Tokens.space4
        width: head.width
        spacing: Tokens.space3

        EmptyState {
            id: setup
            visible: !Maker.ready
            anchors.horizontalCenter: parent.horizontalCenter
            icon: "auto_awesome"
            tint: "primary"
            text: I18n.tr("Coral writes it for you")
            buttonText: I18n.tr("Set up Coral")
            onClicked: {
                PanelState.closeAll();
                Actions.openSettings("coral");
            }
        }

        Repeater {
            model: Maker.busy ? [] : Maker.wants
            Rectangle {
                id: want
                required property var modelData
                width: foot.width
                height: Tokens.editIslandHeight
                radius: Tokens.pill(height)
                color: Colors.tertiaryContainer
                Icon {
                    id: wantIcon
                    x: Tokens.space3_5
                    anchors.verticalCenter: parent.verticalCenter
                    name: want.modelData.icon
                    size: Tokens.iconMd
                    color: Colors.on.tertiaryContainer
                }
                StyledText {
                    x: wantIcon.x + wantIcon.width + Tokens.space2_5
                    width: allow.x - x - Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    style: "tileLabel"
                    color: Colors.on.tertiaryContainer
                    text: want.modelData.text
                }
                // One press allows all the version asks for: it runs again with them.
                Chip {
                    id: allow
                    visible: want.modelData.key === Maker.wants[0]?.key
                    anchors.right: parent.right
                    anchors.rightMargin: (parent.height - height) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    text: Maker.wants.length > 1 ? I18n.tr("Allow all") : I18n.tr("Allow")
                    Accessible.name: text + ": " + Maker.wants.map(w => w.text).join(", ")
                    onClicked: {
                        field.forceActiveFocus();        // it goes
                        Maker.allow();
                    }
                }
            }
        }

        StyledText {
            visible: Maker.kind === "cay" && BarCays.isFolded(Mods.previewId)
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Not enough room on the bar")
        }

        SegmentedButtons {
            visible: Maker.kind === "widget" && Maker.version !== null
            width: parent.width
            label: I18n.tr("Size")
            options: Home.sizesOf(Mods.previewId).map(v => ({ value: v, label: Home.sizeLabels[v] }))
            current: Maker.size
            onSelected: v => Maker.size = v
        }

        Rectangle {
            visible: Maker.ready
            width: parent.width
            height: Math.max(Tokens.coralButton, field.implicitHeight) + Tokens.space1 * 2
            radius: Math.min(height / 2, Tokens.radiusXl)
            color: Colors.surfaceContainerHigh
            border.width: field.activeFocus ? 2 : 0
            border.color: Colors.primary
            TextEdit {
                TypingSounds {}
                id: field
                x: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                width: go.x - x - Tokens.space2
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font: Type.font("bodyMd")
                color: Colors.on.surface
                selectionColor: Colors.primaryContainer
                selectedTextColor: Colors.on.primaryContainer
                activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: hint.text
                Keys.onTabPressed: nextItemInFocusChain(true).forceActiveFocus()
                Keys.onBacktabPressed: nextItemInFocusChain(false).forceActiveFocus()
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        root.send();
                        event.accepted = true;
                    }
                }
                StyledText {
                    id: hint
                    visible: field.text === ""
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: Maker.busy ? I18n.tr("Coral is working") : Maker.version ? I18n.tr("Ask for a change")
                        : Maker.kind === "cay" ? I18n.tr("Describe a cay") : I18n.tr("Describe a widget")
                }
            }
            CoralToolButton {
                id: go
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space1
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space1
                size: Tokens.coralButton
                icon: Maker.busy ? "stop" : "arrow_upward"
                filled: true
                label: Maker.busy ? I18n.tr("Stop") : I18n.tr("Send")
                fill: Colors.primary
                color: Colors.on.primary
                enabledState: Maker.busy || field.text.trim() !== ""
                onClicked: Maker.busy ? Maker.stop() : root.send()
            }
        }

        Row {
            visible: Maker.version !== null && !Maker.busy
            anchors.right: parent.right
            spacing: Tokens.space2
            ToneButton {
                visible: Maker.canUndo
                icon: "undo"
                text: I18n.tr("Undo")
                onClicked: {
                    field.forceActiveFocus();
                    Maker.undo();
                }
            }
            ToneButton {
                visible: Maker.unsaved
                tone: "accent"
                text: I18n.tr("Save")
                onClicked: Maker.save(id => root.saved(id))
            }
        }
    }
}
