import WidgetKit
import SwiftUI

// MARK: - Widget Entry

struct EmberWidgetEntry: TimelineEntry {
    let date: Date
    let card: WidgetCard?
}

struct WidgetCard: Codable {
    let id: String
    let content: String
    let tags: [String]
    let createdAt: Date

    var shortContent: String {
        let limit = 40
        if content.count <= limit { return content }
        return String(content.prefix(limit)) + "…"
    }

    var relativeDate: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: createdAt, relativeTo: Date())
    }
}

// MARK: - Timeline Provider

struct EmberWidgetProvider: TimelineProvider {
    // Base URL — replace with your production backend URL
    private let baseURL = "http://localhost:3000"

    func placeholder(in context: Context) -> EmberWidgetEntry {
        EmberWidgetEntry(
            date: Date(),
            card: WidgetCard(
                id: "placeholder",
                content: "Every great idea starts with a conversation.",
                tags: ["inspiration"],
                createdAt: Date().addingTimeInterval(-60 * 60 * 24 * 7)
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (EmberWidgetEntry) -> Void) {
        Task {
            let card = await fetchRandomCard()
            completion(EmberWidgetEntry(date: Date(), card: card))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EmberWidgetEntry>) -> Void) {
        Task {
            let card = await fetchRandomCard()
            let entry = EmberWidgetEntry(date: Date(), card: card)

            // Refresh every 24 hours
            let nextUpdate = Calendar.current.date(byAdding: .hour, value: 24, to: Date()) ?? Date()
            let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
            completion(timeline)
        }
    }

    private func fetchRandomCard() async -> WidgetCard? {
        guard let url = URL(string: "\(baseURL)/api/v1/cards/random") else { return nil }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoder = JSONDecoder()
            let fmt = ISO8601DateFormatter()
            fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            decoder.dateDecodingStrategy = .custom { dec in
                let container = try dec.singleValueContainer()
                let str = try container.decode(String.self)
                if let date = fmt.date(from: str) { return date }
                let fmt2 = ISO8601DateFormatter()
                if let date = fmt2.date(from: str) { return date }
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode date")
            }

            struct Response: Codable {
                struct Card: Codable {
                    let id: String
                    let content: String
                    let tags: [String]
                    let createdAt: Date
                    enum CodingKeys: String, CodingKey {
                        case id, content, tags
                        case createdAt = "created_at"
                    }
                }
                let card: Card
            }

            let response = try decoder.decode(Response.self, from: data)
            return WidgetCard(
                id: response.card.id,
                content: response.card.content,
                tags: response.card.tags,
                createdAt: response.card.createdAt
            )
        } catch {
            return nil
        }
    }
}

// MARK: - Widget View

struct EmberWidgetEntryView: View {
    var entry: EmberWidgetEntry

    var body: some View {
        if let card = entry.card {
            CardWidgetView(card: card)
        } else {
            EmptyWidgetView()
        }
    }
}

struct CardWidgetView: View {
    let card: WidgetCard

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "flame.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Text("Ember")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.orange)
                Spacer()
                Text(card.relativeDate)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(card.content)
                .font(.system(size: 14, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(4)
                .multilineTextAlignment(.leading)

            Spacer()

            if let firstTag = card.tags.first {
                Text(firstTag)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(.systemFill))
                    .clipShape(Capsule())
            }
        }
        .padding(14)
        .containerBackground(.background, for: .widget)
    }
}

struct EmptyWidgetView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "flame")
                .font(.title2)
                .foregroundStyle(.orange)
            Text("No insights yet")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .containerBackground(.background, for: .widget)
    }
}

// MARK: - Widget Configuration

struct EmberWidget: Widget {
    let kind: String = "EmberWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EmberWidgetProvider()) { entry in
            EmberWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Ember")
        .description("A random insight from your conversations, resurfaced daily.")
        .supportedFamilies([.accessoryRectangular, .systemSmall])
    }
}

// MARK: - Preview

#Preview(as: .systemSmall) {
    EmberWidget()
} timeline: {
    EmberWidgetEntry(
        date: Date(),
        card: WidgetCard(
            id: "1",
            content: "好的产品不是功能堆积，而是减法的艺术。",
            tags: ["产品", "设计"],
            createdAt: Date().addingTimeInterval(-60 * 60 * 24 * 21)
        )
    )
    EmberWidgetEntry(date: Date(), card: nil)
}
