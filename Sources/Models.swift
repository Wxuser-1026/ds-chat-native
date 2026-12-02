import Foundation
import Security

// MARK: - 消息

struct ChatMessage: Identifiable, Codable, Equatable {
    enum Role: String, Codable {
        case system, user, assistant
    }

    var id: UUID = UUID()
    var role: Role
    var content: String
    /// 思考模式下模型返回的推理内容，可为空
    var reasoning: String?
    var createdAt: Date = Date()

    init(role: Role, content: String, reasoning: String? = nil) {
        self.role = role
        self.content = content
        self.reasoning = reasoning
    }
}

// MARK: - 会话

struct Conversation: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String = "新对话"
    var messages: [ChatMessage] = []
    var updatedAt: Date = Date()

    /// 从第一条用户消息推断标题
    mutating func retitleIfNeeded() {
        guard title == "新对话",
              let first = messages.first(where: { $0.role == .user }) else { return }
        let trimmed = first.content
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
        if !trimmed.isEmpty {
            title = String(trimmed.prefix(24))
        }
    }
}

// MARK: - 模型与参数

enum DSModel: String, CaseIterable, Codable, Identifiable {
    case flash = "deepseek-flash"
    case pro = "deepseek-v4-pro"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .flash: return "DeepSeek Flash"
        case .pro: return "DeepSeek V4 Pro"
        }
    }

    var subtitle: String {
        switch self {
        case .flash: return "快，日常对话"
        case .pro: return "强，复杂推理"
        }
    }
}

enum ReasoningEffort: String, CaseIterable, Codable, Identifiable {
    case none, low, high, max

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "关闭思考"
        case .low: return "低"
        case .high: return "高"
        case .max: return "最高"
        }
    }
}

// MARK: - 设置

final class AppSettings: ObservableObject {
    private enum Key {
        static let model = "ds.model"
        static let effort = "ds.effort"
    }

    @Published var model: DSModel {
        didSet { UserDefaults.standard.set(model.rawValue, forKey: Key.model) }
    }

    @Published var effort: ReasoningEffort {
        didSet { UserDefaults.standard.set(effort.rawValue, forKey: Key.effort) }
    }

    init() {
        let storedModel = UserDefaults.standard.string(forKey: Key.model) ?? ""
        model = DSModel(rawValue: storedModel) ?? .pro

        let storedEffort = UserDefaults.standard.string(forKey: Key.effort) ?? ""
        effort = ReasoningEffort(rawValue: storedEffort) ?? .high
    }

    var thinkingEnabled: Bool { effort != .none }

    // API Key 存在钥匙串，不落 UserDefaults
    var apiKey: String {
        get { Keychain.read("deepseek.apiKey") ?? "" }
        set { Keychain.write("deepseek.apiKey", value: newValue) }
    }

    var hasAPIKey: Bool { !apiKey.trimmingCharacters(in: .whitespaces).isEmpty }
}

// MARK: - 钥匙串

enum Keychain {
    private static let service = "com.dschat.native"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    @discardableResult
    static func write(_ account: String, value: String) -> Bool {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)

        guard !value.isEmpty else { return true }

        var attributes = base
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}
