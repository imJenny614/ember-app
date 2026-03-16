import SwiftUI

struct CardListView: View {
    @State private var cards: [InsightCard] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedTag: String?

    var allTags: [String] {
        let tagSet = Set(cards.flatMap { $0.tags })
        return Array(tagSet).sorted()
    }

    var filteredCards: [InsightCard] {
        guard let tag = selectedTag else { return cards }
        return cards.filter { $0.tags.contains(tag) }
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if let error = errorMessage {
                ContentUnavailableView(
                    "Could not load cards",
                    systemImage: "exclamationmark.triangle",
                    description: Text(error)
                )
            } else if cards.isEmpty {
                ContentUnavailableView(
                    "No insights yet",
                    systemImage: "sparkles",
                    description: Text("Record a conversation to generate your first insight cards.")
                )
            } else {
                VStack(spacing: 0) {
                    // Tag filter chips
                    if !allTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                TagChip(label: "All", isSelected: selectedTag == nil) {
                                    selectedTag = nil
                                }
                                ForEach(allTags, id: \.self) { tag in
                                    TagChip(label: tag, isSelected: selectedTag == tag) {
                                        selectedTag = selectedTag == tag ? nil : tag
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                        Divider()
                    }

                    // Card list
                    List(filteredCards) { card in
                        NavigationLink(destination: CardDetailView(card: card)) {
                            CardRowView(card: card)
                        }
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    }
                    .listStyle(.plain)
                }
            }
        }
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.large)
        .task { await loadCards() }
        .refreshable { await loadCards() }
    }

    private func loadCards() async {
        isLoading = true
        errorMessage = nil
        do {
            cards = try await APIClient.shared.fetchCards()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Card Row

struct CardRowView: View {
    let card: InsightCard

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(card.content)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(4)
                .multilineTextAlignment(.leading)

            HStack(spacing: 6) {
                ForEach(card.tags.prefix(3), id: \.self) { tag in
                    Text(tag)
                        .font(.caption2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(Capsule())
                }
                Spacer()
                Text(card.relativeCreatedDate)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Tag Chip

struct TagChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(isSelected ? Color.primary : Color(.tertiarySystemFill))
                .foregroundStyle(isSelected ? Color(.systemBackground) : Color.primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
