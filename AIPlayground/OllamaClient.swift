//
//  OllamaClient.swift
//  AIPlayground
//
//  Created by Vikram Kumar on 08/12/26.
//
import Foundation

enum OllamaClient {
    static let model = "qwen3.5:4b"   // exactly as shown in `ollama list`

    /// Non-streaming call. Returns the raw JSON reply as a dictionary.
    static func chat(_ body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "http://localhost:11434/api/chat")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        var payload = body
        payload["model"] = model
        payload["stream"] = false
        payload["think"] = false      // skip the silent reasoning step
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard http.statusCode == 200 else {
            throw LLMError.http(http.statusCode, String(decoding: data, as: UTF8.self))
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        return json
    }
}
