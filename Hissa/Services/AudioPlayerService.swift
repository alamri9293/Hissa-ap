import AVFoundation
import Observation

/// Plays a saved lecture with seeking and variable speed.
@MainActor
@Observable
final class AudioPlayerService {
    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var isLoaded = false
    private(set) var loadError: String?
    private(set) var rate: Float = 1.0

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var isScrubbing = false
    @ObservationIgnored private var resumeAfterScrub = false

    func load(url: URL) {
        guard !isLoaded else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.enableRate = true
            newPlayer.prepareToPlay()
            player = newPlayer
            duration = newPlayer.duration
            currentTime = 0
            isLoaded = true
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    func play() {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.rate = rate
        if player.play() {
            isPlaying = true
            startTicker()
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopTicker()
        if let player { currentTime = player.currentTime }
    }

    func setRate(_ newRate: Float) {
        rate = newRate
        player?.rate = newRate
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func seek(to time: TimeInterval, autoplay: Bool = false) {
        guard let player else { return }
        let clamped = min(max(0, time), max(0, player.duration - 0.05))
        player.currentTime = clamped
        currentTime = clamped
        if autoplay && !isPlaying {
            play()
        }
    }

    func skip(by seconds: TimeInterval) {
        seek(to: currentTime + seconds)
    }

    /// Called repeatedly while the user drags the timeline.
    func scrub(to time: TimeInterval) {
        if !isScrubbing {
            isScrubbing = true
            resumeAfterScrub = isPlaying
            if isPlaying { pause() }
        }
        seek(to: time)
    }

    func endScrub() {
        guard isScrubbing else { return }
        isScrubbing = false
        if resumeAfterScrub { play() }
        resumeAfterScrub = false
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        isLoaded = false
        stopTicker()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startTicker() {
        stopTicker()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }

    private func tick() {
        guard let player else { return }
        currentTime = player.currentTime
        if isPlaying && !player.isPlaying {
            // Reached the end.
            isPlaying = false
            stopTicker()
            if player.currentTime >= player.duration - 0.2 || player.currentTime == 0 {
                currentTime = duration
            }
        }
    }
}
