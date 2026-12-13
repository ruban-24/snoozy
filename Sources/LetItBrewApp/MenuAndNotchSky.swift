import LetItBrewAppCore
import SwiftUI

/// The night sky behind the open island's header: a soft glow, the moon and two stars beside the notch.
struct NotchNightSky: View {
    static let size = CGSize(width: 560, height: 112)

    private static let glow = SkyGlow(
        center: CGPoint(x: 308, y: 16.8),
        radii: CGSize(width: 420, height: 112),
        stops: [(0x1C2570, 1, 0), (0x0E1444, 1, 0.45), (0x000000, 1, 0.9)]
    )

    private static let sparks: [SkySparkle] = [
        SkySparkle(x: 382, y: 24, radius: 4, opacity: 1),
        SkySparkle(x: 143.5, y: 17.5, radius: 3.5, opacity: 1),
    ]

    private static let points: [SkySparkle] = [
        SkySparkle(x: 96, y: 9, radius: 0.9, opacity: 0.5),
        SkySparkle(x: 168, y: 26, radius: 0.8, opacity: 0.45),
        SkySparkle(x: 436, y: 12, radius: 1, opacity: 0.55),
        SkySparkle(x: 470, y: 27, radius: 0.8, opacity: 0.45),
    ]

    private static let crescent = Path(ellipseIn: CGRect(x: 400.8, y: 8.2, width: 16.5, height: 16.5))
        .subtracting(Path(ellipseIn: CGRect(x: 405.2, y: 6.8, width: 14, height: 14)))

    var body: some View {
        SnoozyStaticArt(id: "notch-night-sky-compact") { context, _ in
            Self.glow.draw(in: context)
            for spark in Self.sparks { spark.drawStar(in: context, color: SnoozyColors.moon) }
            for point in Self.points { point.drawPoint(in: context, color: .white) }
            context.fill(Self.crescent, with: .color(SnoozyColors.moon))
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }
}

private struct SkyGlow {
    let center: CGPoint
    let radii: CGSize
    let stops: [(hex: UInt32, opacity: Double, location: CGFloat)]

    func draw(in context: GraphicsContext) {
        var glow = context
        glow.translateBy(x: center.x, y: center.y)
        glow.scaleBy(x: radii.width / radii.height, y: 1)
        let radius = radii.height
        glow.fill(
            Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(
                Gradient(stops: stops.map {
                    .init(color: Color(skyHex: $0.hex).opacity($0.opacity), location: $0.location)
                }),
                center: .zero,
                startRadius: 0,
                endRadius: radius
            )
        )
    }
}

private struct SkySparkle {
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let opacity: Double

    private static let star = Path { path in
        path.move(to: CGPoint(x: 0, y: -1))
        path.addCurve(
            to: CGPoint(x: 0.8, y: 0),
            control1: CGPoint(x: 0.095, y: -0.28),
            control2: CGPoint(x: 0.22, y: -0.13)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 1),
            control1: CGPoint(x: 0.22, y: 0.13),
            control2: CGPoint(x: 0.095, y: 0.28)
        )
        path.addCurve(
            to: CGPoint(x: -0.8, y: 0),
            control1: CGPoint(x: -0.095, y: 0.28),
            control2: CGPoint(x: -0.22, y: 0.13)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: -1),
            control1: CGPoint(x: -0.22, y: -0.13),
            control2: CGPoint(x: -0.095, y: -0.28)
        )
        path.closeSubpath()
    }

    func drawStar(in context: GraphicsContext, color: Color) {
        let placed = Self.star.applying(
            CGAffineTransform(translationX: x, y: y).scaledBy(x: radius, y: radius)
        )
        context.fill(placed, with: .color(color.opacity(opacity)))
    }

    func drawPoint(in context: GraphicsContext, color: Color) {
        let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color.opacity(opacity)))
    }
}

private extension Color {
    init(skyHex hex: UInt32) {
        let channels = SnoozyHex.channels(Int(hex))
        self.init(.sRGB, red: channels.red, green: channels.green, blue: channels.blue)
    }
}
