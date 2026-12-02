# DS Chat（原生 SwiftUI）

一个不依赖网页壳的 DeepSeek 客户端 iOS 版，纯 SwiftUI 编写，直连 `api.deepseek.com`。

## 为什么重做

上一版是把安卓 APK 里的 Web 前端塞进 `WKWebView`，再用「自定义 scheme + 同步 XHR」模拟原生的 JS 桥接对象。那套东西只能编译，从没在真机上跑过，结果是装上了、点开就闪退。

这一版**没有 WebView、没有 JS 桥、没有打包进来的前端资源**——界面全部是 SwiftUI，网络走 URLSession，所以不会再有那类启动即崩的问题。

## 功能

- 流式回复（SSE 逐字输出）
- 两款模型：`deepseek-flash` / `deepseek-v4-pro`
- 思考模式开关与深度（关 / 低 / 高 / 最高），推理过程可折叠查看
- 多会话，本地持久化（`Documents/conversations.json`）
- 中途停止生成、重新回答、复制消息
- API Key 存钥匙串，不写 UserDefaults，不落明文文件

## 目录

```
DSChatNative/
├── project.yml                  XcodeGen 工程描述
├── Sources/
│   ├── DSChatNativeApp.swift    入口
│   ├── Models.swift             数据模型、设置、钥匙串
│   ├── APIClient.swift          SSE 流式请求与解析
│   ├── ChatStore.swift          会话状态与持久化
│   ├── ContentView.swift        主界面
│   └── SettingsView.swift       设置与会话列表
└── Info.plist                   XcodeGen 生成
```

## 本地构建

```bash
brew install xcodegen
cd DSChatNative
xcodegen generate
open DSChatNative.xcodeproj
```

在 Xcode 里给 target 选上你的 Team 就能跑真机。命令行构建：

```bash
xcodebuild -project DSChatNative.xcodeproj -scheme DSChatNative \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/DSChatNative.xcarchive archive
```

## 用法

1. 打开 App，会先弹出设置
2. 去 [platform.deepseek.com](https://platform.deepseek.com) 的「API keys」创建一个 Key，填进去保存
3. 返回对话，直接发消息

## 说明

- 这是第三方客户端，与 DeepSeek 官方无关联，用的是你自己的 API Key，按官方价格计费。
- 目前只有文字对话：语音、识图、文件导入这些还没做。
