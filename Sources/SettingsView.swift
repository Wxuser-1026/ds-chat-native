import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    @State private var keyDraft = ""
    @State private var showKey = false
    @State private var saved = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        if showKey {
                            TextField("sk-…", text: $keyDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("sk-…", text: $keyDraft)
                        }
                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }

                    Button(saved ? "已保存" : "保存") {
                        settings.apiKey = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        saved = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { saved = false }
                    }
                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if settings.hasAPIKey {
                        Button("清除已保存的 Key", role: .destructive) {
                            settings.apiKey = ""
                            keyDraft = ""
                        }
                    }
                } header: {
                    Text("API Key")
                } footer: {
                    Text("在 platform.deepseek.com 的「API keys」页面创建。Key 只存在这台手机的钥匙串里，不会上传。")
                }

                Section {
                    Picker("模型", selection: $settings.model) {
                        ForEach(DSModel.allCases) { model in
                            VStack(alignment: .leading) {
                                Text(model.displayName)
                                Text(model.subtitle)
                            }
                            .tag(model)
                        }
                    }

                    Picker("思考深度", selection: $settings.effort) {
                        ForEach(ReasoningEffort.allCases) { effort in
                            Text(effort.displayName).tag(effort)
                        }
                    }
                } header: {
                    Text("对话")
                } footer: {
                    Text("关闭思考时回复更快；开思考会先输出推理过程，再给答案。")
                }

                Section {
                    LabeledContent("接口", value: "api.deepseek.com")
                    LabeledContent("版本", value: appVersion)
                } header: {
                    Text("关于")
                } footer: {
                    Text("原生 SwiftUI 客户端，不包含网页壳。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                keyDraft = settings.apiKey
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

// MARK: - 会话列表

struct ConversationList: View {
    @EnvironmentObject private var store: ChatStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.conversations) { conversation in
                    Button {
                        store.select(conversation.id)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(conversation.title)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("\(conversation.messages.count) 条 · \(conversation.updatedAt.formatted(date: .numeric, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { indexSet in
                    for index in indexSet {
                        store.delete(store.conversations[index].id)
                    }
                }
            }
            .overlay {
                if store.conversations.isEmpty {
                    Text("还没有对话")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("对话")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        store.newConversation()
                        dismiss()
                    } label: {
                        Label("新对话", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
