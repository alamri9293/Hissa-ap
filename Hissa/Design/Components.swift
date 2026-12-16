import SwiftUI

// MARK: - Glass card

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 24
    var glow: Color = Theme.electricViolet
    var glowStrength: Double = 1

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay {
                        shape.fill(
                            LinearGradient(
                                colors: [glow.opacity(0.14 * glowStrength), Color.white.opacity(0.02), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            glow.opacity(0.45 * glowStrength),
                            Color.white.opacity(0.04),
                            glow.opacity(0.28 * glowStrength)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .shadow(color: glow.opacity(0.20 * glowStrength), radius: 22, x: 0, y: 12)
            .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 4)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, glow: Color = Theme.electricViolet, strength: Double = 1) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, glow: glow, glowStrength: strength))
    }

    /// Staggered entrance used by lists and AI cards.
    func staggeredAppear(index: Int, isVisible: Bool) -> some View {
        modifier(StaggeredAppear(index: index, isVisible: isVisible))
    }
}

struct StaggeredAppear: ViewModifier {
    let index: Int
    let isVisible: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 26)
            .blur(radius: isVisible ? 0 : 8)
            .animation(.spring(response: 0.7, dampingFraction: 0.82).delay(Double(min(index, 12)) * 0.06), value: isVisible)
    }
}

// MARK: - Button styles

struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? 0.05 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

/// A glowing gradient capsule used for primary actions.
struct GlowCapsuleButton: View {
    let title: String
    let systemImage: String
    var colors: [Color] = Theme.signatureColors
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button {
            guard isEnabled else { return }
            Haptics.impact(.medium)
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .bold))
                Text(title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 24)
            .frame(height: 56)
            .frame(maxWidth: .infinity)
            .background {
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .opacity(isEnabled ? 1 : 0.35)
            }
            .overlay {
                Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: (colors.first ?? Theme.electricViolet).opacity(isEnabled ? 0.55 : 0), radius: 18, x: 0, y: 8)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!isEnabled)
    }
}

/// Round glass icon button.
struct CircleIconButton: View {
    let systemName: String
    var size: CGFloat = 44
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.impact(.light)
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle().strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.4), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                }
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
    }
}

/// Small rounded badge with a gradient icon.
struct GlowIcon: View {
    let systemName: String
    let colors: [Color]
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: (colors.first ?? .white).opacity(0.55), radius: 10, x: 0, y: 4)
            Image(systemName: systemName)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

struct StatPill: View {
    let systemName: String
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(cornerRadius: 20, glow: tint, strength: 0.7)
    }
}

/// Floating glass toast.
struct ToastView: View {
    let text: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(Theme.amber)
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.amber.opacity(0.4), lineWidth: 1) }
        .shadow(color: Theme.amber.opacity(0.3), radius: 14)
    }
}

// MARK: - Formatting

enum TimeFormat {
    /// 05:07 or 1:05:07 (always Western digits so timestamps line up).
    static func clock(_ time: TimeInterval, alwaysHours: Bool = false) -> String {
        let total = Int(max(0, time.isFinite ? time : 0).rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 || alwaysHours {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// Short human duration, e.g. "1h 20m" / "١س ٢٠د".
    static func duration(_ time: TimeInterval) -> String {
        let total = Int(max(0, time))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return LF("duration.hm", hours, minutes)
        }
        if minutes > 0 {
            return LF("duration.m", minutes)
        }
        return LF("duration.s", total % 60)
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
}

enum Greeting {
    static func line(name: String, date: Date = .now) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let key: String
        switch hour {
        case 5..<12: key = "greeting.morning"
        case 12..<17: key = "greeting.noon"
        case 17..<23: key = "greeting.evening"
        default: key = "greeting.night"
        }
        return LF(key, name)
    }

    static func subtitle(date: Date = .now) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12: return L("greeting.subtitle.morning")
        case 12..<17: return L("greeting.subtitle.noon")
        case 17..<23: return L("greeting.subtitle.evening")
        default: return L("greeting.subtitle.night")
        }
    }
}
