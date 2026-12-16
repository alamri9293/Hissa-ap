import SwiftUI

enum SplashMath {
    static func easeInOut(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    static func easeIn(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * x
    }

    static func easeOut(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return 1 - pow(1 - x, 3)
    }

    /// Deterministic pseudo-random value in 0...1.
    static func random(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43_758.5453
        return value - floor(value)
    }
}

/// The glowing "voice" line drawn by the splash screen.
struct SignatureWave: Shape {
    var phase: Double
    var amplitude: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(phase, amplitude) }
        set {
            phase = newValue.first
            amplitude = newValue.second
        }
    }

    /// Vertical offset in -1...1 for a relative x position in 0...1.
    static func normalizedY(relative x: Double, phase: Double, amplitude: Double) -> Double {
        let envelope = pow(sin(x * .pi), 1.4)
        let voice = sin(x * .pi * 6 + phase) * 0.55
            + sin(x * .pi * 13 + phase * 1.7) * 0.28
            + sin(x * .pi * 23 - phase * 0.8) * 0.17
        return envelope * voice * amplitude
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let steps = 260
        for step in 0...steps {
            let relative = Double(step) / Double(steps)
            let x = rect.minX + rect.width * relative
            let y = rect.midY + Self.normalizedY(relative: relative, phase: phase, amplitude: amplitude) * rect.height * 0.42
            if step == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}
