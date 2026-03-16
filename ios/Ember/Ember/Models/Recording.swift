import Foundation

struct Recording: Identifiable, Codable {
    let id: UUID
    let audioUrl: String
    let transcript: String?
    let durationSec: Int?
    let locationHint: String?
    let createdAt: Date
    let processedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case audioUrl = "audio_url"
        case transcript
        case durationSec = "duration_sec"
        case locationHint = "location_hint"
        case createdAt = "created_at"
        case processedAt = "processed_at"
    }
}

struct RecordingUploadResponse: Codable {
    let recordingId: UUID
    let status: String

    enum CodingKeys: String, CodingKey {
        case recordingId = "recording_id"
        case status
    }
}

struct RecordingStatusResponse: Codable {
    let recordingId: UUID
    let status: String
    let processedAt: Date?

    enum CodingKeys: String, CodingKey {
        case recordingId = "recording_id"
        case status
        case processedAt = "processed_at"
    }

    var isDone: Bool { status == "done" }
}
