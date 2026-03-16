import SwiftUI

struct RecordingView: View {
    @ObservedObject var recorder: AudioRecorder
    let onStop: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            // Waveform visualizer
            WaveformView(level: recorder.meteringLevel)
                .frame(height: 60)
                .padding(.horizontal, 40)

            // Timer
            Text(formattedTime(recorder.elapsedSeconds))
                .font(.system(size: 42, weight: .thin, design: .monospaced))
                .foregroundStyle(.primary)

            // Stop button
            Button(action: onStop) {
                ZStack {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 72, height: 72)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.white)
                        .frame(width: 28, height: 28)
                }
            }
            .buttonStyle(.plain)

            Text("Tap to stop")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func formattedTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - Waveform

struct WaveformView: View {
    let level: Float

    private let barCount = 25

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 3) {
                ForEach(0..<barCount, id: \.self) { i in
                    WaveBar(index: i, barCount: barCount, level: level)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

struct WaveBar: View {
    let index: Int
    let barCount: Int
    let level: Float

    @State private var phase: Double = 0

    var body: some View {
        let center = barCount / 2
        let distFromCenter = abs(index - center)
        let normalizedDist = Double(distFromCenter) / Double(center)

        // Height based on level + sinusoidal phase
        let baseHeight = 0.15 + Double(level) * 0.7
        let wave = sin(phase + normalizedDist * .pi) * 0.3 * Double(level)
        let height = max(0.08, min(1.0, baseHeight + wave))

        Rectangle()
            .fill(Color.red.opacity(0.8))
            .clipShape(Capsule())
            .scaleEffect(y: height, anchor: .center)
            .animation(.easeInOut(duration: 0.15), value: level)
            .onAppear {
                withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                    phase = .pi * 2
                }
            }
    }
}
