import QtQuick

// The provider's mark, drawn so it needs no special font glyph.
// claude: a radiating spark. codex: an interlaced blossom.
Canvas {
    id: root

    property string kind: "claude"
    property color tint: "#d97757"
    property real size: 16

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    onTintChanged: requestPaint()
    onKindChanged: requestPaint()
    onSizeChanged: requestPaint()
    Component.onCompleted: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const cx = width / 2;
        const cy = height / 2;
        const r = Math.min(width, height) / 2;
        ctx.strokeStyle = root.tint;
        ctx.fillStyle = root.tint;
        ctx.lineCap = "round";
        if (root.kind === "codex") {
            ctx.lineWidth = Math.max(1.2, r * 0.17);
            for (let i = 0; i < 3; i++) {
                ctx.save();
                ctx.translate(cx, cy);
                ctx.rotate(i * Math.PI / 3);
                ctx.beginPath();
                ctx.ellipse(-r * 0.36, -r * 0.82, r * 0.72, r * 1.64);
                ctx.stroke();
                ctx.restore();
            }
            return;
        }
        // Twelve rays of two lengths, slightly uneven like a hand-cut spark.
        ctx.lineWidth = Math.max(1.3, r * 0.2);
        const lengths = [0.98, 0.72, 0.9, 0.66, 0.96, 0.74, 0.88, 0.7, 0.98, 0.68, 0.92, 0.76];
        for (let i = 0; i < 12; i++) {
            const a = i * Math.PI / 6 + 0.12;
            const inner = r * 0.16;
            const outer = r * lengths[i] - ctx.lineWidth / 2;
            ctx.beginPath();
            ctx.moveTo(cx + Math.cos(a) * inner, cy + Math.sin(a) * inner);
            ctx.lineTo(cx + Math.cos(a) * outer, cy + Math.sin(a) * outer);
            ctx.stroke();
        }
    }
}
