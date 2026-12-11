import QtQuick
import QtQuick.Shapes
import qs.theme

// A history graph (Task Manager → Performance): the readings as a line over a soft fill,
// newest at the right, on a track with quarter lines. Values are 0..1 unless `maximum` is
// set (then they're divided by it; 0 scales to the largest reading). `second` draws a
// second series (network send, disk write) as a dashed line in `secondColor`.
//
//   LineGraph { values: TaskManager.history.cpu; slots: TaskManager.historyLength }
Item {
    id: root

    property var values: []
    property var second: []
    property int slots: values.length
    property real maximum: 1
    property color color: Colors.primary
    property color secondColor: Colors.tertiary
    property color trackColor: Colors.surfaceContainerHighest
    property bool grid: true
    property real lineWidth: 2
    property real radius: Tokens.radiusMd

    readonly property real _max: maximum > 0 ? maximum : Math.max(1, ...values, ...second)

    function _points(v) {
        const n = v.length, w = width, h = height - lineWidth;
        if (n < 2)
            return [Qt.point(0, height - lineWidth / 2), Qt.point(w, height - lineWidth / 2)];
        const step = w / Math.max(1, slots - 1), x0 = w - (n - 1) * step;
        return v.map((y, i) => Qt.point(x0 + i * step, lineWidth / 2 + h * (1 - Math.max(0, Math.min(1, y / _max)))));
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.alpha(root.trackColor, Tokens.widgetTrackOpacity)
        visible: root.grid
    }
    Repeater {
        model: root.grid ? 3 : 0
        Rectangle {
            required property int index
            y: Math.round(root.height * (index + 1) / 4)
            width: root.width
            height: 1
            color: Qt.alpha(Colors.outlineVariant, Tokens.widgetTrackOpacity)
        }
    }

    Shape {
        id: shape
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        readonly property var pts: root._points(root.values)
        ShapePath {
            strokeColor: "transparent"
            fillColor: Qt.alpha(root.color, Tokens.widgetTrackOpacity)
            PathPolyline {
                path: {
                    const p = shape.pts;
                    return p.length ? [Qt.point(p[0].x, root.height)].concat(p, [Qt.point(p[p.length - 1].x, root.height)]) : [];
                }
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.lineWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: shape.pts
            }
        }
        ShapePath {
            strokeColor: root.second.length > 0 ? root.secondColor : "transparent"
            strokeWidth: root.lineWidth
            strokeStyle: ShapePath.DashLine
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: root.second.length > 0 ? root._points(root.second) : []
            }
        }
    }
}
