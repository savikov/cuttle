import SwiftUI

struct ConversionArrows: Shape {
    func path(in rect: CGRect) -> Path {
        var arrow = Path()
        arrow.move(to: CGPoint(x: 15, y: 21))
        arrow.addCurve(to: CGPoint(x: 43, y: 14),
                       control1: CGPoint(x: 21, y: 11), control2: CGPoint(x: 33, y: 8))
        arrow.addCurve(to: CGPoint(x: 53, y: 30),
                       control1: CGPoint(x: 49, y: 18), control2: CGPoint(x: 52, y: 24))
        arrow.move(to: CGPoint(x: 45, y: 25))
        arrow.addQuadCurve(to: CGPoint(x: 53, y: 31), control: CGPoint(x: 50, y: 26))
        arrow.addQuadCurve(to: CGPoint(x: 58, y: 22), control: CGPoint(x: 54, y: 26))

        var tracks = arrow
        tracks.addPath(arrow, transform: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 64, ty: 64))
        let outline = tracks.strokedPath(StrokeStyle(lineWidth: 5.2, lineCap: .round, lineJoin: .round))
        let scale = min(rect.width, rect.height) / 64
        return outline.applying(
            CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: rect.midX - 32 * scale,
                                                 y: rect.midY - 32 * scale))
        )
    }
}

struct CuttleMark: View {
    var size: CGFloat = 29

    var body: some View {
        ConversionArrows()
            .fill()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
