import QtQuick
import QtQuick.Effects
import Quickshell
import qs.theme
import qs.services
import qs.components
import "../../services/ical.js" as ICal

// The event dialog (SURFACES.md → Calendar; apps/Calendar): a surface-container-high
// radius-xl card with shadow-dialog over a scrim on the content, growing from what opened
// it (spatial-default). Title, All day, Starts and Ends (date and time fields), Repeat
// (Never, Every day, Every week on …, Every month, Every year, Custom: every N days, weeks
// on chosen days, months or years, until a date or for N times), Reminders (several),
// the calendar, place and notes; Delete (error), Cancel, Save. Saving or deleting a
// repeating event asks which: This event, This and later, or All events.
// A linked calendar's event opens read-only, with Copy to Personal.
//
//   dialog.edit(occurrence, fromItem)    dialog.create(start, end, allDay, fromItem)
Item {
    id: root

    anchors.fill: parent
    visible: shown.value > 0.01 || open
    z: 30

    property bool open: false
    property var occurrence: null               // null: a new event
    readonly property bool readOnly: occurrence?.readOnly ?? false
    readonly property bool repeating: occurrence?.repeating ?? false
    property rect origin: Qt.rect(width / 2, height / 2, 0, 0)
    signal closed

    // ── the fields ──
    property string title: ""
    property bool allDay: false
    property date start: new Date()
    property date end: new Date()               // all-day: the last day
    property string place: ""
    property string notes: ""
    property var alarms: []
    property string repeat: "never"             // never | daily | weekly | monthly | yearly | custom
    property bool repeatTouched: false
    property var originalRule: null
    // Custom: every `interval` `freq`, on `days` (weekly; Sunday first), ending never, until a date or after a count.
    property string freq: "WEEKLY"
    property int interval: 1
    property var days: [false, false, false, false, false, false, false]
    property string ending: "never"             // never | until | count
    property date until: new Date()
    property int count: 10
    property string asking: ""                  // "save" or "delete": which events?
    // The question sits under the fields: bring it into view.
    onAskingChanged: if (asking !== "") Qt.callLater(() => scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height))

    function _from(item) {
        if (!item)
            return Qt.rect(width / 2, height / 2, 0, 0);
        const p = item.mapToItem(root, 0, 0);
        return Qt.rect(p.x, p.y, item.width, item.height);
    }

    function create(s, e, allDayEvent, item) {
        occurrence = null;
        title = "";
        allDay = allDayEvent;
        start = s;
        end = allDayEvent ? s : e;
        place = "";
        notes = "";
        alarms = Calendar.options.reminder >= 0 ? [Calendar.options.reminder] : [];
        _setRule(null);
        _show(item);
        Qt.callLater(() => titleInput.forceActiveFocus());
    }

    function edit(o, item) {
        occurrence = o;
        title = o.title;
        allDay = o.allDay;
        start = o.start;
        end = o.allDay ? new Date(o.end.getTime() - 1) : o.end;
        place = o.location;
        notes = o.notes;
        alarms = o.alarms.slice();
        _setRule(Calendar.ruleOf(o));
        _show(item);
    }

    function _show(item) {
        origin = _from(item);
        asking = "";
        repeatMenu.close();
        reminderMenu.close();
        open = true;
        shown.restartFrom(0);
    }

    function close() {
        if (!open)
            return;
        open = false;
        asking = "";
        closed();
    }
    // Escape: a menu, the question, then the dialog.
    function back() {
        if (repeatMenu.open || reminderMenu.open) {
            repeatMenu.close();
            reminderMenu.close();
        } else if (asking !== "")
            asking = "";
        else
            close();
        return true;
    }

    // ── repeats ──
    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var dayCodes: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
    function _setRule(r) {
        originalRule = r;
        repeatTouched = false;
        freq = r?.FREQ ?? "WEEKLY";
        interval = Number(r?.INTERVAL ?? 1);
        const d = [false, false, false, false, false, false, false];
        if (r?.BYDAY) {
            for (const c of r.BYDAY.split(","))
                if (dayCodes.indexOf(c.slice(-2)) >= 0)
                    d[dayCodes.indexOf(c.slice(-2))] = true;
        } else {
            d[start.getDay()] = true;
        }
        days = d;
        ending = r?.UNTIL ? "until" : r?.COUNT ? "count" : "never";
        until = r?.UNTIL ? ICal.date(r.UNTIL) : new Date(start.getFullYear(), start.getMonth() + 1, start.getDate());
        count = Number(r?.COUNT ?? 10);
        if (!r)
            repeat = "never";
        else {
            const keys = Object.keys(r).filter(k => k !== "WKST");
            const plain = interval === 1 && !r.UNTIL && !r.COUNT;
            if (plain && keys.length === 1 && ["DAILY", "MONTHLY", "YEARLY"].includes(r.FREQ))
                repeat = r.FREQ.toLowerCase();
            else if (plain && r.FREQ === "WEEKLY" && (!r.BYDAY || r.BYDAY === dayCodes[start.getDay()]) && keys.length <= 2)
                repeat = "weekly";
            else
                repeat = "custom";
        }
    }
    function rule() {
        if (!repeatTouched && occurrence)
            return originalRule;
        switch (repeat) {
        case "never": return null;
        case "daily": return { FREQ: "DAILY" };
        case "weekly": return { FREQ: "WEEKLY", BYDAY: dayCodes[start.getDay()] };
        case "monthly": return { FREQ: "MONTHLY" };
        case "yearly": return { FREQ: "YEARLY" };
        }
        const r = { FREQ: freq };
        if (interval > 1)
            r.INTERVAL = String(interval);
        if (freq === "WEEKLY") {
            const on = dayCodes.filter((c, i) => days[i]);
            r.BYDAY = (on.length > 0 ? on : [dayCodes[start.getDay()]]).join(",");
        }
        if (ending === "until")
            r.UNTIL = ICal.stamp(new Date(until.getFullYear(), until.getMonth(), until.getDate(), 23, 59, 59), allDay);
        else if (ending === "count")
            r.COUNT = String(Math.max(1, count));
        return r;
    }
    function repeatText(kind) {
        switch (kind) {
        case "never": return I18n.tr("Never");
        case "daily": return I18n.tr("Every day");
        case "weekly": return I18n.tr("Every week on %1", dayNames[start.getDay()]);
        case "monthly": return I18n.tr("Every month");
        case "yearly": return I18n.tr("Every year");
        }
        const one = interval <= 1;
        let t = freq === "DAILY" ? (one ? I18n.tr("Every day") : I18n.tr("Every %1 days", interval))
            : freq === "WEEKLY" ? (one ? I18n.tr("Every week") : I18n.tr("Every %1 weeks", interval))
            : freq === "MONTHLY" ? (one ? I18n.tr("Every month") : I18n.tr("Every %1 months", interval))
            : (one ? I18n.tr("Every year") : I18n.tr("Every %1 years", interval));
        if (freq === "WEEKLY")
            t = I18n.tr("%1 on %2", t, dayNames.filter((n, i) => days[i]).map(n => n.slice(0, 3)).join(", "));
        if (ending === "until")
            t += " · " + I18n.tr("until %1", Qt.formatDate(until, "d MMM yyyy"));
        else if (ending === "count")
            t += " · " + I18n.trn("once", "%1 times", count);
        return t;
    }

    // ── saving ──
    function fields() {
        return { title: title, allDay: allDay, start: start, end: end, rrule: rule(), alarms: alarms, location: place, notes: notes };
    }
    function save(scope) {
        if (readOnly)
            return;
        if (!occurrence)
            Calendar.create(fields());
        else if (repeating && !scope) {
            asking = "save";
            return;
        } else
            Calendar.update(occurrence, fields(), scope ?? "all");
        close();
    }
    function remove(scope) {
        if (!occurrence || readOnly)
            return;
        if (repeating && !scope) {
            asking = "delete";
            return;
        }
        Calendar.remove(occurrence, scope ?? "all");
        close();
    }
    function answer(scope) {
        if (asking === "save")
            save(scope);
        else
            remove(scope);
    }

    function setStart(v) {
        const len = end.getTime() - start.getTime();
        start = v;
        end = new Date(v.getTime() + Math.max(0, len));
    }
    function setEnd(v) {
        end = v < start ? (allDay ? start : new Date(start.getTime() + 15 * 60000)) : v;
    }

    Shortcut {
        sequences: ["Ctrl+Return", "Ctrl+Enter"]
        enabled: root.open && !root.readOnly
        onActivated: root.save()
    }

    // ── motion ──
    Spring {
        id: grow
        spec: Motion.spatialDefault
        target: root.open ? 1 : 0
    }
    Spring {
        id: shown
        spec: Motion.effectsDefault
        target: root.open ? 1 : 0
    }

    // The scrim, over the content only.
    Rectangle {
        anchors.fill: parent
        color: Colors.scrim
        opacity: shown.value
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    Item {
        id: frame
        readonly property real fullW: Math.min(Tokens.calendarDialogWidth, root.width - Tokens.space6 * 2)
        readonly property real fullH: Math.min(column.implicitHeight + Tokens.space6 * 2, root.height - Tokens.space6 * 2)
        readonly property real fullX: (root.width - fullW) / 2
        readonly property real fullY: (root.height - fullH) / 2
        readonly property real k: grow.value
        x: root.origin.x + (fullX - root.origin.x) * k
        y: root.origin.y + (fullY - root.origin.y) * k
        width: root.origin.width + (fullW - root.origin.width) * k
        height: root.origin.height + (fullH - root.origin.height) * k
        opacity: shown.value

        Accessible.role: Accessible.Dialog
        Accessible.name: root.readOnly ? I18n.tr("Event") : root.occurrence ? I18n.tr("Edit event") : I18n.tr("New event")

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            offset.x: Colors.shadowDialog.x
            offset.y: Colors.shadowDialog.y
            blur: Colors.shadowDialog.blur
            color: Colors.shadowDialog.color
        }
        Rectangle {
            id: card
            anchors.fill: parent
            radius: Tokens.radiusXl
            color: Colors.surfaceContainerHigh
            clip: true
            MouseArea {
                anchors.fill: parent        // clicks on the card don't reach the scrim
            }

            Flickable {
                id: scroller
                x: Tokens.space6
                y: Tokens.space6
                width: frame.fullW - Tokens.space6 * 2
                height: parent.height - Tokens.space6 * 2
                contentHeight: column.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                opacity: Math.max(0, (shown.value - 0.4) / 0.6)

                Column {
                    id: column
                    width: scroller.width
                    spacing: Tokens.space3_5

                    // Title
                    Rectangle {
                        width: parent.width
                        height: Tokens.settingsButtonHeight + Tokens.space3
                        radius: Tokens.radiusMd
                        color: titleInput.activeFocus ? Colors.primaryContainer : Colors.surfaceContainerHighest
                        border.width: titleInput.activeFocus ? 2 : 0
                        border.color: Colors.primary
                        TextInput {
                            TypingSounds {}
                            id: titleInput
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.space3_5
                            anchors.rightMargin: Tokens.space3_5
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            readOnly: root.readOnly
                            font: Type.font("titleMd", undefined, QsWindow.window?.textScale ?? 1)
                            color: activeFocus ? Colors.on.primaryContainer : Colors.on.surface
                            selectionColor: Colors.primary
                            selectedTextColor: Colors.on.primary
                            text: root.title
                            onTextEdited: root.title = text
                            activeFocusOnTab: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: I18n.tr("Title")
                            Keys.onReturnPressed: root.save()
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: titleInput.text === ""
                                style: "titleMd"
                                color: Colors.on.surfaceVariant
                                text: I18n.tr("Title")
                            }
                        }
                    }

                    // All day
                    FieldRow {
                        label: I18n.tr("All day")
                        Switch {
                            anchors.verticalCenter: parent.verticalCenter
                            label: I18n.tr("All day")
                            checked: root.allDay
                            enabled: !root.readOnly
                            onToggled: {
                                root.allDay = !root.allDay;
                                if (root.allDay)
                                    root.end = new Date(root.end.getFullYear(), root.end.getMonth(), root.end.getDate());
                                else {
                                    const s = new Date(root.start);
                                    s.setHours(Math.max(8, new Date().getHours() + 1), 0, 0, 0);
                                    root.start = s;
                                    root.end = new Date(s.getTime() + Calendar.options.length * 60000);
                                }
                            }
                        }
                    }

                    FieldRow {
                        label: I18n.tr("Starts")
                        PickField {
                            mode: "date"
                            label: I18n.tr("Start date")
                            value: root.start
                            readOnly: root.readOnly
                            onPicked: v => root.setStart(v)
                        }
                        PickField {
                            visible: !root.allDay
                            mode: "time"
                            label: I18n.tr("Start time")
                            value: root.start
                            readOnly: root.readOnly
                            onPicked: v => root.setStart(v)
                        }
                    }
                    FieldRow {
                        label: I18n.tr("Ends")
                        PickField {
                            mode: "date"
                            label: I18n.tr("End date")
                            value: root.end
                            readOnly: root.readOnly
                            onPicked: v => root.setEnd(v)
                        }
                        PickField {
                            visible: !root.allDay
                            mode: "time"
                            label: I18n.tr("End time")
                            value: root.end
                            readOnly: root.readOnly
                            onPicked: v => root.setEnd(v)
                        }
                    }

                    // Repeat
                    FieldRow {
                        label: I18n.tr("Repeat")
                        ToneButton {
                            id: repeatButton
                            width: Math.min(implicitWidth, column.width - Tokens.calendarFieldLabel - Tokens.space3)
                            height: Tokens.settingsButtonHeight
                            icon: "repeat"
                            text: root.repeatText(root.repeat) + (root.readOnly ? "" : "  ▾")
                            label: I18n.tr("Repeat: %1", root.repeatText(root.repeat))
                            enabled: !root.readOnly
                            onClicked: repeatMenu.toggle()
                        }
                    }
                    // Custom repeats
                    Column {
                        visible: root.repeat === "custom" && !root.readOnly
                        // Under the fields, or the whole width when the dialog is narrow.
                        x: column.width < Tokens.calendarDialogWidth - Tokens.space6 * 3 ? 0 : Tokens.calendarFieldLabel + Tokens.space3
                        width: parent.width - x
                        spacing: Tokens.space2
                        Row {
                            spacing: Tokens.space2
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                style: "bodyLg"
                                text: I18n.tr("Every")
                            }
                            CountField {
                                value: root.interval
                                label: I18n.tr("Repeat every")
                                onPicked: v => {
                                    root.interval = v;
                                    root.repeatTouched = true;
                                }
                            }
                        }
                        SegmentedButtons {
                            width: parent.width
                            label: I18n.tr("Repeat unit")
                            options: [{ value: "DAILY", label: root.interval > 1 ? "days" : "day" }, { value: "WEEKLY", label: root.interval > 1 ? "weeks" : "week" },
                                { value: "MONTHLY", label: root.interval > 1 ? "months" : "month" }, { value: "YEARLY", label: root.interval > 1 ? "years" : "year" }]
                            current: root.freq
                            onSelected: v => {
                                root.freq = v;
                                root.repeatTouched = true;
                            }
                        }
                        Row {
                            id: dayChips
                            visible: root.freq === "WEEKLY"
                            spacing: Tokens.space1
                            readonly property real chip: Math.min(Tokens.settingsNavIcon, (parent.width - spacing * 6) / 7)
                            Repeater {
                                model: 7
                                Rectangle {
                                    id: dayChip
                                    required property int index
                                    readonly property int day: (Calendar.firstDay + index) % 7
                                    readonly property bool on: root.days[day]
                                    width: dayChips.chip
                                    height: width
                                    radius: Tokens.pill(width)
                                    color: on ? Colors.primaryContainer : Colors.surfaceContainerHighest
                                    border.width: activeFocus ? 2 : 0
                                    border.color: Colors.primary
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.CheckBox
                                    Accessible.name: root.dayNames[day]
                                    Accessible.checked: on
                                    function flip() {
                                        const d = root.days.slice();
                                        d[day] = !d[day];
                                        root.days = d;
                                        root.repeatTouched = true;
                                    }
                                    Keys.onSpacePressed: flip()
                                    Keys.onReturnPressed: flip()
                                    StyledText {
                                        anchors.centerIn: parent
                                        style: "labelLg"
                                        color: dayChip.on ? Colors.on.primaryContainer : Colors.on.surface
                                        text: root.dayNames[dayChip.day].slice(0, 1)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: dayChip.flip()
                                    }
                                }
                            }
                        }
                        SegmentedButtons {
                            width: parent.width
                            label: I18n.tr("Repeat ends")
                            options: [{ value: "never", label: I18n.tr("Forever") }, { value: "until", label: I18n.tr("Until") }, { value: "count", label: I18n.tr("Times") }]
                            current: root.ending
                            onSelected: v => {
                                root.ending = v;
                                root.repeatTouched = true;
                            }
                        }
                        PickField {
                            visible: root.ending === "until"
                            mode: "date"
                            label: I18n.tr("Repeat until")
                            value: root.until
                            onPicked: v => {
                                root.until = v;
                                root.repeatTouched = true;
                            }
                        }
                        CountField {
                            visible: root.ending === "count"
                            value: root.count
                            label: I18n.tr("Number of times")
                            onPicked: v => {
                                root.count = v;
                                root.repeatTouched = true;
                            }
                        }
                    }

                    // Reminders
                    FieldRow {
                        label: I18n.tr("Reminder")
                        visible: !root.readOnly || root.alarms.length > 0
                        Flow {
                            width: column.width - Tokens.calendarFieldLabel - Tokens.space3
                            spacing: Tokens.space2
                            Repeater {
                                model: root.alarms
                                ToneButton {
                                    required property int modelData
                                    required property int index
                                    height: Tokens.settingsButtonHeight - Tokens.space1
                                    tone: "secondary"
                                    icon: root.readOnly ? "notifications" : "close"
                                    text: Calendar.reminderText(modelData)
                                    label: root.readOnly ? Calendar.reminderText(modelData) : I18n.tr("Remove the reminder ") + Calendar.reminderText(modelData)
                                    onClicked: {
                                        if (!root.readOnly)
                                            root.alarms = root.alarms.filter((a, i) => i !== index);
                                    }
                                }
                            }
                            ToneButton {
                                id: addReminder
                                visible: !root.readOnly && root.reminderChoices.length > 0
                                height: Tokens.settingsButtonHeight - Tokens.space1
                                icon: "add"
                                text: I18n.tr("Add")
                                label: I18n.tr("Add a reminder")
                                neutralColor: Colors.surfaceContainerHighest
                                onClicked: reminderMenu.toggle()
                            }
                        }
                    }

                    // Calendar
                    FieldRow {
                        label: I18n.tr("Calendar")
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Tokens.eventDot * 2
                            height: width
                            radius: Tokens.pill(width)
                            color: Calendar.colorOf(root.occurrence?.calendar ?? "personal").fill
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            style: "bodyLg"
                            text: Calendar.calendar(root.occurrence?.calendar ?? "personal").name
                        }
                        Icon {
                            visible: root.readOnly
                            anchors.verticalCenter: parent.verticalCenter
                            name: "lock"
                            size: Tokens.iconSm
                            Accessible.role: Accessible.StaticText
                            Accessible.name: I18n.tr("Read-only")
                        }
                    }

                    // Place and notes
                    TextBox {
                        width: parent.width
                        icon: "location_on"
                        placeholder: I18n.tr("Place")
                        text: root.place
                        readOnly: root.readOnly
                        visible: !root.readOnly || root.place !== ""
                        onEdited: v => root.place = v
                    }
                    TextBox {
                        width: parent.width
                        icon: "notes"
                        placeholder: I18n.tr("Notes")
                        multiline: true
                        text: root.notes
                        readOnly: root.readOnly
                        visible: !root.readOnly || root.notes !== ""
                        onEdited: v => root.notes = v
                    }

                    // Buttons, or which events
                    Item {
                        width: parent.width
                        height: Tokens.settingsButtonHeight + Tokens.space1
                        visible: root.asking === ""
                        ToneButton {
                            visible: !!root.occurrence && !root.readOnly
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            height: Tokens.settingsButtonHeight
                            tone: "error"
                            icon: "delete"
                            text: I18n.tr("Delete")
                            onClicked: root.remove()
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            spacing: Tokens.space2
                            ToneButton {
                                height: Tokens.settingsButtonHeight
                                text: root.readOnly ? I18n.tr("Close") : I18n.tr("Cancel")
                                neutralColor: Colors.surfaceContainerHighest
                                onClicked: root.close()
                            }
                            ToneButton {
                                visible: root.readOnly
                                height: Tokens.settingsButtonHeight
                                tone: "accent"
                                icon: "content_copy"
                                text: I18n.tr("Copy to Personal")
                                onClicked: {
                                    Calendar.copyToPersonal(root.occurrence);
                                    root.close();
                                }
                            }
                            ToneButton {
                                visible: !root.readOnly
                                height: Tokens.settingsButtonHeight
                                tone: "accent"
                                text: I18n.tr("Save")
                                onClicked: root.save()
                            }
                        }
                    }
                    Column {
                        width: parent.width
                        visible: root.asking !== ""
                        spacing: Tokens.space2
                        StyledText {
                            style: "titleMd"
                            text: root.asking === "delete" ? I18n.tr("Delete which events?") : I18n.tr("Change which events?")
                            Accessible.role: Accessible.Heading
                        }
                        Flow {
                            width: parent.width
                            spacing: Tokens.space2
                            ToneButton {
                                height: Tokens.settingsButtonHeight
                                tone: root.asking === "delete" ? "error" : "primary"
                                text: I18n.tr("This event")
                                onClicked: root.answer("this")
                            }
                            ToneButton {
                                height: Tokens.settingsButtonHeight
                                tone: root.asking === "delete" ? "error" : "primary"
                                text: I18n.tr("This and later")
                                onClicked: root.answer("later")
                            }
                            ToneButton {
                                height: Tokens.settingsButtonHeight
                                tone: root.asking === "delete" ? "error" : "primary"
                                text: I18n.tr("All events")
                                onClicked: root.answer("all")
                            }
                            ToneButton {
                                height: Tokens.settingsButtonHeight
                                text: I18n.tr("Cancel")
                                neutralColor: Colors.surfaceContainerHighest
                                onClicked: root.asking = ""
                            }
                        }
                    }
                }
            }

            ChoiceMenu {
                id: repeatMenu
                anchor: repeatButton
                label: I18n.tr("Repeat")
                options: ["never", "daily", "weekly", "monthly", "yearly", "custom"].map(k => ({
                    value: k, checked: root.repeat === k, label: k === "custom" ? "Custom…" : root.repeatText(k)
                }))
                onChosen: v => {
                    root.repeat = v;
                    root.repeatTouched = true;
                    if (v === "custom" && !root.originalRule) {
                        root.freq = "WEEKLY";
                        const d = [false, false, false, false, false, false, false];
                        d[root.start.getDay()] = true;
                        root.days = d;
                    }
                }
            }
            ChoiceMenu {
                id: reminderMenu
                anchor: addReminder
                label: I18n.tr("Add a reminder")
                options: root.reminderChoices.map(m => ({ value: m, label: Calendar.reminderText(m), checked: false }))
                onChosen: v => root.alarms = root.alarms.concat([v]).sort((a, b) => a - b)
            }
        }
    }
    readonly property var reminderChoices: (allDay ? [0, 60, 1440, 2880, 10080] : [0, 5, 15, 30, 60, 1440]).filter(m => !alarms.includes(m))

    // A label and its fields, on one line.
    component FieldRow: Row {
        property string label: ""
        default property alias fields: fieldsRow.data
        width: parent?.width ?? 0
        spacing: Tokens.space3
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.calendarFieldLabel
            elide: Text.ElideRight
            style: "labelLg"
            color: Colors.on.surfaceVariant
            text: parent.label
        }
        Row {
            id: fieldsRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space2
        }
    }

    // A number field (custom repeats): type it, or Up and Down.
    component CountField: Item {
        id: countField
        property int value: 1
        property string label: ""
        signal picked(int value)
        implicitWidth: Tokens.settingsNavIcon * 2
        implicitHeight: Tokens.settingsButtonHeight
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusMd
            color: countInput.activeFocus ? Colors.primaryContainer : Colors.surfaceContainerHighest
            border.width: countInput.activeFocus ? 2 : 0
            border.color: Colors.primary
        }
        TextInput {
            TypingSounds {}
            id: countInput
            anchors.fill: parent
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
            color: activeFocus ? Colors.on.primaryContainer : Colors.on.surface
            validator: IntValidator { bottom: 1; top: 999 }
            text: countField.value
            activeFocusOnTab: true
            Accessible.role: Accessible.SpinBox
            Accessible.name: countField.label
            onActiveFocusChanged: if (activeFocus) selectAll()
            onEditingFinished: {
                const v = parseInt(text);
                if (v >= 1)
                    countField.picked(v);
                text = Qt.binding(() => countField.value);
            }
            Keys.onUpPressed: countField.picked(Math.min(999, countField.value + 1))
            Keys.onDownPressed: countField.picked(Math.max(1, countField.value - 1))
        }
    }

    // A text field with an icon (Place), or a few lines (Notes).
    component TextBox: Rectangle {
        id: box
        property string icon: ""
        property string placeholder: ""
        property string text: ""
        property bool multiline: false
        property bool readOnly: false
        signal edited(string value)
        readonly property Item input: multiline ? notesEdit : placeInput
        height: multiline ? Math.max(Tokens.settingsButtonHeight * 2, notesEdit.contentHeight + Tokens.space3 * 2) : Tokens.settingsButtonHeight
        radius: Tokens.radiusMd
        color: input.activeFocus ? Colors.surfaceContainerHighest : Colors.surfaceContainerHighest
        border.width: input.activeFocus ? 2 : 0
        border.color: Colors.primary
        Icon {
            id: boxIcon
            x: Tokens.space3_5
            y: box.multiline ? Tokens.space3 : (box.height - height) / 2
            name: box.icon
            size: Tokens.iconMd
        }
        TextInput {
            TypingSounds {}
            id: placeInput
            visible: !box.multiline
            anchors.left: boxIcon.right
            anchors.leftMargin: Tokens.space2_5
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3_5
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            readOnly: box.readOnly
            font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
            color: Colors.on.surface
            selectionColor: Colors.primary
            selectedTextColor: Colors.on.primary
            text: box.text
            onTextEdited: box.edited(text)
            activeFocusOnTab: !box.multiline
            Accessible.role: Accessible.EditableText
            Accessible.name: box.placeholder
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: placeInput.text === ""
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: box.placeholder
            }
        }
        TextEdit {
            TypingSounds {}
            id: notesEdit
            visible: box.multiline
            anchors.left: boxIcon.right
            anchors.leftMargin: Tokens.space2_5
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3_5
            y: Tokens.space3
            wrapMode: TextEdit.Wrap
            readOnly: box.readOnly
            font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
            color: Colors.on.surface
            selectionColor: Colors.primary
            selectedTextColor: Colors.on.primary
            text: box.text
            onTextChanged: if (activeFocus) box.edited(text)
            activeFocusOnTab: box.multiline
            Keys.onTabPressed: event => {
                nextItemInFocusChain(true)?.forceActiveFocus();
                event.accepted = true;
            }
            Accessible.role: Accessible.EditableText
            Accessible.name: box.placeholder
            StyledText {
                visible: notesEdit.text === ""
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: box.placeholder
            }
        }
    }
}
