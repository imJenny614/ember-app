import Foundation

enum APIError: Error, LocalizedError {
    case invalidURL
    case noData
    case serverError(Int, String)
    case decodingError(Error)
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL"
        case .noData: return "No data received"
        case .serverError(let code, let msg): return "Server error \(code): \(msg)"
        case .decodingError(let err): return "Decoding error: \(err.localizedDescription)"
        case .networkError(let err): return err.localizedDescription
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    // Update this to your backend URL
    private let baseURL: String = {
        if let url = Bundle.main.object(forInfoDictionaryKey: "BackendURL") as? String {
            return url
        }
        return "http://localhost:3000"
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            if let date = fmt.date(from: str) { return date }
            // Fallback without fractional seconds
            let fmt2 = ISO8601DateFormatter()
            if let date = fmt2.date(from: str) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode date: \(str)")
        }
        return d
    }()

    private init() {}

    // MARK: - Upload Recording

    func uploadRecording(fileURL: URL, durationSec: Int? = nil, locationHint: String? = nil) async throws -> RecordingUploadResponse {
        guard let url = URL(string: "\(baseURL)/api/v1/recordings") else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()

        // Audio file part
        let audioData = try Data(contentsOf: fileURL)
        let filename = fileURL.lastPathComponent
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"audio\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/m4a\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n".data(using: .utf8)!)

        if let duration = durationSec {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"duration_sec\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(duration)\r\n".data(using: .utf8)!)
        }

        if let hint = locationHint {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"location_hint\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(hint)\r\n".data(using: .utf8)!)
        }

        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        return try await performRequest(request, as: RecordingUploadResponse.self)
    }

    // MARK: - Polling recording status

    func pollRecordingStatus(recordingId: UUID) async throws -> RecordingStatusResponse {
        guard let url = URL(string: "\(baseURL)/api/v1/recordings/\(recordingId.uuidString)/status") else {
            throw APIError.invalidURL
        }
        let request = URLRequest(url: url)
        return try await performRequest(request, as: RecordingStatusResponse.self)
    }

    // MARK: - Cards

    func fetchCards(tag: String? = nil) async throws -> [InsightCard] {
        var urlString = "\(baseURL)/api/v1/cards"
        if let tag = tag {
            urlString += "?tag=\(tag.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? tag)"
        }
        guard let url = URL(string: urlString) else { throw APIError.invalidURL }
        let request = URLRequest(url: url)
        let response = try await performRequest(request, as: InsightCardResponse.self)
        return response.cards
    }

    func fetchRandomCard() async throws -> InsightCard {
        guard let url = URL(string: "\(baseURL)/api/v1/cards/random") else {
            throw APIError.invalidURL
        }
        let request = URLRequest(url: url)
        let response = try await performRequest(request, as: SingleCardResponse.self)
        return response.card
    }

    func fetchCard(id: UUID) async throws -> InsightCard {
        guard let url = URL(string: "\(baseURL)/api/v1/cards/\(id.uuidString)") else {
            throw APIError.invalidURL
        }
        let request = URLRequest(url: url)
        let response = try await performRequest(request, as: SingleCardResponse.self)
        return response.card
    }

    // MARK: - Generic request

    private func performRequest<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.noData }

            guard (200...299).contains(http.statusCode) else {
                let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
                throw APIError.serverError(http.statusCode, msg)
            }

            do {
                return try decoder.decode(T.self, from: data)
            } catch {
                throw APIError.decodingError(error)
            }
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.networkError(error)
        }
    }
}
