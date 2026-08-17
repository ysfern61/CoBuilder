//
//  APIClient.swift
//  Belge Üretim Asistanı — Backend (FastAPI/server.py) ile iletişim katmanı
//
//  Kullanım:
//      let client = APIClient(baseURL: URL(string: "http://192.168.1.23:8000")!)
//      let job = try await client.generateDocument(prompt: "...", format: .pdf, userId: "user_123")
//      let status = try await client.pollUntilDone(jobId: job.jobId)
//      let fileURL = try await client.downloadFile(jobId: job.jobId, belgeTipi: status.belgeTipi, format: .pdf)
//

import Foundation

// MARK: - Modeller (server.py'deki JSON yapılarıyla birebir eşleşir)

enum OutputFormat: String, Codable {
    case pdf, docx, xlsx
}

struct GenerateRequest: Codable {
    let prompt: String
    let outputFormat: OutputFormat
    let userId: String

    enum CodingKeys: String, CodingKey {
        case prompt
        case outputFormat = "output_format"
        case userId = "user_id"
    }
}

struct GenerateResponse: Codable {
    let jobId: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case status
    }
}

struct StatusResponse: Codable {
    let jobId: String
    let status: String          // "processing" | "done" | "error"
    let stage: String?          // sadece processing iken dolu
    let fileUrl: String?        // sadece done iken dolu
    let belgeTipi: String?
    let outputFormat: String?
    let errorCode: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case status, stage
        case fileUrl = "file_url"
        case belgeTipi = "belge_tipi"
        case outputFormat = "output_format"
        case errorCode = "error_code"
        case message
    }
}

struct DocumentType: Codable, Identifiable {
    let id: String
    let label: String
}

struct DocumentTypesResponse: Codable {
    let types: [DocumentType]
}

// MARK: - Hatalar

enum APIError: LocalizedError {
    case invalidResponse
    case serverError(code: String, message: String)
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Sunucudan geçersiz bir yanıt alındı."
        case .serverError(let code, let message):
            return "[\(code)] \(message)"
        case .timeout:
            return "Belge üretimi zaman aşımına uğradı, lütfen tekrar deneyin."
        }
    }
}

// MARK: - API Client

@MainActor
final class APIClient {
    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// 1) Belge üretim isteğini başlatır, job_id döner.
    func generateDocument(prompt: String, format: OutputFormat, userId: String) async throws -> GenerateResponse {
        var request = URLRequest(url: baseURL.appendingPathComponent("/api/v1/documents/generate"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = GenerateRequest(prompt: prompt, outputFormat: format, userId: userId)
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        try Self.validate(response)
        return try JSONDecoder().decode(GenerateResponse.self, from: data)
    }

    /// 2) Job durumunu tek seferlik sorgular.
    func checkStatus(jobId: String) async throws -> StatusResponse {
        let url = baseURL.appendingPathComponent("/api/v1/documents/status/\(jobId)")
        let (data, response) = try await session.data(from: url)
        try Self.validate(response)
        return try JSONDecoder().decode(StatusResponse.self, from: data)
    }

    /// 3) Job "done" ya da "error" olana kadar periyodik olarak durumu kontrol eder.
    ///    UI tarafında bir progress göstergesi güncellemek istersen onStageUpdate closure'ını kullan.
    func pollUntilDone(
        jobId: String,
        pollInterval: TimeInterval = 1.5,
        timeout: TimeInterval = 120,
        onStageUpdate: ((String) -> Void)? = nil
    ) async throws -> StatusResponse {
        let start = Date()

        while true {
            let status = try await checkStatus(jobId: jobId)

            switch status.status {
            case "done":
                return status
            case "error":
                throw APIError.serverError(
                    code: status.errorCode ?? "UNKNOWN",
                    message: status.message ?? "Bilinmeyen hata"
                )
            default:
                onStageUpdate?(status.stage ?? "processing")
            }

            if Date().timeIntervalSince(start) > timeout {
                throw APIError.timeout
            }

            try await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))
        }
    }

    /// 4) Üretilen dosyayı indirip cihazın geçici dizinine kaydeder, dosya URL'ini döner.
    func downloadFile(jobId: String, belgeTipi: String, format: OutputFormat) async throws -> URL {
        let url = baseURL.appendingPathComponent("/api/v1/documents/download/\(jobId)")
        let (tempURL, response) = try await session.download(from: url)
        try Self.validate(response)

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(belgeTipi).\(format.rawValue)")

        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: tempURL, to: destination)

        return destination
    }

    /// 5) Desteklenen belge tiplerini çeker (UI'daki picker/dropdown için).
    func fetchDocumentTypes() async throws -> [DocumentType] {
        let url = baseURL.appendingPathComponent("/api/v1/documents/types")
        let (data, response) = try await session.data(from: url)
        try Self.validate(response)
        return try JSONDecoder().decode(DocumentTypesResponse.self, from: data).types
    }

    // MARK: - Yardımcı

    private static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.invalidResponse
        }
    }
}
