import Foundation

struct GeminiPhotoInput: Sendable {
    let number: Int
    let timestamp: TimeInterval
    let url: URL
}

struct GeminiLecturePayload: Sendable {
    let audioURL: URL
    let audioMimeType: String
    let photos: [GeminiPhotoInput]
    let courseName: String
    let lectureTitle: String
    let duration: TimeInterval
    /// "ar" or "en"
    let outputLanguage: String
}

enum GeminiProgress: Equatable, Sendable {
    case uploadingAudio
    case processingAudio
    case preparingPhotos
    case analyzing(model: String)
}

enum GeminiError: LocalizedError, Sendable {
    case missingAPIKey
    case audioMissing
    case http(status: Int, message: String)
    case uploadFailed(String)
    case fileProcessingFailed
    case fileProcessingTimeout
    case modelUnavailable(model: String, message: String)
    case blocked(reason: String)
    case emptyResponse
    case invalidResponse(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return L("ai.error.no_key")
        case .audioMissing:
            return L("ai.error.audio_missing")
        case let .http(status, message):
            if status == 400 && message.localizedCaseInsensitiveContains("api key") {
                return L("ai.error.bad_key")
            }
            if status == 429 {
                return L("ai.error.quota")
            }
            return LF("ai.error.http", status, message)
        case let .uploadFailed(message):
            return LF("ai.error.upload", message)
        case .fileProcessingFailed:
            return L("ai.error.processing")
        case .fileProcessingTimeout:
            return L("ai.error.timeout")
        case let .modelUnavailable(model, _):
            return LF("ai.error.model", model)
        case let .blocked(reason):
            return LF("ai.error.blocked", reason)
        case .emptyResponse:
            return L("ai.error.empty")
        case let .invalidResponse(detail):
            return LF("ai.error.invalid", detail)
        }
    }
}

/// Talks to the Gemini REST API with URLSession only.
///
/// The audio always goes through the Files API (resumable upload), because a direct
/// request is limited to 20 MB in total and a long lecture can exceed that. Whiteboard
/// photos are downscaled and sent inline, keeping the request well below that limit.
actor GeminiClient {
    private struct RemoteFile: Decodable, Sendable {
        let name: String
        let uri: String
        let mimeType: String?
        let state: String?
    }

    private struct UploadEnvelope: Decodable {
        let file: RemoteFile
    }

    private static let host = "https://generativelanguage.googleapis.com"
    private static let inlinePhotoBudget = 11 * 1024 * 1024
    private static let maxPhotos = 30

    private let apiKey: String
    private let session: URLSession

    init(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 300
        configuration.timeoutIntervalForResource = 1800
        configuration.waitsForConnectivity = true
        self.session = URLSession(configuration: configuration)
    }

    func summarize(
        _ payload: GeminiLecturePayload,
        preferredModel: String,
        progress: @escaping @Sendable (GeminiProgress) async -> Void
    ) async throws -> (summary: AISummary, model: String) {
        guard !apiKey.isEmpty else { throw GeminiError.missingAPIKey }
        guard FileManager.default.fileExists(atPath: payload.audioURL.path(percentEncoded: false)) else {
            throw GeminiError.audioMissing
        }

        await progress(.uploadingAudio)
        let uploaded = try await uploadFile(at: payload.audioURL, mimeType: payload.audioMimeType, displayName: "hissa-lecture-audio")

        await progress(.processingAudio)
        let active: RemoteFile
        do {
            active = try await waitUntilActive(uploaded)
        } catch {
            await deleteFile(named: uploaded.name)
            throw error
        }

        await progress(.preparingPhotos)
        let photoParts = preparePhotoParts(payload.photos)

        let trimmedPreferred = preferredModel.trimmingCharacters(in: .whitespacesAndNewlines)
        var models = [trimmedPreferred.isEmpty ? SettingsKeys.defaultModel : trimmedPreferred]
        if models[0] != SettingsKeys.fallbackModel {
            models.append(SettingsKeys.fallbackModel)
        }

        var lastError: Error = GeminiError.emptyResponse
        for model in models {
            await progress(.analyzing(model: model))
            do {
                let summary = try await generate(
                    model: model,
                    fileURI: active.uri,
                    mimeType: active.mimeType ?? payload.audioMimeType,
                    photoParts: photoParts,
                    payload: payload
                )
                await deleteFile(named: active.name)
                return (summary, model)
            } catch let error as GeminiError {
                if case .modelUnavailable = error {
                    lastError = error
                    continue
                }
                await deleteFile(named: active.name)
                throw error
            } catch {
                await deleteFile(named: active.name)
                throw error
            }
        }
        await deleteFile(named: active.name)
        throw lastError
    }

    // MARK: - Files API

    private func uploadFile(at url: URL, mimeType: String, displayName: String) async throws -> RemoteFile {
        let size = FileStore.fileSize(url)
        guard size > 0, let startURL = URL(string: "\(Self.host)/upload/v1beta/files") else {
            throw GeminiError.audioMissing
        }

        var start = URLRequest(url: startURL)
        start.httpMethod = "POST"
        start.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        start.setValue("resumable", forHTTPHeaderField: "X-Goog-Upload-Protocol")
        start.setValue("start", forHTTPHeaderField: "X-Goog-Upload-Command")
        start.setValue(String(size), forHTTPHeaderField: "X-Goog-Upload-Header-Content-Length")
        start.setValue(mimeType, forHTTPHeaderField: "X-Goog-Upload-Header-Content-Type")
        start.setValue("application/json", forHTTPHeaderField: "Content-Type")
        start.httpBody = try JSONSerialization.data(withJSONObject: ["file": ["display_name": displayName]])

        let (startData, startResponse) = try await session.data(for: start)
        let startHTTP = try Self.validate(startResponse, data: startData)
        guard
            let uploadURLString = startHTTP.value(forHTTPHeaderField: "x-goog-upload-url"),
            let uploadURL = URL(string: uploadURLString)
        else {
            throw GeminiError.uploadFailed("missing upload URL")
        }

        var upload = URLRequest(url: uploadURL)
        upload.httpMethod = "POST"
        upload.setValue(String(size), forHTTPHeaderField: "Content-Length")
        upload.setValue("0", forHTTPHeaderField: "X-Goog-Upload-Offset")
        upload.setValue("upload, finalize", forHTTPHeaderField: "X-Goog-Upload-Command")

        let (uploadData, uploadResponse) = try await session.upload(for: upload, fromFile: url)
        _ = try Self.validate(uploadResponse, data: uploadData)
        do {
            return try JSONDecoder().decode(UploadEnvelope.self, from: uploadData).file
        } catch {
            throw GeminiError.uploadFailed(error.localizedDescription)
        }
    }

    private func waitUntilActive(_ file: RemoteFile) async throws -> RemoteFile {
        var current = file
        for _ in 0..<150 {
            switch (current.state ?? "").uppercased() {
            case "ACTIVE":
                return current
            case "FAILED":
                throw GeminiError.fileProcessingFailed
            default:
                try await Task.sleep(for: .seconds(2))
                current = try await fetchFile(named: current.name)
            }
        }
        throw GeminiError.fileProcessingTimeout
    }

    private func fetchFile(named name: String) async throws -> RemoteFile {
        guard let url = URL(string: "\(Self.host)/v1beta/\(name)") else {
            throw GeminiError.invalidResponse(name)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let (data, response) = try await session.data(for: request)
        _ = try Self.validate(response, data: data)
        do {
            return try JSONDecoder().decode(RemoteFile.self, from: data)
        } catch {
            throw GeminiError.invalidResponse(error.localizedDescription)
        }
    }

    private func deleteFile(named name: String) async {
        guard let url = URL(string: "\(Self.host)/v1beta/\(name)") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        _ = try? await session.data(for: request)
    }

    // MARK: - Photos

    private func preparePhotoParts(_ photos: [GeminiPhotoInput]) -> [[String: Any]] {
        var parts: [[String: Any]] = []
        var budget = Self.inlinePhotoBudget
        for photo in photos.prefix(Self.maxPhotos) {
            guard let jpeg = ImageProcessing.downscaledJPEG(fileURL: photo.url, maxPixel: 1280, quality: 0.62) else { continue }
            let encoded = jpeg.base64EncodedString()
            let size = encoded.utf8.count
            if size > budget { break }
            budget -= size
            let label = "Photo #\(photo.number), captured at \(TimeFormat.clock(photo.timestamp)) (\(Int(photo.timestamp.rounded())) seconds from the start of the recording):"
            parts.append(["text": label])
            parts.append(["inline_data": ["mime_type": "image/jpeg", "data": encoded]])
        }
        return parts
    }

    // MARK: - generateContent

    private func generate(
        model: String,
        fileURI: String,
        mimeType: String,
        photoParts: [[String: Any]],
        payload: GeminiLecturePayload
    ) async throws -> AISummary {
        var parts: [[String: Any]] = [["text": Self.prompt(for: payload, includedPhotos: photoParts.count / 2)]]
        parts.append(["file_data": ["mime_type": mimeType, "file_uri": fileURI]])
        parts.append(contentsOf: photoParts)

        let contents: [[String: Any]] = [["role": "user", "parts": parts]]
        let withConfig: [String: Any] = [
            "contents": contents,
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.4
            ]
        ]

        do {
            return try await send(body: withConfig, model: model)
        } catch GeminiError.http(let status, let message) where status == 400 && Self.isGenerationConfigError(message) {
            // Older or newer API revisions may reject the JSON-mode field; the prompt alone still asks for JSON.
            let plain: [String: Any] = ["contents": contents]
            return try await send(body: plain, model: model)
        }
    }

    private func send(body: [String: Any], model: String) async throws -> AISummary {
        let encodedModel = model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
        guard let url = URL(string: "\(Self.host)/v1beta/models/\(encodedModel):generateContent") else {
            throw GeminiError.modelUnavailable(model: model, message: "invalid model name")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GeminiError.invalidResponse("no HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = Self.errorMessage(from: data)
            if Self.isModelUnavailable(status: http.statusCode, message: message) {
                throw GeminiError.modelUnavailable(model: model, message: message)
            }
            throw GeminiError.http(status: http.statusCode, message: message)
        }
        return try Self.parseSummary(from: data)
    }

    // MARK: - Helpers

    private static func validate(_ response: URLResponse, data: Data) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else {
            throw GeminiError.invalidResponse("no HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GeminiError.http(status: http.statusCode, message: errorMessage(from: data))
        }
        return http
    }

    private static func errorMessage(from data: Data) -> String {
        if
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let error = json["error"] as? [String: Any],
            let message = error["message"] as? String
        {
            return message
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        return String(text.prefix(300))
    }

    private static func isModelUnavailable(status: Int, message: String) -> Bool {
        if status == 404 { return true }
        guard status == 400 || status == 403 else { return false }
        let lower = message.lowercased()
        guard lower.contains("model") else { return false }
        let hints = ["not found", "not supported", "not available", "no longer", "deprecated", "access", "unsupported"]
        return hints.contains { lower.contains($0) }
    }

    private static func isGenerationConfigError(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("generation_config") || lower.contains("generationconfig")
            || lower.contains("response_mime_type") || lower.contains("responsemimetype")
            || lower.contains("unknown name")
    }

    private static func parseSummary(from data: Data) throws -> AISummary {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GeminiError.invalidResponse("not JSON")
        }
        if let feedback = json["promptFeedback"] as? [String: Any], let reason = feedback["blockReason"] as? String {
            throw GeminiError.blocked(reason: reason)
        }
        guard let candidates = json["candidates"] as? [[String: Any]], let first = candidates.first else {
            throw GeminiError.emptyResponse
        }
        let content = first["content"] as? [String: Any]
        let parts = content?["parts"] as? [[String: Any]] ?? []
        let text = parts
            .filter { ($0["thought"] as? Bool) != true }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else {
            if let reason = first["finishReason"] as? String, reason != "STOP" {
                throw GeminiError.blocked(reason: reason)
            }
            throw GeminiError.emptyResponse
        }
        return try AISummary.decodeLenient(from: text)
    }

    private static func prompt(for payload: GeminiLecturePayload, includedPhotos: Int) -> String {
        let languageInstruction = payload.outputLanguage == "ar"
            ? "Write every text value in clear Modern Standard Arabic that a university student understands easily. Keep scientific and technical terms in their original language in parentheses after the Arabic term when helpful."
            : "Write every text value in clear, simple English."

        return """
        You are an expert academic assistant helping a university student review a lecture.

        Attached: the full audio recording of a lecture from the course "\(payload.courseName)", titled "\(payload.lectureTitle)", lasting \(TimeFormat.clock(payload.duration)). \(includedPhotos > 0 ? "After the audio there are \(includedPhotos) numbered photos of the whiteboard or slides that the student took during the lecture. Each photo is preceded by a line giving its number and the exact moment it was captured in the recording." : "No photos were captured for this lecture.")

        \(languageInstruction)

        Respond with JSON only, no Markdown and no extra text, using exactly this shape:
        {
          "essence": "string",
          "keyPoints": ["string"],
          "examHints": [{"text": "string", "timestampSeconds": 0}],
          "assignments": ["string"],
          "photoInsights": [{"photoNumber": 1, "title": "string", "explanation": "string"}]
        }

        Rules:
        - essence: the core of the lecture in 3 to 5 sentences.
        - keyPoints: 4 to 10 short, concrete points covering the main ideas in the order they were taught.
        - examHints: everything the lecturer said is important, will be on the exam or a quiz, repeated with emphasis, or asked students to memorize. Set timestampSeconds to the approximate second from the start of the recording where it was said, or null if unsure. Use an empty array if there are none.
        - assignments: homework, deadlines, readings, projects or announcements that were mentioned. Use an empty array if there are none.
        - photoInsights: one item for every attached photo, using its number. Explain what the photo shows and connect it to what the lecturer was explaining around that moment.
        - Only use information that is actually in the recording or the photos. Do not invent anything. If parts of the audio are unclear, say so briefly in essence.
        """
    }
}
