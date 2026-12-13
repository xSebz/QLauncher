// Equivale a los "inset 0 ±1px 0 color" de CSS: media luna de 1px arriba y abajo
// que sigue las esquinas redondeadas. Se dibuja UNA vez en chico y la GPU la
// estira (BorderImage): cambiar de tamaño no repinta nada en la CPU.
import QtQuick

Item {
    id: shine
    property real radius: 0
    property color shineTop: "transparent"
    property color shineBottom: "transparent"
    readonly property int edge: Math.ceil(radius) + 1

    Canvas {
        width: shine.edge * 2 + 2; height: width
        opacity: 0
        onPaint: {
            const ctx = getContext("2d");
            const r = shine.radius;
            ctx.reset();
            ctx.beginPath();
            ctx.roundedRect(0, 0, width, height, r, r);
            ctx.clip();
            ctx.fillRule = Qt.OddEvenFill;
            for (const [color, dy] of [[shine.shineTop, 1], [shine.shineBottom, -1]]) {
                ctx.beginPath();
                ctx.rect(-2, -2, width + 4, height + 4);
                ctx.roundedRect(0, dy, width, height, r, r);
                ctx.fillStyle = color;
                ctx.fill();
            }
        }
        property bool done: false
        onPainted: if (!done) { done = true; img.source = toDataURL(); }
    }
    BorderImage {
        id: img
        anchors.fill: parent
        border { left: shine.edge; right: shine.edge; top: shine.edge; bottom: shine.edge }
    }
}
