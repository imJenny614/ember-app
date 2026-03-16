import SwiftUI

struct HomeView: View {
    @StateObject private var recorder = AudioRecorder()
    @State private var recentCards: [InsightCard] = []
    @State private var showCardList = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()

                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Text("Ember")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                        Spacer()
                        Button {
                            showCardList = true
                        } label: {
                            Image(systemName: "square.stack.fill")
                                .font(.title2)
                                .foregroundStyle(.primary)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 8)

                    Spacer()

                    // Central recording area
                    RecordingButtonArea(recorder: recorder)

                    Spacer()

                    // Recent cards preview
                    if !recentCards.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Recent insights")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 24)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(recentCards.prefix(3)) { card in
                                        NavigationLink(destination: CardDetailView(card: card)) {
                                            MiniCardView(card: card)
                                        }
                                    }
                                }
                                .padding(.horizontal, 24)
                            }
                        }
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(isPresented: $showCardList) {
                CardListView()
            }
            .alert("Error", isPresented: $showError) {
                Button("OK", role: .cancel) {
                    recorder.reset()
                }
            } message: {
                Text(errorMessage)
            }
            .onChange(of: recorder.state) { _, newState in
                if case .error(let msg) = newState {
                    errorMessage = msg
                    showError = true
                }
                if case .done = newState {
                    Task { await loadRecentCards() }
                }
            }
            .task {
                await loadRecentCards()
            }
        }
    }

    private func loadRecentCards() async {
        do {
            recentCards = try await APIClient.shared.fetchCards()
        } catch {
            // Silently fail on home view; cards section just stays hidden
        }
    }
}

// MARK: - Recording Button Area

struct RecordingButtonArea: View {
    @ObservedObject var recorder: AudioRecorder

    var body: some View {
        VStack(spacing: 24) {
            switch recorder.state {
            case .idle:
                IdleButtonView {
                    Task { await recorder.startRecording() }
                }

            case .recording:
                RecordingView(recorder: recorder) {
                    recorder.stopRecording()
                }

            case .uploading:
                StatusView(icon: "arrow.up.circle", label: "Uploading…", color: .blue)

            case .processing:
                StatusView(icon: "wand.and.stars", label: "Extracting insights…", color: .purple)

            case .done(let cards):
                DoneView(cards: cards) {
                    recorder.reset()
                }

            case .error:
                IdleButtonView {
                    Task { await recorder.startRecording() }
                }
            }
        }
    }
}

// MARK: - Idle Button

struct IdleButtonView: View {
    let action: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Button(action: action) {
                ZStack {
                    Circle()
                        .fill(Color.primary)
                        .frame(width: 96, height: 96)
                    Image(systemName: "mic.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color(.systemBackground))
                }
            }
            .buttonStyle(.plain)

            Text("Tap to record")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Status View

struct StatusView: View {
    let icon: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(color)
                .symbolEffect(.pulse)
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Done View

struct DoneView: View {
    let cards: [InsightCard]
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)

            Text(cards.isEmpty ? "No new insights extracted" : "\(cards.count) insight\(cards.count == 1 ? "" : "s") captured")
                .font(.headline)

            Button("Done", action: onDismiss)
                .buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Mini Card

struct MiniCardView: View {
    let card: InsightCard

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(card.shortContent)
                .font(.footnote)
                .foregroundStyle(.primary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)

            Text(card.relativeCreatedDate)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(width: 160, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
