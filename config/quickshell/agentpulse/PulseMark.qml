import QtQuick
import qs.core

// The provider's mark, drawn so it needs no special font glyph or image.
// claude: a radiating spark.
// codex:  a scalloped cloud with a ">_" prompt; with brand set, it is filled
//         with the Codex blue-to-violet gradient, otherwise with tint.
Canvas {
    id: root

    property string kind: "claude"
    property color tint: "#d97757"
    property bool brand: false
    property color promptColor: brand ? "#ffffff" : Theme.popupBackground
    property real size: 16

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    onTintChanged: requestPaint()
    onKindChanged: requestPaint()
    onBrandChanged: requestPaint()
    onPromptColorChanged: requestPaint()
    onSizeChanged: requestPaint()
    Component.onCompleted: requestPaint()

    function cloud(ctx, cx, cy, r) {
        // Eight bumps around a core: the Codex cloud outline.
        ctx.beginPath();
        ctx.arc(cx, cy, r * 0.62, 0, Math.PI * 2);
        for (let i = 0; i < 8; i++) {
            const a = i * Math.PI / 4 + Math.PI / 8;
            const bx = cx + Math.cos(a) * r * 0.69;
            const by = cy + Math.sin(a) * r * 0.69;
            ctx.moveTo(bx + r * 0.31, by);
            ctx.arc(bx, by, r * 0.31, 0, Math.PI * 2);
        }
        ctx.fill();
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const cx = width / 2;
        const cy = height / 2;
        const r = Math.min(width, height) / 2;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        if (root.kind === "codex") {
            if (root.brand) {
                const g = ctx.createLinearGradient(0, 0, width, height);
                g.addColorStop(0, "#7fc4ff");
                g.addColorStop(0.5, "#5b7cff");
                g.addColorStop(1, "#6a4cf5");
                ctx.fillStyle = g;
            } else {
                ctx.fillStyle = root.tint;
            }
            cloud(ctx, cx, cy, r * 0.98);
            // The ">_" prompt.
            ctx.strokeStyle = root.promptColor;
            ctx.lineWidth = Math.max(1.1, r * 0.15);
            ctx.beginPath();
            ctx.moveTo(cx - r * 0.42, cy - r * 0.26);
            ctx.lineTo(cx - r * 0.14, cy);
            ctx.lineTo(cx - r * 0.42, cy + r * 0.26);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(cx + r * 0.02, cy + r * 0.3);
            ctx.lineTo(cx + r * 0.42, cy + r * 0.3);
            ctx.stroke();
            return;
        }
        // Twelve rays of two lengths, slightly uneven like a hand-cut spark.
        ctx.strokeStyle = root.tint;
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
