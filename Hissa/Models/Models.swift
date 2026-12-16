import Foundation
import SwiftData

@Model
final class Course {
    @Attribute(.unique) var id: UUID
    var name: String
    var colorIndex: Int
    var symbol: String
    var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \Lecture.course)
    var lectures: [Lecture] = []

    init(id: UUID = UUID(), name: String, colorIndex: Int, symbol: String, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.colorIndex = colorIndex
        self.symbol = symbol
        self.createdAt = createdAt
    }

    var totalDuration: TimeInterval {
        lectures.reduce(0) { $0 + $1.duration }
    }

    var lastActivity: Date {
        lectures.map(\.createdAt).max() ?? createdAt
    }
}

@Model
final class Lecture {
    @Attribute(.unique) var id: UUID
    var title: String
    var createdAt: Date
    var duration: TimeInterval
    var audioFileName: String
    var waveform: [Float] = []
    var summaryData: Data?
    var summaryModel: String?
    var summaryDate: Date?
    var course: Course?
    @Relationship(deleteRule: .cascade, inverse: \LecturePhoto.lecture)
    var photos: [LecturePhoto] = []
    @Relationship(deleteRule: .cascade, inverse: \LectureMarker.lecture)
    var markers: [LectureMarker] = []

    init(id: UUID, title: String, createdAt: Date = .now, duration: TimeInterval, audioFileName: String) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.duration = duration
        self.audioFileName = audioFileName
    }

    var audioURL: URL {
        FileStore.directory(for: id).appending(path: audioFileName, directoryHint: .notDirectory)
    }

    var sortedPhotos: [LecturePhoto] {
        photos.sorted { $0.timestamp < $1.timestamp }
    }

    var sortedMarkers: [LectureMarker] {
        markers.sorted { $0.timestamp < $1.timestamp }
    }

    var summary: AISummary? {
        guard let summaryData else { return nil }
        return try? JSONDecoder().decode(AISummary.self, from: summaryData)
    }

    func photoURL(_ photo: LecturePhoto) -> URL {
        FileStore.photoURL(lectureID: id, fileName: photo.fileName)
    }
}

@Model
final class LecturePhoto {
    @Attribute(.unique) var id: UUID
    var timestamp: TimeInterval
    var fileName: String
    var lecture: Lecture?

    init(id: UUID = UUID(), timestamp: TimeInterval, fileName: String) {
        self.id = id
        self.timestamp = timestamp
        self.fileName = fileName
    }
}

@Model
final class LectureMarker {
    @Attribute(.unique) var id: UUID
    var timestamp: TimeInterval
    var createdAt: Date
    var lecture: Lecture?

    init(id: UUID = UUID(), timestamp: TimeInterval, createdAt: Date = .now) {
        self.id = id
        self.timestamp = timestamp
        self.createdAt = createdAt
    }
}
