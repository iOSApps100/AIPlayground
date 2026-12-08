import SwiftUI
import Observation

@MainActor
@Observable
final class ChatViewModel {
    var messages: [ChatMessage] = []
    var input = ""
    var isStreaming = false
    var errorText: String?

    // Context window tracking
    var contextLimit: Double = 1000
    var sentTokens = 0
    var droppedCount = 0
    var conversationTokens: Int {
        messages.reduce(0) { $0 + TokenEstimator.estimate($1.text) }
    }

    // Rolling summary of messages that no longer fit
    private var summary = ""
    private var summarizedCount = 0

    private var service: LLMService
    private var streamTask: Task<Void, Never>?

    init(service: LLMService) {
        self.service = service
        self.errorText = service.unavailableReason
    }

    func use(_ newService: LLMService) {
        stop()
        service = newService
        messages = []
        summary = ""
        summarizedCount = 0
        sentTokens = 0
        droppedCount = 0
        errorText = newService.unavailableReason
    }

    func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }

        input = ""
        errorText = nil
        messages.append(ChatMessage(role: .user, text: text))
        messages.append(ChatMessage(role: .assistant, text: ""))   // empty bubble to fill
        let index = messages.count - 1

        // Everything before the empty bubble is the real history
        let fullHistory = Array(messages.dropLast())
        // Decide what fits on the "desk"
        let fitted = ContextManager.fit(fullHistory, limit: Int(contextLimit))
        sentTokens = fitted.tokens
        droppedCount = fitted.dropped
        isStreaming = true

        streamTask = Task {
            do {
                var toSend = fitted.kept
                if fitted.dropped > 0 {
                    let dropped = Array(fullHistory.prefix(fitted.dropped))
                    if dropped.count > summarizedCount {
                        summary = try await summarize(old: summary,
                                                      new: Array(dropped[summarizedCount...]))
                        summarizedCount = dropped.count
                    }
                    toSend.insert(contentsOf: [
                        ChatMessage(role: .user, text: "Summary of our earlier conversation: \(summary)"),
                        ChatMessage(role: .assistant, text: "Understood.")
                    ], at: 0)
                }
                for try await chunk in service.stream(messages: toSend) {
                    messages[index].text += chunk
                }
            } catch {
                print("FULL ERROR:", error)
                errorText = "\(error)"
            }
            isStreaming = false
        }
    }

    func stop() { streamTask?.cancel() }

    func newChat() {
        stop()
        service.reset()
        messages = []
        summary = ""
        summarizedCount = 0
        sentTokens = 0
        droppedCount = 0
    }

    private func summarize(old: String, new: [ChatMessage]) async throws -> String {
        let text = new.map { ($0.role == .user ? "User: " : "Assistant: ") + $0.text }
            .joined(separator: "\n")
        let prompt = """
        Previous summary: \(old.isEmpty ? "none" : old)

        New messages:
        \(text)

        Write an updated summary in under 120 words. Keep names, numbers, decisions and preferences.
        """
        let json = try await OllamaClient.chat(["messages": [["role": "user", "content": prompt]]])
        guard let message = json["message"] as? [String: Any],
              let content = message["content"] as? String else { throw URLError(.cannotParseResponse) }
        return content
    }
}
