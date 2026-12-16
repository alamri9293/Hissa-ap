import SwiftUI

/// Live audio visualizer: a glowing orb that breathes with the lecturer's voice,
/// surrounded by a rotating ring of bars built from the recent meter history.
struct LiveVisualizer: View {
    let level: Float
    let levels: [Float]
    let isActive: Bool
    let tint: Color

    @State private var smoother = LevelSmoother()

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let smoothed = smoother.step(target: isActive ? Double(level) : 0, at: time)
            let bars = levels.map { Double($0) }
            let active = isActive
            let color = tint
            Canvas { context, size in
                VisualizerRenderer.draw(in: &context, size: size, time: time, level: smoothed, bars: bars, active: active, tint: color)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Exponential smoothing so the orb moves fluidly at 120 Hz while the meter updates at 30 Hz.
final class LevelSmoother {
    private var value: Double = 0
    private var lastTime: Double?

    func step(target: Double, at time: Double) -> Double {
        let delta = lastTime.map { min(0.1, max(0, time - $0)) } ?? (1.0 / 60.0)
        lastTime = time
        let factor = 1 - exp(-delta * 12)
        value += (target - value) * factor
        return value
    }
}

enum VisualizerRenderer {
    static func draw(
        in context: inout GraphicsContext,
        size: CGSize,
        time: Double,
        level: Double,
        bars: [Double],
        active: Bool,
        tint: Color
    ) {
        let width = Double(size.width)
        let height = Double(size.height)
        let centerX = width / 2
        let centerY = height / 2
        let center = CGPoint(x: centerX, y: centerY)
        let base = min(width, height) * 0.2
        let breathe = 1 + 0.035 * sin(time * 1.7)
        let orbRadius = base * (breathe + level * 0.6)

        // Expanding ripples.
        for index in 0..<4 {
            let progress = (time * (active ? 0.45 : 0.18) + Double(index) / 4).truncatingRemainder(dividingBy: 1)
            let radius = orbRadius + progress * base * (1.2 + level * 1.4)
            let alpha = (1 - progress) * (active ? 0.38 : 0.12) * (0.35 + level)
            context.stroke(
                Path(ellipseIn: circleRect(centerX, centerY, radius)),
                with: .color(tint.opacity(alpha)),
                lineWidth: 1.3
            )
        }

        // Halo, shifting toward amber when the voice gets loud.
        let haloRadius = orbRadius * (2.3 + level * 0.8)
        let warm = min(1, max(0, (level - 0.45) * 2))
        context.fill(
            Path(ellipseIn: circleRect(centerX, centerY, haloRadius)),
            with: .radialGradient(
                Gradient(colors: [
                    tint.opacity(0.32 + level * 0.3),
                    Theme.amber.opacity(0.18 * warm),
                    Theme.cyan.opacity(0.10),
                    Color.clear
                ]),
                center: center,
                startRadius: 0,
                endRadius: haloRadius
            )
        )

        // Rotating ring of bars from the meter history.
        let count = bars.count
        if count > 0 {
            let colors = Theme.signatureColors
            var barContext = context
            barContext.blendMode = .plusLighter
            for index in 0..<count {
                let value = bars[index]
                let angle = Double(index) / Double(count) * 2 * Double.pi + time * 0.22 - Double.pi / 2
                let inner = orbRadius + 12
                let length = 5 + value * base * (active ? 1.35 : 0.3)
                let start = CGPoint(x: centerX + cos(angle) * inner, y: centerY + sin(angle) * inner)
                let end = CGPoint(x: centerX + cos(angle) * (inner + length), y: centerY + sin(angle) * (inner + length))
                var path = Path()
                path.move(to: start)
                path.addLine(to: end)
                let color = colors[min(colors.count - 1, index * colors.count / count)]
                barContext.stroke(
                    path,
                    with: .color(color.opacity(0.3 + value * 0.7)),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
            }
        }

        // The orb itself.
        let highlight = CGPoint(x: centerX - orbRadius * 0.3, y: centerY - orbRadius * 0.35)
        context.fill(
            Path(ellipseIn: circleRect(centerX, centerY, orbRadius)),
            with: .radialGradient(
                Gradient(colors: [Color.white.opacity(0.95), tint, Theme.violet.opacity(0.95)]),
                center: highlight,
                startRadius: 0,
                endRadius: orbRadius * 1.5
            )
        )
        context.stroke(
            Path(ellipseIn: circleRect(centerX, centerY, orbRadius)),
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.75), Color.clear, Theme.amber.opacity(0.6)]),
                startPoint: CGPoint(x: centerX - orbRadius, y: centerY - orbRadius),
                endPoint: CGPoint(x: centerX + orbRadius, y: centerY + orbRadius)
            ),
            lineWidth: 1.5
        )

        // A soft inner wave line across the orb.
        var wave = Path()
        let steps = 48
        for step in 0...steps {
            let relative = Double(step) / Double(steps)
            let x = centerX - orbRadius * 0.7 + relative * orbRadius * 1.4
            let envelope = sin(relative * Double.pi)
            let y = centerY + sin(relative * Double.pi * 4 + time * 6) * envelope * orbRadius * (0.08 + level * 0.3)
            if step == 0 {
                wave.move(to: CGPoint(x: x, y: y))
            } else {
                wave.addLine(to: CGPoint(x: x, y: y))
            }
        }
        context.stroke(wave, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private static func circleRect(_ x: Double, _ y: Double, _ radius: Double) -> CGRect {
        CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
    }
}
