//
//  ContextManager.swift
//  AIPlayground
//
//  Created by Vikram Kumar on 08/12/26.
//

import Foundation

enum TokenEstimator {
    /// Rough rule of thumb: ~4 characters per token for English
    static func estimate(_ text: String) -> Int {
        max(1, Int((Double(text.count) / 4.0).rounded(.up)))
    }
}

enum ContextManager {
    /// Keep the newest messages that fit in the budget, drop the oldest
    static func fit(_ messages: [ChatMessage],
                    limit: Int,
                    replyReserve: Int = 100) -> (kept: [ChatMessage], tokens: Int, dropped: Int) {
        let budget = max(limit - replyReserve, 1)   // leave room for the model's answer
        var kept: [ChatMessage] = []
        var used = 0

        for message in messages.reversed() {        // newest first
            let t = TokenEstimator.estimate(message.text)
            if used + t > budget && !kept.isEmpty { break }
            kept.insert(message, at: 0)
            used += t
        }
        // don't start the conversation with an assistant message
        while kept.first?.role == .assistant {
            used -= TokenEstimator.estimate(kept.removeFirst().text)
        }
        return (kept, used, messages.count - kept.count)
    }
}
