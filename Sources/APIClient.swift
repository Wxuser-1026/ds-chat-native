import Foundation

// MARK: - 错误

enum APIError: LocalizedError {
    case missingKey
    case badURL
    case http(Int, String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "还没有填写 API Key，去设置里加一个。"
        case .badURL:
            return "请求地址无效。"
        case let .http(code, message):
            return Self.friendly(code: code, message: message)
        case let .decoding(detail):
            return "返回内容无法解析：\(detail)"
        }
    }

    private static func friendly(code: Int, message: String) -> String {
        let hint: String
        switch code {
        case 401: hint = "API Key 无效或已失效。"
        case 402: hint = "账户余额不足。"
        case 422: hint = "请求参数不被接受。"
        case 429: hint = "请求太频繁，稍后再试。"
        case 500...599: hint = "服务端暂时不可用。"
        default: hint = "请求失败。"
        }
        let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? "\(hint)（HTTP \(code)）" : "\(hint)（HTTP \(code)）\n\(String(body.prefix(300)))"
    }
}

// MARK: - 流式事件

enum StreamEvent {
    case reasoning(String)
    case content(String)
    case finished
}

// MARK: - 客户端

struct DeepSeekClient {
    static let baseURL = URL(string: "https://api.deepseek.com")!

    /// 发起一次流式对话
    static func streamChat(
        apiKey: String,
        model: DSModel,
        effort: ReasoningEffort,
        messages: [ChatMessage]
    ) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else {
                        throw APIError.missingKey
                    }

                    var request = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
                    request.httpMethod = "POST"
                    request.timeoutInterval = 120
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                    request.setValue("application/json", forHTTPHeaderField: "Accept")
                    request.httpBody = try JSONSerialization.data(withJSONObject: body(
                        model: model, effort: effort, messages: messages
                    ))

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)

                    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                        var text = ""
                        for try await line in bytes.lines {
                            text += line
                            if text.count > 2000 { break }
                        }
                        throw APIError.http(http.statusCode, text)
                    }

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" {
                            continuation.yield(.finished)
                            break
                        }
                        guard let data = payload.data(using: .utf8) else { continue }
                        if let event = parseChunk(data) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: 请求体

    private static func body(
        model: DSModel,
        effort: ReasoningEffort,
        messages: [ChatMessage]
    ) throws -> [String: Any] {
        let payloadMessages: [[String: Any]] = messages.map { message in
            ["role": message.role.rawValue, "content": message.content]
        }

        var result: [String: Any] = [
            "model": model.rawValue,
            "messages": payloadMessages,
            "stream": true,
            "stream_options": ["include_usage": true],
        ]

        // thinking 对象优先于 reasoning_effort，两者都传保持明确
        result["thinking"] = ["type": effort == .none ? "disabled" : "enabled"]
        if effort != .none {
            result["reasoning_effort"] = effort.rawValue
        }
        return result
    }

    // MARK: 解析

    private static func parseChunk(_ data: Data) -> StreamEvent? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let delta = choices.first?["delta"] as? [String: Any] else { return nil }

        if let reasoning = delta["reasoning_content"] as? String, !reasoning.isEmpty {
            return .reasoning(reasoning)
        }
        if let content = delta["content"] as? String, !content.isEmpty {
            return .content(content)
        }
        return nil
    }
}
