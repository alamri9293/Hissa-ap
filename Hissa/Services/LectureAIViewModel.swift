import Observation
import SwiftData
import UIKit

/// Runs the Gemini summary for one lecture and stores the result on the lecture.
@MainActor
@Observable
final class LectureAIViewModel {
    enum Phase: Equatable {
        case idle
        case working(GeminiProgress)
        case failed(String)
    }

    private(set) var phase: Phase = .idle

    var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    func setPhase(_ newPhase: Phase) {
        phase = newPhase
    }

    func dismissError() {
        if case .failed = phase {
            phase = .idle
        }
    }

    func summarize(lecture: Lecture, context: ModelContext) async {
        guard !isWorking else { return }
        guard let apiKey = SecretStore.apiKey() else {
            phase = .failed(L("ai.error.no_key"))
            Haptics.warning()
            return
        }

        let storedModel = UserDefaults.standard.string(forKey: SettingsKeys.geminiModel) ?? ""
        let model = storedModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? SettingsKeys.defaultModel : storedModel

        let photos = lecture.sortedPhotos.enumerated().map { index, photo in
            GeminiPhotoInput(number: index + 1, timestamp: photo.timestamp, url: lecture.photoURL(photo))
        }
        let payload = GeminiLecturePayload(
            audioURL: lecture.audioURL,
            audioMimeType: FileStore.audioMimeType,
            photos: photos,
            courseName: lecture.course?.name ?? "",
            lectureTitle: lecture.title,
            duration: lecture.duration,
            outputLanguage: LocalizationBundle.resolvedLanguageCode()
        )

        let backgroundTask = BackgroundTaskHolder()
        backgroundTask.begin()
        defer { backgroundTask.end() }

        phase = .working(.uploadingAudio)
        Haptics.impact(.medium)

        do {
            let client = GeminiClient(apiKey: apiKey)
            let result = try await client.summarize(payload, preferredModel: model) { progress in
                await self.setPhase(.working(progress))
            }
            lecture.summaryData = try JSONEncoder().encode(result.summary)
            lecture.summaryModel = result.model
            lecture.summaryDate = .now
            try? context.save()
            phase = .idle
            Haptics.success()
        } catch {
            phase = .failed(error.localizedDescription)
            Haptics.error()
        }
    }
}

/// Asks iOS for extra time so an upload can finish if the user leaves the app.
@MainActor
final class BackgroundTaskHolder {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "hissa.gemini") { [weak self] in
            MainActor.assumeIsolated {
                self?.end()
            }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
