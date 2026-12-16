import SwiftData
import SwiftUI

struct LectureDetailView: View {
    let lecture: Lecture

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var player = AudioPlayerService()
    @State private var ai = LectureAIViewModel()
    @State private var viewerIndex: Int?
    @State private var showSettings = false
    @State private var showRename = false
    @State private var showDelete = false
    @State private var showRegenerateConfirm = false
    @State private var renameText = ""
    @State private var appeared = false
    @State private var keyLocation = SecretStore.location
    @State private var markerToast = false

    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    private var palette: Theme.CoursePalette { Theme.palette(lecture.course?.colorIndex ?? 0) }

    private var scrubberPhotos: [ScrubberPhoto] {
        lecture.sortedPhotos.enumerated().map { index, photo in
            ScrubberPhoto(id: photo.id, index: index, timestamp: photo.timestamp, url: lecture.photoURL(photo))
        }
    }

    private var scrubberMarkers: [ScrubberMarker] {
        lecture.sortedMarkers.map { ScrubberMarker(id: $0.id, timestamp: $0.timestamp) }
    }

    private var effectiveDuration: TimeInterval {
        player.duration > 0 ? player.duration : lecture.duration
    }

    var body: some View {
        let photos = scrubberPhotos
        let markers = scrubberMarkers
        ZStack {
            AuraBackground(intensity: player.isPlaying ? 1.0 : 0.7, tint: palette.primary)

            ScrollView {
                VStack(spacing: 20) {
                    header
                        .staggeredAppear(index: 0, isVisible: appeared)
                    playerCard(photos: photos, markers: markers)
                        .staggeredAppear(index: 1, isVisible: appeared)
                    aiSection(photos: photos)
                        .staggeredAppear(index: 2, isVisible: appeared)
                    if !markers.isEmpty {
                        markersSection(markers)
                            .staggeredAppear(index: 3, isVisible: appeared)
                    }
                    if !photos.isEmpty {
                        photosSection(photos)
                            .staggeredAppear(index: 4, isVisible: appeared)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 48)
            }
            .scrollIndicators(.hidden)

            if markerToast {
                VStack {
                    ToastView(text: L("lecture.marker_added"), systemImage: "star.fill")
                        .padding(.top, 8)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(2)
            }

            if let viewerIndex {
                PhotoViewer(
                    photos: photos,
                    startIndex: viewerIndex,
                    onPlayFrom: { time in
                        player.seek(to: time, autoplay: true)
                        closeViewer()
                    },
                    onClose: closeViewer
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(5)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(viewerIndex == nil ? .visible : .hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        renameText = lecture.title
                        showRename = true
                    } label: {
                        Label(L("lecture.rename"), systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        showDelete = true
                    } label: {
                        Label(L("lecture.delete"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
            }
        }
        .task {
            player.load(url: lecture.audioURL)
            appeared = true
        }
        .onDisappear {
            player.stop()
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            keyLocation = SecretStore.location
        }) {
            SettingsView()
        }
        .alert(L("lecture.rename"), isPresented: $showRename) {
            TextField(L("lecture.rename.placeholder"), text: $renameText)
            Button(L("common.save")) {
                let value = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty {
                    lecture.title = String(value.prefix(80))
                    try? modelContext.save()
                    Haptics.success()
                }
            }
            Button(L("common.cancel"), role: .cancel) {}
        }
        .confirmationDialog(L("lecture.delete.title"), isPresented: $showDelete, titleVisibility: .visible) {
            Button(L("lecture.delete.confirm"), role: .destructive) {
                deleteLecture()
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("lecture.delete.message"))
        }
        .confirmationDialog(L("ai.regenerate.title"), isPresented: $showRegenerateConfirm, titleVisibility: .visible) {
            Button(L("ai.regenerate")) {
                runSummary()
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("ai.regenerate.message"))
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let course = lecture.course {
                HStack(spacing: 6) {
                    Image(systemName: course.symbol)
                        .font(.system(size: 12, weight: .bold))
                    Text(course.name)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .foregroundStyle(palette.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.primary.opacity(0.14), in: Capsule())
            }
            Text(lecture.title)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            HStack(spacing: 14) {
                Label {
                    Text(lecture.createdAt, format: .dateTime.weekday(.wide).day().month(.wide))
                } icon: {
                    Image(systemName: "calendar")
                }
                Label(TimeFormat.duration(lecture.duration), systemImage: "waveform")
            }
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    // MARK: - Player

    private func playerCard(photos: [ScrubberPhoto], markers: [ScrubberMarker]) -> some View {
        VStack(spacing: 16) {
            if let error = player.loadError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.rose)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            VisualScrubber(
                waveform: lecture.waveform,
                duration: effectiveDuration,
                currentTime: player.currentTime,
                photos: photos,
                markers: markers,
                tint: palette.primary,
                onScrub: { time in player.scrub(to: time) },
                onScrubEnd: { player.endScrub() },
                onJumpAndPlay: { time in player.seek(to: time, autoplay: true) },
                onOpenPhoto: openViewer
            )

            HStack {
                Text(TimeFormat.clock(player.currentTime))
                Spacer()
                Text(verbatim: "-" + TimeFormat.clock(max(0, effectiveDuration - player.currentTime)))
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(Theme.textTertiary)
            .environment(\.layoutDirection, .leftToRight)

            controls
        }
        .padding(18)
        .glassCard(cornerRadius: 30, glow: palette.primary, strength: player.isPlaying ? 1.3 : 0.9)
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(rates, id: \.self) { rate in
                    Button {
                        player.setRate(rate)
                        Haptics.selection()
                    } label: {
                        if rate == player.rate {
                            Label(rateLabel(rate), systemImage: "checkmark")
                        } else {
                            Text(verbatim: rateLabel(rate))
                        }
                    }
                }
            } label: {
                Text(verbatim: rateLabel(player.rate))
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 52, height: 40)
                    .background(Color.white.opacity(0.08), in: Capsule())
            }
            .frame(maxWidth: .infinity)

            Button {
                Haptics.impact(.light)
                player.skip(by: -15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(PressableButtonStyle(scale: 0.85))
            .frame(maxWidth: .infinity)

            Button {
                Haptics.impact(.medium)
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Color.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 72, height: 72)
                    .background(Theme.gradient(for: palette), in: Circle())
                    .shadow(color: palette.primary.opacity(0.7), radius: 18)
            }
            .buttonStyle(PressableButtonStyle(scale: 0.9))
            .disabled(!player.isLoaded)

            Button {
                Haptics.impact(.light)
                player.skip(by: 15)
            } label: {
                Image(systemName: "goforward.15")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(PressableButtonStyle(scale: 0.85))
            .frame(maxWidth: .infinity)

            Button {
                addMarker()
            } label: {
                Image(systemName: "star.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.amber)
                    .frame(width: 52, height: 40)
                    .background(Theme.amber.opacity(0.12), in: Capsule())
                    .symbolEffect(.bounce, value: lecture.markers.count)
            }
            .buttonStyle(PressableButtonStyle(scale: 0.88))
            .frame(maxWidth: .infinity)
            .accessibilityLabel(Text(L("record.marker")))
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func rateLabel(_ rate: Float) -> String {
        let text = rate == rate.rounded() ? String(format: "%.0f", rate) : String(format: "%g", rate)
        return text + "×"
    }

    // MARK: - AI

    @ViewBuilder
    private func aiSection(photos: [ScrubberPhoto]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: L("ai.section"))

            switch ai.phase {
            case .working(let progress):
                AIWorkingCard(progress: progress, tint: palette.primary)
            case .failed(let message):
                aiErrorCard(message)
            case .idle:
                if let summary = lecture.summary {
                    AISummaryCards(
                        summary: summary,
                        photos: photos,
                        model: lecture.summaryModel,
                        date: lecture.summaryDate,
                        tint: palette.primary,
                        isVisible: appeared,
                        onPlay: { time in player.seek(to: time, autoplay: true) },
                        onOpenPhoto: openViewer,
                        onRegenerate: { showRegenerateConfirm = true }
                    )
                } else if keyLocation == .none {
                    noKeyCard
                } else {
                    summarizeCard(photoCount: photos.count)
                }
            }
        }
        .animation(.spring(response: 0.55, dampingFraction: 0.85), value: ai.phase)
    }

    private func summarizeCard(photoCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                GlowIcon(systemName: "sparkles", colors: Theme.signatureColors, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("ai.cta.title"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(LF("ai.cta.subtitle", photoCount))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            GlowCapsuleButton(title: L("ai.summarize"), systemImage: "wand.and.stars", colors: Theme.signatureColors) {
                runSummary()
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 26, glow: Theme.electricViolet, strength: 1.1)
    }

    private var noKeyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                GlowIcon(systemName: "key.fill", colors: [Theme.amber, Theme.rose], size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("ai.nokey.title"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L("ai.nokey.message"))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            GlowCapsuleButton(title: L("ai.nokey.open_settings"), systemImage: "gearshape.fill", colors: [Theme.amber, Theme.rose]) {
                showSettings = true
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 26, glow: Theme.amber)
    }

    private func aiErrorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                GlowIcon(systemName: "exclamationmark.triangle.fill", colors: [Theme.rose, Theme.recordRed], size: 38)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("ai.error.title"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(message)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            HStack(spacing: 10) {
                Button {
                    runSummary()
                } label: {
                    Label(L("ai.retry"), systemImage: "arrow.clockwise")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Theme.rose.opacity(0.35), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                if keyLocation == .none || message == L("ai.error.no_key") || message == L("ai.error.bad_key") {
                    Button {
                        showSettings = true
                    } label: {
                        Label(L("settings.title"), systemImage: "gearshape.fill")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                Spacer()
                Button(L("common.close")) {
                    ai.dismissError()
                }
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 26, glow: Theme.rose)
    }

    // MARK: - Markers & photos

    private func markersSection(_ markers: [ScrubberMarker]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: L("lecture.markers"), trailing: "\(markers.count)")
            VStack(spacing: 0) {
                ForEach(Array(markers.enumerated()), id: \.element.id) { index, marker in
                    HStack(spacing: 12) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.amber)
                            .shadow(color: Theme.amber.opacity(0.8), radius: 5)
                        Text(LF("lecture.marker_number", index + 1))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        TimestampButton(time: marker.timestamp, tint: Theme.amber) {
                            player.seek(to: max(0, marker.timestamp - 3), autoplay: true)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .contextMenu {
                        Button(role: .destructive) {
                            deleteMarker(id: marker.id)
                        } label: {
                            Label(L("lecture.marker_delete"), systemImage: "trash")
                        }
                    }
                    if index < markers.count - 1 {
                        Divider().overlay(Theme.hairline)
                            .padding(.horizontal, 14)
                    }
                }
            }
            .glassCard(cornerRadius: 22, glow: Theme.amber, strength: 0.6)
        }
    }

    private func photosSection(_ photos: [ScrubberPhoto]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: L("lecture.photos"), trailing: "\(photos.count)")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(photos) { photo in
                    Button {
                        Haptics.impact(.light)
                        openViewer(photo.index)
                    } label: {
                        PhotoThumbnail(url: photo.url, maxPixel: 360)
                            .frame(minWidth: 0, maxWidth: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(alignment: .bottomLeading) {
                                Text(TimeFormat.clock(photo.timestamp))
                                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.6), in: Capsule())
                                    .padding(6)
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                            }
                    }
                    .buttonStyle(PressableButtonStyle(scale: 0.95))
                }
            }
        }
    }

    // MARK: - Actions

    private func openViewer(_ index: Int) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            viewerIndex = index
        }
    }

    private func closeViewer() {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            viewerIndex = nil
        }
    }

    private func runSummary() {
        keyLocation = SecretStore.location
        let context = modelContext
        Task {
            await ai.summarize(lecture: lecture, context: context)
            keyLocation = SecretStore.location
        }
    }

    private func addMarker() {
        guard player.isLoaded else { return }
        let marker = LectureMarker(timestamp: player.currentTime)
        modelContext.insert(marker)
        marker.lecture = lecture
        try? modelContext.save()
        Haptics.impact(.heavy)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            markerToast = true
        }
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            withAnimation(.easeOut(duration: 0.3)) {
                markerToast = false
            }
        }
    }

    private func deleteMarker(id: UUID) {
        guard let marker = lecture.markers.first(where: { $0.id == id }) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            modelContext.delete(marker)
            try? modelContext.save()
        }
        Haptics.warning()
    }

    private func deleteLecture() {
        player.stop()
        let lectureID = lecture.id
        let target = lecture
        let context = modelContext
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            FileStore.deleteLecture(lectureID)
            context.delete(target)
            try? context.save()
            Haptics.warning()
        }
    }
}

/// Animated progress card shown while Gemini works.
private struct AIWorkingCard: View {
    let progress: GeminiProgress
    let tint: Color

    private var steps: [(key: String, icon: String)] {
        [
            ("ai.step.upload", "arrow.up.circle.fill"),
            ("ai.step.process", "waveform.circle.fill"),
            ("ai.step.photos", "photo.circle.fill"),
            ("ai.step.analyze", "sparkles")
        ]
    }

    private var currentStep: Int {
        switch progress {
        case .uploadingAudio: return 0
        case .processingAudio: return 1
        case .preparingPhotos: return 2
        case .analyzing: return 3
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in
                        let width = Double(size.width)
                        let height = Double(size.height)
                        let center = CGPoint(x: width / 2, y: height / 2)
                        for index in 0..<3 {
                            let angle = time * (1.6 + Double(index) * 0.5) + Double(index) * 2.1
                            let radius = width / 2 - 4 - Double(index) * 6
                            var arc = Path()
                            arc.addArc(
                                center: center,
                                radius: radius,
                                startAngle: .radians(angle),
                                endAngle: .radians(angle + 1.9),
                                clockwise: false
                            )
                            let colors = Theme.signatureColors
                            context.stroke(arc, with: .color(colors[index % colors.count]), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        }
                    }
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 4) {
                    Text(L("ai.working.title"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(detailText)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .contentTransition(.opacity)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 10) {
                        Image(systemName: index < currentStep ? "checkmark.circle.fill" : step.icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(index <= currentStep ? tint : Theme.textTertiary)
                            .symbolEffect(.pulse, isActive: index == currentStep)
                            .contentTransition(.symbolEffect(.replace))
                        Text(L(step.key))
                            .font(.system(size: 14, weight: index == currentStep ? .bold : .medium, design: .rounded))
                            .foregroundStyle(index <= currentStep ? Theme.textPrimary : Theme.textTertiary)
                    }
                }
            }

            Text(L("ai.working.note"))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(cornerRadius: 26, glow: tint, strength: 1.3)
    }

    private var detailText: String {
        switch progress {
        case .analyzing(let model):
            return LF("ai.working.model", model)
        default:
            return L(steps[currentStep].key)
        }
    }
}
