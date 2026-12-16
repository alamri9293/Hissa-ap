import SwiftData
import SwiftUI

struct CapturedPhoto: Identifiable, Hashable {
    let id: UUID
    let timestamp: TimeInterval
    let fileName: String
    let url: URL
}

struct RecordingView: View {
    let course: Course

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    @State private var recorder: AudioRecorderService
    @State private var photos: [CapturedPhoto] = []
    @State private var markers: [TimeInterval] = []
    @State private var showCamera = false
    @State private var stealth = false
    @State private var showExitDialog = false
    @State private var isSaving = false
    @State private var markerPulse = 0
    @State private var photoPulse = 0
    @State private var toast: String?
    @State private var toastIcon = "star.fill"
    @State private var toastTask: Task<Void, Never>?

    init(course: Course) {
        self.course = course
        _recorder = State(initialValue: AudioRecorderService(lectureID: UUID()))
    }

    private var palette: Theme.CoursePalette { Theme.palette(course.colorIndex) }

    var body: some View {
        ZStack {
            AuraBackground(intensity: recorder.state == .recording ? 1.1 : 0.6, tint: palette.primary)

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 4)
                timerBlock
                LiveVisualizer(
                    level: recorder.level,
                    levels: recorder.recentLevels,
                    isActive: recorder.state == .recording,
                    tint: palette.primary
                )
                .frame(height: 290)
                .overlay {
                    if recorder.state == .paused {
                        Text(L("record.paused"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Spacer(minLength: 4)
                captureStrip
                controls
                    .padding(.top, 14)
                finishButton
                    .padding(.top, 18)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            if let toast {
                VStack {
                    ToastView(text: toast, systemImage: toastIcon)
                        .padding(.top, 70)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(3)
            }

            if showCamera {
                CameraCaptureView(recorder: recorder, onCapture: handleCapture) {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) {
                        showCamera = false
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(4)
            }

            if stealth {
                StealthModeView(isRecording: recorder.state == .recording) {
                    exitStealth()
                }
                .transition(.opacity)
                .zIndex(5)
            }
        }
        .statusBarHidden(stealth || showCamera)
        .persistentSystemOverlays(stealth ? .hidden : .automatic)
        .interactiveDismissDisabled()
        .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: markerPulse)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: photoPulse)
        .task {
            await recorder.start()
            if recorder.state == .recording {
                Haptics.impact(.heavy)
            }
        }
        .confirmationDialog(L("record.exit.title"), isPresented: $showExitDialog, titleVisibility: .visible) {
            Button(L("record.exit.save")) {
                finish()
            }
            Button(L("record.exit.discard"), role: .destructive) {
                discard()
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("record.exit.message"))
        }
        .alert(L("record.permission.title"), isPresented: Binding(get: { recorder.permissionDenied }, set: { _ in })) {
            Button(L("record.permission.settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
                closeWithoutSaving()
            }
            Button(L("common.close"), role: .cancel) {
                closeWithoutSaving()
            }
        } message: {
            Text(L("record.permission.message"))
        }
        .alert(L("record.error.title"), isPresented: Binding(get: { recorder.errorMessage != nil && recorder.state == .idle }, set: { _ in })) {
            Button(L("common.close"), role: .cancel) {
                closeWithoutSaving()
            }
        } message: {
            Text(recorder.errorMessage ?? "")
        }
    }

    // MARK: - Pieces

    private var topBar: some View {
        HStack {
            CircleIconButton(systemName: "xmark") {
                if recorder.isActive {
                    showExitDialog = true
                } else {
                    closeWithoutSaving()
                }
            }
            Spacer()
            VStack(spacing: 3) {
                Text(course.name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle()
                        .fill(recorder.state == .recording ? Theme.recordRed : Theme.textTertiary)
                        .frame(width: 7, height: 7)
                        .shadow(color: Theme.recordRed.opacity(recorder.state == .recording ? 0.9 : 0), radius: 5)
                    Text(statusText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            CircleIconButton(systemName: "moon.stars.fill", tint: Theme.amber) {
                enterStealth()
            }
            .disabled(!recorder.isActive)
            .opacity(recorder.isActive ? 1 : 0.4)
        }
        .padding(.top, 6)
    }

    private var statusText: String {
        switch recorder.state {
        case .idle: return L("record.status.preparing")
        case .recording: return L("record.status.recording")
        case .paused: return L("record.status.paused")
        case .finished: return L("record.status.saving")
        }
    }

    private var timerBlock: some View {
        Text(TimeFormat.clock(recorder.elapsed, alwaysHours: true))
            .font(.system(size: 52, weight: .light, design: .rounded).monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
            .contentTransition(.numericText())
            .animation(.snappy(duration: 0.25), value: Int(recorder.elapsed))
            .environment(\.layoutDirection, .leftToRight)
            .shadow(color: palette.primary.opacity(0.5), radius: 18)
            .padding(.top, 8)
    }

    @ViewBuilder
    private var captureStrip: some View {
        let items = timelineItems
        if items.isEmpty {
            Text(L("record.hint"))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
                .multilineTextAlignment(.center)
                .frame(height: 64)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(items) { item in
                            captureChip(item)
                                .id(item.id)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.hidden)
                .frame(height: 64)
                .onChange(of: items.count) { _, _ in
                    if let last = items.last {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                            proxy.scrollTo(last.id, anchor: .trailing)
                        }
                    }
                }
            }
        }
    }

    private struct TimelineItem: Identifiable {
        enum Kind {
            case photo(CapturedPhoto)
            case marker
        }
        let id: String
        let time: TimeInterval
        let kind: Kind
    }

    private var timelineItems: [TimelineItem] {
        let photoItems = photos.map { TimelineItem(id: "p-\($0.id.uuidString)", time: $0.timestamp, kind: .photo($0)) }
        let markerItems = markers.enumerated().map { TimelineItem(id: "m-\($0.offset)", time: $0.element, kind: .marker) }
        return (photoItems + markerItems).sorted { $0.time < $1.time }
    }

    @ViewBuilder
    private func captureChip(_ item: TimelineItem) -> some View {
        switch item.kind {
        case .photo(let photo):
            ZStack(alignment: .bottom) {
                PhotoThumbnail(url: photo.url, maxPixel: 200)
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(TimeFormat.clock(item.time))
                    .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.6), in: Capsule())
                    .padding(.bottom, 4)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.cyan.opacity(0.7), lineWidth: 1)
            }
        case .marker:
            VStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.amber)
                    .shadow(color: Theme.amber.opacity(0.9), radius: 8)
                Text(TimeFormat.clock(item.time))
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(width: 58, height: 58)
            .background(Theme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.amber.opacity(0.5), lineWidth: 1)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            SideActionButton(
                systemName: "camera.fill",
                title: L("record.photo"),
                tint: Theme.cyan,
                badge: photos.count,
                isEnabled: recorder.isActive
            ) {
                openCamera()
            }
            .frame(maxWidth: .infinity)

            RecordButton(state: recorder.state, tint: palette.primary, level: recorder.level) {
                togglePause()
            }

            SideActionButton(
                systemName: "star.fill",
                title: L("record.marker"),
                tint: Theme.amber,
                badge: markers.count,
                isEnabled: recorder.isActive
            ) {
                addMarker()
            }
            .frame(maxWidth: .infinity)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var finishButton: some View {
        GlowCapsuleButton(
            title: isSaving ? L("record.saving") : L("record.finish"),
            systemImage: "checkmark.circle.fill",
            colors: [palette.primary, Theme.cyan],
            isEnabled: recorder.isActive && !isSaving
        ) {
            finish()
        }
    }

    // MARK: - Actions

    private func togglePause() {
        switch recorder.state {
        case .recording:
            recorder.pause()
            Haptics.impact(.medium)
        case .paused:
            recorder.resume()
            Haptics.impact(.heavy)
        case .idle:
            Task { await recorder.start() }
        case .finished:
            break
        }
    }

    private func addMarker() {
        guard recorder.isActive else { return }
        let time = recorder.elapsed
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
            markers.append(time)
        }
        markerPulse += 1
        showToast(LF("record.marker.added", TimeFormat.clock(time)), icon: "star.fill")
    }

    private func openCamera() {
        guard recorder.isActive else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) {
            showCamera = true
        }
    }

    private func handleCapture(_ data: Data, at timestamp: TimeInterval) {
        let photoID = UUID()
        let fileName = "photo-\(photoID.uuidString).jpg"
        let url = FileStore.photoURL(lectureID: recorder.lectureID, fileName: fileName)
        Task {
            let saved = await ImageProcessing.saveJPEG(data, to: url)
            guard saved else {
                Haptics.error()
                return
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                photos.append(CapturedPhoto(id: photoID, timestamp: timestamp, fileName: fileName, url: url))
            }
            photoPulse += 1
        }
    }

    private func enterStealth() {
        guard recorder.isActive else { return }
        Haptics.impact(.soft)
        withAnimation(.easeInOut(duration: 0.6)) {
            stealth = true
        }
    }

    private func exitStealth() {
        Haptics.impact(.rigid)
        withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) {
            stealth = false
        }
    }

    private func showToast(_ text: String, icon: String) {
        toastTask?.cancel()
        toastIcon = icon
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            toast = text
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                toast = nil
            }
        }
    }

    private func finish() {
        guard !isSaving, recorder.isActive else { return }
        isSaving = true
        let duration = recorder.stop()
        guard duration >= 1 else {
            discard()
            return
        }

        let context = modelContext
        let number = course.lectures.count + 1
        let lecture = Lecture(
            id: recorder.lectureID,
            title: LF("lecture.default_title", number),
            duration: duration,
            audioFileName: FileStore.audioFileName
        )
        context.insert(lecture)
        lecture.course = course

        for captured in photos.sorted(by: { $0.timestamp < $1.timestamp }) {
            let photo = LecturePhoto(id: captured.id, timestamp: min(captured.timestamp, duration), fileName: captured.fileName)
            context.insert(photo)
            photo.lecture = lecture
        }
        for time in markers.sorted() {
            let marker = LectureMarker(timestamp: min(time, duration))
            context.insert(marker)
            marker.lecture = lecture
        }
        try? context.save()
        Haptics.success()

        let audioURL = recorder.fileURL
        Task {
            let waveform = await WaveformAnalyzer.analyze(url: audioURL)
            lecture.waveform = waveform
            try? context.save()
        }
        dismiss()
    }

    private func discard() {
        recorder.discard()
        Haptics.warning()
        dismiss()
    }

    private func closeWithoutSaving() {
        recorder.cleanup()
        FileStore.deleteLecture(recorder.lectureID)
        dismiss()
    }
}

// MARK: - Buttons

private struct SideActionButton: View {
    let systemName: String
    let title: String
    let tint: Color
    let badge: Int
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: systemName)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 62, height: 62)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle().strokeBorder(
                                LinearGradient(colors: [tint.opacity(0.8), tint.opacity(0.1)], startPoint: .top, endPoint: .bottom),
                                lineWidth: 1.2
                            )
                        }
                        .shadow(color: tint.opacity(0.4), radius: 12)
                        .symbolEffect(.bounce, value: badge)
                    if badge > 0 {
                        Text(verbatim: "\(badge)")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(tint, in: Capsule())
                            .offset(x: 4, y: -2)
                            .contentTransition(.numericText())
                    }
                }
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PressableButtonStyle(scale: 0.88))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }
}

private struct RecordButton: View {
    let state: AudioRecorderService.State
    let tint: Color
    let level: Float
    let action: () -> Void

    @State private var spin = false

    private var symbol: String {
        switch state {
        case .recording: return "pause.fill"
        case .paused: return "mic.fill"
        case .idle, .finished: return "mic.fill"
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(
                        AngularGradient(colors: [Theme.recordRed, tint, Theme.amber, Theme.recordRed], center: .center),
                        lineWidth: 3
                    )
                    .frame(width: 104, height: 104)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .opacity(state == .recording ? 1 : 0.45)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Theme.recordRed.opacity(0.95), Theme.recordRed.opacity(0.65)],
                            center: .center,
                            startRadius: 4,
                            endRadius: 46
                        )
                    )
                    .frame(width: 84, height: 84)
                    .scaleEffect(1 + CGFloat(level) * 0.12)
                    .shadow(color: Theme.recordRed.opacity(0.75), radius: 18 + CGFloat(level) * 18)

                Image(systemName: symbol)
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Color.white)
                    .contentTransition(.symbolEffect(.replace))
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: level)
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .onAppear {
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) {
                spin = true
            }
        }
    }
}
