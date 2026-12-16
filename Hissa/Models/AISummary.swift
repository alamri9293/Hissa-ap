import Foundation

/// The structured result returned by Gemini for one lecture.
struct AISummary: Codable, Sendable, Equatable {
    struct ExamHint: Codable, Sendable, Equatable, Hashable {
        var text: String
        var timestampSeconds: Double?

        enum CodingKeys: String, CodingKey {
            case text, timestampSeconds
        }
    }

    struct PhotoInsight: Codable, Sendable, Equatable, Hashable {
        var photoNumber: Int
        var title: String
        var explanation: String

        enum CodingKeys: String, CodingKey {
            case photoNumber, title, explanation
        }
    }

    var essence: String
    var keyPoints: [String]
    var examHints: [ExamHint]
    var assignments: [String]
    var photoInsights: [PhotoInsight]

    enum CodingKeys: String, CodingKey {
        case essence, keyPoints, examHints, assignments, photoInsights
    }
}

extension AISummary {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        essence = (try? container.decodeIfPresent(String.self, forKey: .essence)) ?? ""
        keyPoints = (try? container.decodeIfPresent([String].self, forKey: .keyPoints)) ?? []
        examHints = (try? container.decodeIfPresent([ExamHint].self, forKey: .examHints)) ?? []
        assignments = (try? container.decodeIfPresent([String].self, forKey: .assignments)) ?? []
        photoInsights = (try? container.decodeIfPresent([PhotoInsight].self, forKey: .photoInsights)) ?? []
    }

    var isEmpty: Bool {
        essence.isEmpty && keyPoints.isEmpty && examHints.isEmpty && assignments.isEmpty && photoInsights.isEmpty
    }

    /// Decodes JSON even when the model wraps it in a Markdown code fence or adds stray text.
    static func decodeLenient(from text: String) throws -> AISummary {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end {
            cleaned = String(cleaned[start...end])
        }
        guard let data = cleaned.data(using: .utf8) else {
            throw GeminiError.invalidResponse("UTF-8")
        }
        let summary: AISummary
        do {
            summary = try JSONDecoder().decode(AISummary.self, from: data)
        } catch {
            throw GeminiError.invalidResponse(error.localizedDescription)
        }
        if summary.isEmpty {
            throw GeminiError.emptyResponse
        }
        return summary
    }
}

extension AISummary.ExamHint {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = (try? container.decodeIfPresent(String.self, forKey: .text)) ?? ""
        if let number = try? container.decodeIfPresent(Double.self, forKey: .timestampSeconds) {
            timestampSeconds = number
        } else if let string = try? container.decodeIfPresent(String.self, forKey: .timestampSeconds) {
            timestampSeconds = AISummary.ExamHint.parseTimestamp(string)
        } else {
            timestampSeconds = nil
        }
    }

    /// Accepts "754", "12:34" or "1:02:03".
    static func parseTimestamp(_ string: String) -> Double? {
        let trimmed = string.trimmingCharacters(in: .whitespaces)
        if let value = Double(trimmed) { return value }
        let pieces = trimmed.split(separator: ":").compactMap { Double($0) }
        guard !pieces.isEmpty, pieces.count <= 3 else { return nil }
        return pieces.reduce(0) { $0 * 60 + $1 }
    }
}

extension AISummary.PhotoInsight {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let number = try? container.decodeIfPresent(Int.self, forKey: .photoNumber) {
            photoNumber = number
        } else if let double = try? container.decodeIfPresent(Double.self, forKey: .photoNumber) {
            photoNumber = Int(double)
        } else if let string = try? container.decodeIfPresent(String.self, forKey: .photoNumber) {
            photoNumber = Int(string.filter(\.isNumber)) ?? 0
        } else {
            photoNumber = 0
        }
        title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? ""
        explanation = (try? container.decodeIfPresent(String.self, forKey: .explanation)) ?? ""
    }
}
