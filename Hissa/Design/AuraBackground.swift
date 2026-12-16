import SwiftUI

/// Deep #07070B background with slowly drifting violet, cyan and amber auras.
struct AuraBackground: View {
    var intensity: Double = 1
    var tint: Color?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                AuraRenderer.draw(in: &context, size: size, time: time, intensity: intensity, tint: tint)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum AuraRenderer {
    private struct Blob {
        let color: Color
        let speed: Double
        let phase: Double
        let radius: Double
        let anchorX: Double
        let anchorY: Double
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double, intensity: Double, tint: Color?) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.background))

        let blobs: [Blob] = [
            Blob(color: tint ?? Theme.electricViolet, speed: 0.11, phase: 0.0, radius: 0.62, anchorX: 0.25, anchorY: 0.18),
            Blob(color: Theme.cyan, speed: 0.08, phase: 2.1, radius: 0.52, anchorX: 0.85, anchorY: 0.45),
            Blob(color: Theme.amber, speed: 0.06, phase: 4.2, radius: 0.42, anchorX: 0.3, anchorY: 0.85),
            Blob(color: Theme.violet, speed: 0.05, phase: 1.3, radius: 0.5, anchorX: 0.7, anchorY: 0.95)
        ]

        let width = Double(size.width)
        let height = Double(size.height)
        let longest = max(width, height)
        for (index, blob) in blobs.enumerated() {
            let wobbleX = 0.22 * cos(time * blob.speed + blob.phase)
            let wobbleY = 0.16 * sin(time * blob.speed * 1.3 + blob.phase + Double(index))
            let center = CGPoint(
                x: width * (blob.anchorX + wobbleX),
                y: height * (blob.anchorY + wobbleY)
            )
            let pulse = 1 + 0.08 * sin(time * 0.4 + blob.phase)
            let radius = longest * blob.radius * pulse
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            let alpha = (index == 2 ? 0.16 : 0.26) * intensity
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(
                    Gradient(colors: [blob.color.opacity(alpha), blob.color.opacity(alpha * 0.35), blob.color.opacity(0)]),
                    center: center,
                    startRadius: 0,
                    endRadius: radius
                )
            )
        }

        // Soft vignette to keep edges OLED-black.
        let center = CGPoint(x: width / 2, y: height / 2)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [Color.clear, Color.black.opacity(0.55)]),
                center: center,
                startRadius: longest * 0.35,
                endRadius: longest * 0.85
            )
        )
    }
}
