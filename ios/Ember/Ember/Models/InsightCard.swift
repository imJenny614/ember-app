import Foundation

struct InsightCard: Identifiable, Codable, Hashable {
    let id: UUID
    let content: String
    let tags: [String]
    let sourceRecordingId: UUID?
    let createdAt: Date
    let lastSurfacedAt: Date?
    let surfaceCount: Int

    enum CodingKeys: String, CodingKey {
        case id
        case content
        case tags
        case sourceRecordingId = "source_recording_id"
        case createdAt = "created_at"
        case lastSurfacedAt = "last_surfaced_at"
        case surfaceCount = "surface_count"
    }

    var relativeCreatedDate: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: createdAt, relativeTo: Date())
    }

    var shortContent: String {
        let limit = 40
        if content.count <= limit { return content }
        return String(content.prefix(limit)) + "…"
    }
}

struct InsightCardResponse: Codable {
    let cards: [InsightCard]
}

struct SingleCardResponse: Codable {
    let card: InsightCard
}
