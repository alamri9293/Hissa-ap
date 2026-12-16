import AVFoundation
import Observation
import UIKit

/// Records one lecture to AAC (.m4a) and publishes live meter levels for the visualizer.
/// Recording continues while the phone is locked thanks to the `audio` background mode.
@MainActor
@Observable
final class AudioRecorderService {
    enum State: Equatable {
        case idle
        case recording
        case paused
        case finished
    }

    static let historyLength = 72

    private(set) var state: State = .idle
    private(set) var elapsed: TimeInterval = 0
    /// Smoothed loudness, 0...1.
    private(set) var level: Float = 0
    /// Recent loudness values, oldest first, used by the radial visualizer.
    private(set) var recentLevels: [Float] = Array(repeating: 0, count: AudioRecorderService.historyLength)
    private(set) var permissionDenied = false
    private(set) var errorMessage: String?

    let lectureID: UUID
    let fileURL: URL

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var meterTask: Task<Void, Never>?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var wasRecordingBeforeInterruption = false

    init(lectureID: UUID) {
        self.lectureID = lectureID
        self.fileURL = FileStore.audioURL(for: lectureID)
    }

    var isActive: Bool {
        state == .recording || state == .paused
    }

    func start() async {
        guard state == .idle else { return }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            permissionDenied = true
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        // Prefer a compact speech-friendly encoding, with safer fallbacks.
        let candidates: [[String: Any]] = [
            [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 22_050.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ],
            [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
        ]

        for settings in candidates {
            FileStore.deleteFile(at: fileURL)
            guard let candidate = try? AVAudioRecorder(url: fileURL, settings: settings) else { continue }
            candidate.isMeteringEnabled = true
            if candidate.prepareToRecord(), candidate.record() {
                recorder = candidate
                break
            }
        }

        guard recorder != nil else {
            errorMessage = L("record.error.start")
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            return
        }

        state = .recording
        observeInterruptions()
        startMetering()
    }

    func pause() {
        guard state == .recording, let recorder else { return }
        recorder.pause()
        state = .paused
    }

    func resume() {
        guard state == .paused, let recorder else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        if recorder.record() {
            state = .recording
        }
    }

    func togglePause() {
        switch state {
        case .recording: pause()
        case .paused: resume()
        default: break
        }
    }

    /// Stops and finalizes the file. Returns the recorded duration in seconds.
    @discardableResult
    func stop() -> TimeInterval {
        guard let recorder else {
            state = .finished
            return 0
        }
        let duration = recorder.currentTime
        recorder.stop()
        elapsed = duration
        self.recorder = nil
        state = .finished
        teardown()
        return duration
    }

    /// Stops and removes everything recorded for this lecture.
    func discard() {
        _ = stop()
        FileStore.deleteLecture(lectureID)
    }

    /// Releases observers and the audio session without saving. Safe to call more than once.
    func cleanup() {
        if recorder != nil {
            recorder?.stop()
            recorder = nil
        }
        teardown()
    }

    // MARK: - Private

    private func teardown() {
        meterTask?.cancel()
        meterTask = nil
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startMetering() {
        meterTask?.cancel()
        meterTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func tick() {
        guard let recorder else { return }
        elapsed = recorder.currentTime
        guard state == .recording else {
            level *= 0.85
            return
        }
        recorder.updateMeters()
        let normalized = Self.normalize(recorder.averagePower(forChannel: 0))
        let peak = Self.normalize(recorder.peakPower(forChannel: 0))
        let target = normalized * 0.7 + peak * 0.3
        level = level * 0.55 + target * 0.45
        recentLevels.removeFirst()
        recentLevels.append(target)
    }

    private nonisolated static func normalize(_ decibels: Float) -> Float {
        let floor: Float = -52
        guard decibels.isFinite, decibels > floor else { return 0 }
        let linear = (decibels - floor) / -floor
        return min(1, max(0, powf(linear, 1.7)))
    }

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard
                let info = notification.userInfo,
                let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: rawType)
            else { return }
            let began = type == .began
            MainActor.assumeIsolated {
                self?.handleInterruption(began: began)
            }
        }
    }

    private func handleInterruption(began: Bool) {
        if began {
            if state == .recording {
                wasRecordingBeforeInterruption = true
                recorder?.pause()
                state = .paused
            }
        } else if wasRecordingBeforeInterruption {
            wasRecordingBeforeInterruption = false
            // A lecture should keep going after a call or alarm ends.
            resume()
        }
    }
}
