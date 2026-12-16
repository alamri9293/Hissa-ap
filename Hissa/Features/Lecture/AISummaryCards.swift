import SwiftUI

/// Renders the Gemini result as a stack of glass cards.
struct AISummaryCards: View {
    let summary: AISummary
    let photos: [ScrubberPhoto]
    let model: String?
    let date: Date?
    let tint: Color
    let isVisible: Bool
    let onPlay: (TimeInterval) -> Void
    let onOpenPhoto: (Int) -> Void
    let onRegenerate: () -> Void

    @State private var expandedEssence = false

    var body: some View {
        VStack(spacing: 14) {
            essenceCard
                .staggeredAppear(index: 0, isVisible: isVisible)

            if !summary.examHints.isEmpty {
                examCard
                    .staggeredAppear(index: 1, isVisible: isVisible)
            }

            if !summary.assignments.isEmpty {
                assignmentsCard
                    .staggeredAppear(index: 2, isVisible: isVisible)
            }

            ForEach(Array(summary.photoInsights.enumerated()), id: \.offset) { offset, insight in
                PhotoInsightCard(
                    insight: insight,
                    photo: photo(number: insight.photoNumber),
                    onPlay: onPlay,
                    onOpenPhoto: onOpenPhoto
                )
                .staggeredAppear(index: 3 + offset, isVisible: isVisible)
            }

            footer
                .staggeredAppear(index: 4 + summary.photoInsights.count, isVisible: isVisible)
        }
    }

    private func photo(number: Int) -> ScrubberPhoto? {
        let index = number - 1
        guard photos.indices.contains(index) else { return nil }
        return photos[index]
    }

    // MARK: - Cards

    private var essenceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardHeader(title: L("ai.card.essence"), systemImage: "sparkles", colors: [Theme.electricViolet, Theme.cyan])

            Text(summary.essence)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if !summary.keyPoints.isEmpty {
                let points = expandedEssence ? summary.keyPoints : Array(summary.keyPoints.prefix(4))
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle()
                                .fill(Theme.cyan)
                                .frame(width: 6, height: 6)
                                .shadow(color: Theme.cyan, radius: 4)
                                .alignmentGuide(.firstTextBaseline) { dimensions in dimensions[.bottom] }
                            Text(point)
                                .font(.system(size: 15, weight: .regular, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)

                if summary.keyPoints.count > 4 {
                    Button {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                            expandedEssence.toggle()
                        }
                    } label: {
                        Label(
                            expandedEssence ? L("ai.show_less") : LF("ai.show_more", summary.keyPoints.count - 4),
                            systemImage: expandedEssence ? "chevron.up" : "chevron.down"
                        )
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.cyan)
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(cornerRadius: 26, glow: Theme.electricViolet, strength: 1.2)
    }

    private var examCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardHeader(title: L("ai.card.exam"), systemImage: "exclamationmark.triangle.fill", colors: [Theme.amber, Theme.rose])

            ForEach(Array(summary.examHints.enumerated()), id: \.offset) { _, hint in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.amber)
                        .padding(.top, 3)
                    Text(hint.text)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let seconds = hint.timestampSeconds {
                        TimestampButton(time: seconds, tint: Theme.amber) {
                            onPlay(max(0, seconds - 5))
                        }
                    }
                }
                .padding(12)
                .background(Theme.amber.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(cornerRadius: 26, glow: Theme.amber, strength: 1.1)
    }

    private var assignmentsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardHeader(title: L("ai.card.assignments"), systemImage: "checklist", colors: [Theme.mint, Theme.cyan])

            ForEach(Array(summary.assignments.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "circle.dashed")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.top, 2)
                    Text(item)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(cornerRadius: 26, glow: Theme.mint, strength: 0.9)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                if let model {
                    Text(verbatim: model)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                }
                if let date {
                    Text(date, format: .dateTime.day().month().hour().minute())
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Spacer()
            Button {
                Haptics.impact(.light)
                onRegenerate()
            } label: {
                Label(L("ai.regenerate"), systemImage: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(tint.opacity(0.12), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(.horizontal, 4)
    }

    private func cardHeader(title: String, systemImage: String, colors: [Color]) -> some View {
        HStack(spacing: 10) {
            GlowIcon(systemName: systemImage, colors: colors, size: 32)
            Text(title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
        }
    }
}

private struct PhotoInsightCard: View {
    let insight: AISummary.PhotoInsight
    let photo: ScrubberPhoto?
    let onPlay: (TimeInterval) -> Void
    let onOpenPhoto: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let photo {
                Button {
                    Haptics.impact(.light)
                    onOpenPhoto(photo.index)
                } label: {
                    PhotoThumbnail(url: photo.url, maxPixel: 900)
                        .frame(maxWidth: .infinity)
                        .frame(height: 170)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            Text(verbatim: "#\(insight.photoNumber)")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Theme.cyan, in: Capsule())
                                .padding(10)
                        }
                }
                .buttonStyle(PressableButtonStyle(scale: 0.98))
            }

            HStack(spacing: 10) {
                GlowIcon(systemName: "photo.on.rectangle.angled", colors: [Theme.cyan, Theme.violet], size: 30)
                Text(insight.title.isEmpty ? LF("ai.photo_number", insight.photoNumber) : insight.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            Text(insight.explanation)
                .font(.system(size: 15, weight: .regular, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if let photo {
                Button {
                    Haptics.impact(.medium)
                    onPlay(max(0, photo.timestamp - 5))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text(LF("ai.play_from", TimeFormat.clock(photo.timestamp)))
                    }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(
                        LinearGradient(colors: [Theme.cyan, Theme.mint], startPoint: .leading, endPoint: .trailing),
                        in: Capsule()
                    )
                    .shadow(color: Theme.cyan.opacity(0.5), radius: 10)
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(cornerRadius: 26, glow: Theme.cyan, strength: 0.9)
    }
}

struct TimestampButton: View {
    let time: TimeInterval
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.impact(.light)
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "play.fill")
                    .font(.system(size: 9, weight: .bold))
                Text(TimeFormat.clock(time))
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(tint.opacity(0.14), in: Capsule())
            .environment(\.layoutDirection, .leftToRight)
        }
        .buttonStyle(PressableButtonStyle())
    }
}
