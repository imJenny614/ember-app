import AVFoundation
import Combine

enum RecordingState {
    case idle
    case recording
    case uploading
    case processing(recordingId: UUID)
    case done(cards: [InsightCard])
    case error(String)
}

@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    @Published var state: RecordingState = .idle
    @Published var elapsedSeconds: Int = 0
    @Published var meteringLevel: Float = 0

    private var audioRecorder: AVAudioRecorder?
    private var timer: Timer?
    private var meteringTimer: Timer?
    private var currentFileURL: URL?
    private var recordingStart: Date?

    // MARK: - Permissions

    func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: - Start Recording

    func startRecording() async {
        let granted = await requestPermission()
        guard granted else {
            state = .error("Microphone permission denied")
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
        } catch {
            state = .error("Audio session error: \(error.localizedDescription)")
            return
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")
        currentFileURL = url

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]

        do {
            audioRecorder = try AVAudioRecorder(url: url, settings: settings)
            audioRecorder?.delegate = self
            audioRecorder?.isMeteringEnabled = true
            audioRecorder?.record()
        } catch {
            state = .error("Failed to start recording: \(error.localizedDescription)")
            return
        }

        recordingStart = Date()
        elapsedSeconds = 0
        state = .recording

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.elapsedSeconds += 1 }
        }
        meteringTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateMeteringLevel() }
        }
    }

    // MARK: - Stop Recording

    func stopRecording() {
        guard case .recording = state else { return }

        audioRecorder?.stop()
        timer?.invalidate(); timer = nil
        meteringTimer?.invalidate(); meteringTimer = nil

        let duration = Int(Date().timeIntervalSince(recordingStart ?? Date()))

        guard let fileURL = currentFileURL else {
            state = .error("No recording file found")
            return
        }

        state = .uploading
        Task {
            await uploadRecording(fileURL: fileURL, duration: duration)
        }
    }

    // MARK: - Upload & Poll

    private func uploadRecording(fileURL: URL, duration: Int) async {
        do {
            let response = try await APIClient.shared.uploadRecording(
                fileURL: fileURL,
                durationSec: duration
            )
            state = .processing(recordingId: response.recordingId)
            await pollUntilDone(recordingId: response.recordingId)
        } catch {
            state = .error("Upload failed: \(error.localizedDescription)")
        }
    }

    private func pollUntilDone(recordingId: UUID) async {
        var attempts = 0
        let maxAttempts = 60  // 5 minutes at 5s intervals

        while attempts < maxAttempts {
            try? await Task.sleep(nanoseconds: 5_000_000_000)  // 5s

            do {
                let status = try await APIClient.shared.pollRecordingStatus(recordingId: recordingId)
                if status.isDone {
                    let cards = try await APIClient.shared.fetchCards()
                    let recentCards = cards.filter {
                        $0.sourceRecordingId == recordingId
                    }
                    state = .done(cards: recentCards)
                    return
                }
            } catch {
                // Continue polling on error
            }
            attempts += 1
        }

        state = .error("Processing timed out. Check back later for your cards.")
    }

    // MARK: - Helpers

    private func updateMeteringLevel() {
        audioRecorder?.updateMeters()
        let power = audioRecorder?.averagePower(forChannel: 0) ?? -60
        // Normalize -60...0 dB to 0...1
        meteringLevel = max(0, min(1, (power + 60) / 60))
    }

    func reset() {
        state = .idle
        elapsedSeconds = 0
        meteringLevel = 0
        currentFileURL = nil
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            Task { @MainActor in
                self.state = .error("Recording failed")
            }
        }
    }
}
