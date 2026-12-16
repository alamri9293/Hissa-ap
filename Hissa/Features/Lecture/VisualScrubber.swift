import SwiftUI

struct ScrubberPhoto: Identifiable, Hashable {
    let id: UUID
    let index: Int
    let timestamp: TimeInterval
    let url: URL
}

struct ScrubberMarker: Identifiable, Hashable {
    let id: UUID
    let timestamp: TimeInterval
}

/// Maps time to x positions. Internally everything is laid out left-to-right;
/// in Arabic the time axis is mirrored so the lecture flows from right to left.
struct TimelineMapper {
    let width: Double
    let duration: Double
    let rtl: Bool

    func x(forOverview time: Double) -> Double {
        guard duration > 0 else { return rtl ? width : 0 }
        let fraction = min(1, max(0, time / duration))
        return rtl ? width * (1 - fraction) : width * fraction
    }

    func time(forOverview x: Double) -> Double {
        guard width > 0 else { return 0 }
        let fraction = min(1, max(0, x / width))
        return (rtl ? 1 - fraction : fraction) * duration
    }

    /// Detail strip: playhead fixed in the middle, `window` seconds across the full width.
    func x(forDetail time: Double, current: Double, window: Double) -> Double {
        let offset = (time - current) / window * width
        return width / 2 + (rtl ? -offset : offset)
    }

    func timeDelta(forDrag translation: Double, window: Double) -> Double {
        guard width > 0 else { return 0 }
        let seconds = translation / width * window
        return rtl ? seconds : -seconds
    }
}

/// The lecture's "visual scrubber": a zoomed waveform that slides under a fixed playhead,
/// with whiteboard thumbnails and star markers pinned to their exact seconds,
/// plus a full-lecture overview strip below it.
struct VisualScrubber: View {
    let waveform: [Float]
    let duration: TimeInterval
    let currentTime: TimeInterval
    let photos: [ScrubberPhoto]
    let markers: [ScrubberMarker]
    let tint: Color
    let onScrub: (TimeInterval) -> Void
    let onScrubEnd: () -> Void
    let onJumpAndPlay: (TimeInterval) -> Void
    let onOpenPhoto: (Int) -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var dragStartTime: TimeInterval?
    @State private var overviewDragging = false

    private let window: Double = 45
    private let samplesPerSecond: Double = 10

    var body: some View {
        let rtl = layoutDirection == .rightToLeft
        VStack(spacing: 14) {
            detailStrip(rtl: rtl)
                .frame(height: 150)
            overviewStrip(rtl: rtl)
                .frame(height: 38)
        }
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.selection, trigger: dragStartTime == nil)
    }

    // MARK: - Detail strip

    private func detailStrip(rtl: Bool) -> some View {
        GeometryReader { geo in
            let width = Double(geo.size.width)
            let height = Double(geo.size.height)
            let mapper = TimelineMapper(width: width, duration: duration, rtl: rtl)
            let current = currentTime
            let waveformTop = 58.0
            let visiblePhotos = photos.filter {
                let x = mapper.x(forDetail: $0.timestamp, current: current, window: window)
                return x > -30 && x < width + 30
            }
            let visibleMarkers = markers.filter {
                let x = mapper.x(forDetail: $0.timestamp, current: current, window: window)
                return x > -20 && x < width + 20
            }

            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    ScrubberRenderer.drawDetail(
                        in: &context,
                        size: size,
                        waveform: waveform,
                        samplesPerSecond: samplesPerSecond,
                        duration: duration,
                        current: current,
                        window: window,
                        mapper: mapper,
                        top: waveformTop,
                        photoTimes: photos.map(\.timestamp),
                        markerTimes: markers.map(\.timestamp),
                        tint: tint
                    )
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            if dragStartTime == nil {
                                dragStartTime = currentTime
                            }
                            let start = dragStartTime ?? currentTime
                            let delta = mapper.timeDelta(forDrag: Double(value.translation.width), window: window)
                            onScrub(min(max(0, start + delta), duration))
                        }
                        .onEnded { _ in
                            dragStartTime = nil
                            onScrubEnd()
                        }
                )

                ForEach(visiblePhotos) { photo in
                    let x = mapper.x(forDetail: photo.timestamp, current: current, window: window)
                    let isNear = abs(photo.timestamp - current) < 1.5
                    PhotoThumbnail(url: photo.url, maxPixel: 160)
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(isNear ? Theme.cyan : Color.white.opacity(0.4), lineWidth: isNear ? 2 : 1)
                        }
                        .shadow(color: Theme.cyan.opacity(isNear ? 0.8 : 0.3), radius: isNear ? 12 : 6)
                        .scaleEffect(isNear ? 1.12 : 1)
                        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isNear)
                        .position(x: x, y: 26)
                        .onTapGesture {
                            Haptics.impact(.medium)
                            onJumpAndPlay(photo.timestamp)
                        }
                        .onLongPressGesture(minimumDuration: 0.35) {
                            Haptics.impact(.heavy)
                            onOpenPhoto(photo.index)
                        }
                        .accessibilityLabel(Text(LF("scrubber.photo_at", TimeFormat.clock(photo.timestamp))))
                        .accessibilityAddTraits(.isButton)
                }

                ForEach(visibleMarkers) { marker in
                    let x = mapper.x(forDetail: marker.timestamp, current: current, window: window)
                    Image(systemName: "star.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.amber)
                        .shadow(color: Theme.amber.opacity(0.9), radius: 6)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                        .position(x: x, y: height - 12)
                        .onTapGesture {
                            Haptics.impact(.light)
                            onJumpAndPlay(max(0, marker.timestamp - 3))
                        }
                        .accessibilityLabel(Text(LF("scrubber.marker_at", TimeFormat.clock(marker.timestamp))))
                        .accessibilityAddTraits(.isButton)
                }

                // Fixed playhead.
                VStack(spacing: 0) {
                    Text(TimeFormat.clock(current))
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.white, in: Capsule())
                        .shadow(color: tint.opacity(0.8), radius: 8)
                        .opacity(dragStartTime == nil ? 0 : 1)
                        .animation(.easeOut(duration: 0.2), value: dragStartTime == nil)
                    Rectangle()
                        .fill(LinearGradient(colors: [Color.white, tint], startPoint: .top, endPoint: .bottom))
                        .frame(width: 2)
                        .shadow(color: tint, radius: 6)
                }
                .frame(height: height - waveformTop + 22)
                .position(x: width / 2, y: waveformTop - 22 + (height - waveformTop + 22) / 2)
                .allowsHitTesting(false)
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.08),
                        .init(color: .black, location: 0.92),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
    }

    // MARK: - Overview strip

    private func overviewStrip(rtl: Bool) -> some View {
        GeometryReader { geo in
            let width = Double(geo.size.width)
            let mapper = TimelineMapper(width: width, duration: duration, rtl: rtl)
            Canvas { context, size in
                ScrubberRenderer.drawOverview(
                    in: &context,
                    size: size,
                    waveform: waveform,
                    duration: duration,
                    current: currentTime,
                    mapper: mapper,
                    photoTimes: photos.map(\.timestamp),
                    markerTimes: markers.map(\.timestamp),
                    tint: tint
                )
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !overviewDragging {
                            overviewDragging = true
                            Haptics.selection()
                        }
                        onScrub(mapper.time(forOverview: Double(value.location.x)))
                    }
                    .onEnded { _ in
                        overviewDragging = false
                        onScrubEnd()
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(Text(L("scrubber.overview")))
            .accessibilityValue(Text(TimeFormat.clock(currentTime)))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    onScrub(min(duration, currentTime + 15))
                    onScrubEnd()
                case .decrement:
                    onScrub(max(0, currentTime - 15))
                    onScrubEnd()
                @unknown default:
                    break
                }
            }
        }
    }
}

enum ScrubberRenderer {
    static func drawDetail(
        in context: inout GraphicsContext,
        size: CGSize,
        waveform: [Float],
        samplesPerSecond: Double,
        duration: Double,
        current: Double,
        window: Double,
        mapper: TimelineMapper,
        top: Double,
        photoTimes: [Double],
        markerTimes: [Double],
        tint: Color
    ) {
        let width = Double(size.width)
        let height = Double(size.height)
        let bottom = height - 26
        let midY = (top + bottom) / 2
        let maxHalf = (bottom - top) / 2
        let barStep = 4.0
        let barCount = Int(width / barStep) + 2
        let secondsPerBar = window / (width / barStep)

        var played = Path()
        var upcoming = Path()
        for index in 0..<barCount {
            let x = Double(index) * barStep + barStep / 2
            // Time at this x (inverse of the detail mapping).
            let offset = (x - width / 2) / width * window
            let time = current + (mapper.rtl ? -offset : offset)
            guard time >= 0, time <= duration else { continue }
            let value = amplitude(waveform: waveform, samplesPerSecond: samplesPerSecond, from: time, length: secondsPerBar)
            let half = max(1.5, value * maxHalf)
            let rect = CGRect(x: x - 1.2, y: midY - half, width: 2.4, height: half * 2)
            if time <= current {
                played.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.2, height: 1.2))
            } else {
                upcoming.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.2, height: 1.2))
            }
        }

        context.fill(upcoming, with: .color(Color.white.opacity(0.26)))
        var glow = context
        glow.addFilter(.shadow(color: tint.opacity(0.8), radius: 6))
        glow.fill(
            played,
            with: .linearGradient(
                Gradient(colors: [Theme.cyan, tint, Theme.electricViolet]),
                startPoint: CGPoint(x: 0, y: top),
                endPoint: CGPoint(x: 0, y: bottom)
            )
        )

        // Photo pins: a thin cyan line from the thumbnail down into the waveform.
        for time in photoTimes {
            let x = mapper.x(forDetail: time, current: current, window: window)
            guard x > -10, x < width + 10 else { continue }
            var pin = Path()
            pin.move(to: CGPoint(x: x, y: 50))
            pin.addLine(to: CGPoint(x: x, y: bottom))
            context.stroke(pin, with: .color(Theme.cyan.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }

        // Marker lines.
        for time in markerTimes {
            let x = mapper.x(forDetail: time, current: current, window: window)
            guard x > -10, x < width + 10 else { continue }
            var line = Path()
            line.move(to: CGPoint(x: x, y: top))
            line.addLine(to: CGPoint(x: x, y: height - 22))
            context.stroke(line, with: .color(Theme.amber.opacity(0.6)), lineWidth: 1.2)
        }

        // Second ticks every 5 seconds along the baseline.
        let firstTick = (current - window / 2).rounded(.down)
        var tick = max(0, (firstTick / 5).rounded(.down) * 5)
        var ticks = Path()
        while tick <= min(duration, current + window / 2 + 5) {
            let x = mapper.x(forDetail: tick, current: current, window: window)
            let isMajor = Int(tick) % 15 == 0
            ticks.move(to: CGPoint(x: x, y: bottom + 4))
            ticks.addLine(to: CGPoint(x: x, y: bottom + (isMajor ? 10 : 6)))
            tick += 5
        }
        context.stroke(ticks, with: .color(Color.white.opacity(0.25)), lineWidth: 1)
    }

    static func drawOverview(
        in context: inout GraphicsContext,
        size: CGSize,
        waveform: [Float],
        duration: Double,
        current: Double,
        mapper: TimelineMapper,
        photoTimes: [Double],
        markerTimes: [Double],
        tint: Color
    ) {
        let width = Double(size.width)
        let height = Double(size.height)
        let midY = height / 2
        let background = Path(roundedRect: CGRect(x: 0, y: 0, width: width, height: height), cornerRadius: 10)
        context.fill(background, with: .color(Color.white.opacity(0.05)))

        let barStep = 3.0
        let barCount = max(1, Int(width / barStep))
        let currentX = mapper.x(forOverview: current)
        var played = Path()
        var upcoming = Path()
        for index in 0..<barCount {
            let x = Double(index) * barStep + barStep / 2
            let time = mapper.time(forOverview: x)
            let value: Double
            if waveform.isEmpty || duration <= 0 {
                value = 0.12
            } else {
                let position = Int(time / duration * Double(waveform.count - 1))
                let lower = max(0, position - 2)
                let upper = min(waveform.count - 1, position + 2)
                var peak: Float = 0
                if lower <= upper {
                    for sample in lower...upper {
                        peak = max(peak, waveform[sample])
                    }
                }
                value = Double(peak)
            }
            let half = max(1, value * (height / 2 - 6))
            let rect = CGRect(x: x - 0.8, y: midY - half, width: 1.6, height: half * 2)
            let isPlayed = mapper.rtl ? x >= currentX : x <= currentX
            if isPlayed {
                played.addRect(rect)
            } else {
                upcoming.addRect(rect)
            }
        }
        context.fill(upcoming, with: .color(Color.white.opacity(0.22)))
        context.fill(played, with: .color(tint.opacity(0.9)))

        for time in photoTimes {
            let x = mapper.x(forOverview: time)
            let rect = CGRect(x: x - 1, y: 0, width: 2, height: 6)
            context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Theme.cyan))
        }
        for time in markerTimes {
            let x = mapper.x(forOverview: time)
            let rect = CGRect(x: x - 2.5, y: height - 7, width: 5, height: 5)
            context.fill(Path(ellipseIn: rect), with: .color(Theme.amber))
        }

        let knob = CGRect(x: currentX - 1.5, y: 1, width: 3, height: height - 2)
        var glow = context
        glow.addFilter(.shadow(color: Color.white.opacity(0.8), radius: 4))
        glow.fill(Path(roundedRect: knob, cornerRadius: 1.5), with: .color(Color.white))
    }

    private static func amplitude(waveform: [Float], samplesPerSecond: Double, from time: Double, length: Double) -> Double {
        guard !waveform.isEmpty else {
            // Waveform still being analyzed: a gentle placeholder.
            return 0.12 + 0.06 * sin(time * 2.1)
        }
        let start = max(0, Int(time * samplesPerSecond))
        let end = min(waveform.count - 1, Int((time + length) * samplesPerSecond))
        guard start < waveform.count else { return 0.05 }
        var peak: Float = 0
        if start <= end {
            for index in start...end {
                peak = max(peak, waveform[index])
            }
        } else {
            peak = waveform[start]
        }
        return Double(peak)
    }
}
