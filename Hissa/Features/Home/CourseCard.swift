import SwiftUI

struct CourseCard: View {
    let course: Course

    var body: some View {
        let palette = Theme.palette(course.colorIndex)
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.gradient(for: palette))
                    .frame(width: 48, height: 48)
                    .shadow(color: palette.primary.opacity(0.65), radius: 12, x: 0, y: 4)
                Image(systemName: course.symbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Color.white)
            }

            Text(course.name)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Image(systemName: "waveform")
                Text(LF("course.lectures_count", course.lectures.count))
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(palette.primary)

            HStack(spacing: 6) {
                Image(systemName: "clock")
                Text(TimeFormat.duration(course.totalDuration))
            }
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            Image(systemName: course.symbol)
                .font(.system(size: 86, weight: .bold))
                .foregroundStyle(palette.primary.opacity(0.09))
                .offset(x: 18, y: 18)
                .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .glassCard(cornerRadius: 26, glow: palette.primary)
    }
}

struct LectureRow: View {
    let lecture: Lecture
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tint.opacity(0.18))
                    .frame(width: 52, height: 52)
                MiniWaveform(values: lecture.waveform, tint: tint)
                    .frame(width: 34, height: 26)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(lecture.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(lecture.createdAt, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute())
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                HStack(spacing: 12) {
                    meta("clock", TimeFormat.clock(lecture.duration))
                    meta("photo", "\(lecture.photos.count)")
                    meta("star.fill", "\(lecture.markers.count)")
                }
            }

            Spacer(minLength: 4)

            if lecture.summaryData != nil {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.signatureGradient)
            }
            Image(systemName: "chevron.forward")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(14)
        .glassCard(cornerRadius: 22, glow: tint, strength: 0.7)
    }

    private func meta(_ systemName: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
            Text(verbatim: text)
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .foregroundStyle(Theme.textTertiary)
    }
}

/// Tiny static waveform used in list rows.
struct MiniWaveform: View {
    let values: [Float]
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let bars = 9
            let spacing = Double(size.width) / Double(bars)
            let height = Double(size.height)
            for index in 0..<bars {
                let value: Double
                if values.isEmpty {
                    value = 0.25 + 0.5 * abs(sin(Double(index) * 1.7))
                } else {
                    let start = index * values.count / bars
                    let end = max(start + 1, (index + 1) * values.count / bars)
                    let slice = values[min(start, values.count - 1)..<min(end, values.count)]
                    value = Double(slice.max() ?? 0)
                }
                let barHeight = max(3, value * height)
                let x = Double(index) * spacing + spacing / 2
                let rect = CGRect(x: x - 1.5, y: (height - barHeight) / 2, width: 3, height: barHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(tint))
            }
        }
    }
}
