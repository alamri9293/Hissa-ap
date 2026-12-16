import SwiftUI

/// Plays on every launch: a glowing voice line draws itself across the black screen,
/// sheds particles, then gathers into a time-of-day greeting with the user's name.
/// The greeting then flies into the home header through matchedGeometryEffect.
struct CinematicSplashView: View {
    let name: String
    let namespace: Namespace.ID
    let onFinish: () -> Void

    @State private var startDate = Date()
    @State private var showGreeting = false
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var drawDuration: Double { reduceMotion ? 0.6 : 1.5 }
    private let collapseDuration: Double = 0.75

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TimelineView(.animation) { timeline in
                let elapsed = timeline.date.timeIntervalSince(startDate)
                let draw = SplashMath.easeInOut(elapsed / drawDuration)
                let collapse = SplashMath.easeInOut((elapsed - drawDuration) / collapseDuration)
                let phase = elapsed * 2.4

                ZStack {
                    waveLayer(draw: draw, collapse: collapse, phase: phase)
                    SplashParticles(
                        elapsed: elapsed,
                        drawDuration: drawDuration,
                        draw: draw,
                        collapse: collapse,
                        collapseStart: drawDuration
                    )
                }
                .frame(height: 230)
                .padding(.horizontal, 26)
                .environment(\.layoutDirection, .leftToRight)
                .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1, y: 1)
            }
            .allowsHitTesting(false)

            if showGreeting {
                VStack(spacing: 12) {
                    Text(Greeting.line(name: name))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.signatureGradient)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .shadow(color: Theme.electricViolet.opacity(0.85), radius: 16)
                        .shadow(color: Theme.cyan.opacity(0.4), radius: 30)
                        .matchedGeometryEffect(id: "greeting", in: namespace)
                    Text(Greeting.subtitle())
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .transition(.opacity)
                }
                .padding(.horizontal, 30)
                .transition(
                    .asymmetric(
                        insertion: .scale(scale: 0.86).combined(with: .opacity),
                        removal: .opacity
                    )
                )
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // Let impatient users skip straight in.
            guard showGreeting else { return }
            onFinish()
        }
        .task {
            await runSequence()
        }
    }

    @ViewBuilder
    private func waveLayer(draw: Double, collapse: Double, phase: Double) -> some View {
        let shape = SignatureWave(phase: phase, amplitude: 1 - collapse)
        let gradient = LinearGradient(colors: Theme.signatureColors, startPoint: .leading, endPoint: .trailing)
        ZStack {
            shape
                .trim(from: 0, to: draw)
                .stroke(gradient, style: StrokeStyle(lineWidth: 16, lineCap: .round, lineJoin: .round))
                .blur(radius: 24)
                .opacity(0.55)
            shape
                .trim(from: 0, to: draw)
                .stroke(gradient, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                .blur(radius: 6)
                .opacity(0.9)
            shape
                .trim(from: 0, to: draw)
                .stroke(
                    LinearGradient(colors: [Color.white, Theme.cyan.opacity(0.95), Color.white], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                )
        }
        .opacity(1 - collapse * 0.9)
        .scaleEffect(x: 1 - collapse * 0.45, y: 1 - collapse * 0.2)
    }

    private func runSequence() async {
        startDate = Date()
        Haptics.impact(.soft, intensity: 0.55)
        try? await Task.sleep(for: .seconds(drawDuration * 0.6))
        Haptics.impact(.light, intensity: 0.45)
        try? await Task.sleep(for: .seconds(drawDuration * 0.4 + 0.2))
        withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) {
            showGreeting = true
        }
        Haptics.impact(.medium, intensity: 0.9)
        try? await Task.sleep(for: .seconds(reduceMotion ? 0.9 : 1.6))
        onFinish()
    }
}

/// Particles shed by the head of the line while it draws, then pulled toward the center
/// where the greeting forms.
private struct SplashParticles: View {
    let elapsed: Double
    let drawDuration: Double
    let draw: Double
    let collapse: Double
    let collapseStart: Double

    var body: some View {
        Canvas { context, size in
            context.blendMode = .plusLighter
            let colors = Theme.signatureColors
            let width = Double(size.width)
            let midY = Double(size.height) / 2
            let height = Double(size.height) * 0.42

            // Sparks shed along the line while it is drawn.
            let sparkCount = 120
            for index in 0..<sparkCount {
                let birth = Double(index) / Double(sparkCount) * drawDuration
                let age = elapsed - birth
                let life = 0.9 + SplashMath.random(index, 3) * 0.9
                guard age > 0, age < life else { continue }
                let relative = SplashMath.easeInOut(birth / drawDuration)
                let baseX = relative * width
                let baseY = midY + SignatureWave.normalizedY(relative: relative, phase: birth * 2.4, amplitude: 1) * height
                let angle = SplashMath.random(index, 1) * 2 * Double.pi
                let speed = 16 + SplashMath.random(index, 2) * 48
                let progress = age / life
                let x = baseX + cos(angle) * speed * age
                let y = baseY + sin(angle) * speed * age - 18 * age
                let alpha = (1 - progress) * (1 - collapse * 0.7)
                let radius = 0.7 + SplashMath.random(index, 4) * 1.9
                let color = colors[index % colors.count]
                context.fill(
                    Path(ellipseIn: CGRect(x: x - radius * 4, y: y - radius * 4, width: radius * 8, height: radius * 8)),
                    with: .color(color.opacity(alpha * 0.2))
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(Color.white.opacity(alpha * 0.9))
                )
            }

            // Glowing head of the line.
            if draw > 0, draw < 1 {
                let x = draw * width
                let y = midY + SignatureWave.normalizedY(relative: draw, phase: elapsed * 2.4, amplitude: 1) * height
                context.fill(
                    Path(ellipseIn: CGRect(x: x - 22, y: y - 22, width: 44, height: 44)),
                    with: .radialGradient(
                        Gradient(colors: [Color.white.opacity(0.95), Theme.cyan.opacity(0.5), .clear]),
                        center: CGPoint(x: x, y: y),
                        startRadius: 0,
                        endRadius: 22
                    )
                )
            }

            // Particles gathering into the greeting.
            if collapse > 0 {
                let gatherCount = 70
                let centerX = width / 2
                for index in 0..<gatherCount {
                    let relative = SplashMath.random(index, 7)
                    let startX = relative * width
                    let startY = midY + SignatureWave.normalizedY(relative: relative, phase: collapseStart * 2.4, amplitude: 1) * height
                    let delay = SplashMath.random(index, 8) * 0.3
                    let t = min(1, max(0, (collapse - delay) / (1 - delay)))
                    let eased = SplashMath.easeIn(t)
                    let targetX = centerX + (SplashMath.random(index, 9) - 0.5) * width * 0.5
                    let targetY = midY + (SplashMath.random(index, 10) - 0.5) * 24
                    let x = startX + (targetX - startX) * eased
                    let y = startY + (targetY - startY) * eased
                    let alpha = sin(t * Double.pi)
                    let radius = 1.0 + SplashMath.random(index, 11) * 1.6
                    let color = colors[index % colors.count]
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius * 3, y: y - radius * 3, width: radius * 6, height: radius * 6)),
                        with: .color(color.opacity(alpha * 0.35))
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(Color.white.opacity(alpha))
                    )
                }
            }
        }
    }
}
