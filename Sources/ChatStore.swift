import Foundation
import SwiftUI

@MainActor
final class ChatStore: ObservableObject {
    @Published private(set) var conversations: [Conversation] = []
    @Published var currentID: UUID?
    @Published private(set) var isStreaming = false
    @Published var errorText: String?

    private var streamTask: Task<Void, Never>?
    private let settings: AppSettings

    init(settings: AppSettings) {
        self.settings = settings
        load()
        if conversations.isEmpty {
            let fresh = Conversation()
            conversations = [fresh]
            currentID = fresh.id
        } else {
            currentID = conversations.first?.id
        }
    }

    // MARK: 当前会话

    var current: Conversation? {
        guard let id = currentID else { return nil }
        return conversations.first { $0.id == id }
    }

    var currentIndex: Int? {
        guard let id = currentID else { return nil }
        return conversations.firstIndex { $0.id == id }
    }

    // MARK: 会话操作

    func newConversation() {
        guard !isStreaming else { return }
        let fresh = Conversation()
        conversations.insert(fresh, at: 0)
        currentID = fresh.id
        save()
    }

    func select(_ id: UUID) {
        guard !isStreaming else { return }
        currentID = id
    }

    func delete(_ id: UUID) {
        guard !isStreaming else { return }
        conversations.removeAll { $0.id == id }
        if conversations.isEmpty {
            let fresh = Conversation()
            conversations = [fresh]
            currentID = fresh.id
        } else if currentID == id {
            currentID = conversations.first?.id
        }
        save()
    }

    func clearCurrent() {
        guard !isStreaming, let idx = currentIndex else { return }
        conversations[idx].messages.removeAll()
        conversations[idx].title = "新对话"
        save()
    }

    // MARK: 发送

    func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isStreaming, let idx = currentIndex else { return }

        errorText = nil
        conversations[idx].messages.append(ChatMessage(role: .user, content: trimmed))
        conversations[idx].retitleIfNeeded()
        conversations[idx].updatedAt = Date()

        // 占位助手消息，流式往里填
        let placeholder = ChatMessage(role: .assistant, content: "", reasoning: "")
        conversations[idx].messages.append(placeholder)
        let messageID = placeholder.id

        let history = conversations[idx].messages
            .filter { $0.id != messageID }
            .map { ChatMessage(role: $0.role, content: $0.content) }

        isStreaming = true
        let conversationID = conversations[idx].id
        let key = settings.apiKey
        let model = settings.model
        let effort = settings.effort

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stream = DeepSeekClient.streamChat(
                    apiKey: key, model: model, effort: effort, messages: history
                )
                for try await event in stream {
                    if Task.isCancelled { break }
                    self.apply(event, to: messageID, in: conversationID)
                }
            } catch {
                self.errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            self.finishStreaming(conversationID: conversationID, messageID: messageID)
        }
    }

    func stop() {
        streamTask?.cancel()
        streamTask = nil
    }

    /// 重新回答最后一条用户消息
    func retryLast() {
        guard !isStreaming, let idx = currentIndex else { return }
        let messages = conversations[idx].messages
        guard let lastUser = messages.last(where: { $0.role == .user }) else { return }

        // 丢掉最后一条助手回复
        if conversations[idx].messages.last?.role == .assistant {
            conversations[idx].messages.removeLast()
        }
        conversations[idx].messages.removeAll { $0.id == lastUser.id }
        save()
        send(lastUser.content)
    }

    // MARK: 流式写入

    private func apply(_ event: StreamEvent, to messageID: UUID, in conversationID: UUID) {
        guard let cIdx = conversations.firstIndex(where: { $0.id == conversationID }),
              let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == messageID })
        else { return }

        switch event {
        case let .content(text):
            conversations[cIdx].messages[mIdx].content += text
        case let .reasoning(text):
            conversations[cIdx].messages[mIdx].reasoning = (conversations[cIdx].messages[mIdx].reasoning ?? "") + text
        case .finished:
            break
        }
    }

    private func finishStreaming(conversationID: UUID, messageID: UUID) {
        isStreaming = false
        streamTask = nil

        if let cIdx = conversations.firstIndex(where: { $0.id == conversationID }) {
            // 空回复就移除占位
            if let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == messageID }),
               conversations[cIdx].messages[mIdx].content.isEmpty,
               (conversations[cIdx].messages[mIdx].reasoning ?? "").isEmpty {
                conversations[cIdx].messages.remove(at: mIdx)
            }
            conversations[cIdx].updatedAt = Date()
        }
        save()
    }

    // MARK: 持久化

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("conversations.json")
    }

    private func save() {
        do {
            let sorted = conversations.sorted { $0.updatedAt > $1.updatedAt }
            let data = try JSONEncoder().encode(sorted)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 持久化失败不该打断对话，仅在控制台留痕
            print("保存失败:", error.localizedDescription)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let stored = try? JSONDecoder().decode([Conversation].self, from: data)
        else { return }
        conversations = stored.sorted { $0.updatedAt > $1.updatedAt }
    }
}
