# 目录结构与代码范式

界面开发先读 [iOS 设计语言](design-language.md)，再按下列边界组织组件。
适用于独立检出的 sidekick.ios。路径均相对仓库根目录。当前应用使用一个 Xcode 应用目标，先按职责分目录。标有「规划」的目录在第一个真实使用场景出现时创建，不提交空模块。

## 文件放在哪里

```text
App/
  SidekickApp.swift             应用入口、窗口与依赖组装
Features/
  Workspace/WorkspaceView.swift 工作站导航、选中会话和分栏
  Chat/ConversationView.swift   消息阅读和草稿编辑
  Auth/                         登录、验证器和恢复码
  Stations/                     工作站列表、配对与退出
  Remote/                       真实会话、输入栏、审批、文件和工作区操作
Demo/
  DemoSession.swift             离线样例及演示数据（不含真实凭据）
DesignSystem/                   跨功能复用的颜色、排版、控件
Packages/SidekickKit/           当前由 XcodeGen 直接编入应用，后续拆为本地 Swift 包
  Sources/
    Domain/                     值类型、仓库协议、业务错误
    Session/                    会话协调、重连调度、订阅生命周期
    Transport/                  URLSession、Relay、UniFFI 适配
    Store/                      SQLite3 草稿与离线副本、Keychain 适配
  Tests/                        与 Sources 中目标同名并追加 Tests
Rust/                           独立 Cargo 包
  proto/remote.proto            固定的 V3 协议副本
  src/noise/                    同源 snow、分块和重组
  src/lib.rs                    UniFFI、prost-reflect 与互操作测试
Generated/                      scripts/wire 生成的绑定与目标静态库，不纳入版本控制
Resources/Assets.xcassets/      主屏幕图标的标准、深色和着色版本
Tests/                          登录、消息、远程会话与 SQLite 命令行测试
UITests/                        按用户流程组织的 XCUITest
scripts/                        工程生成、构建和验证脚本
project.yml                     XcodeGen 工程定义
.github/workflows/              CI 入口
docs/                           设计决策、开发规范、构建与安装
```

新增同一功能的组件放在 Features/功能名/Components/。只有被多个功能实际复用且语义一致时才提到 DesignSystem。新增顶层源码或资源目录时同步更新 project.yml 的目标。工程文件、派生代码、构建目录和本机签名材料不入库，依赖引入后提交相应锁文件。

## 依赖与状态归属

- App 负责构造和注入依赖，持有应用级服务。Features 通过 Domain 定义的接口调用服务。Session 接受注入的传输、存储接口。Transport 和 Store 各自实现接口，互不引用。Domain 不导入 SwiftUI、GRDB 或生成的绑定。
- Workspace 持有窗口导航状态，通过稳定的会话 ID 打开 Chat。离线演示使用 DemoSession。RemoteWorkspace 通过 RemoteChat 与 ChatChannel 驱动真实对话。两者共用 ConversationView。
- 窗口选择使用 @SceneStorage，控件临时状态使用 @State。会话数据由共享服务拥有。当前演示用 @AppStorage 保存非敏感草稿，远程聊天文字草稿写入 DeviceLibrary。令牌和私钥只进 Keychain。
- Rust 解析和验证传输帧。Swift Session 维护网络连接，Timeline 合并历史和实时事件。手动保存的副本不推进同步游标。端到端示例见[会话恢复规则](architecture.md#v3-连接与恢复)。

## Swift 范式

使用四空格缩进。类型名用 UpperCamelCase，属性、函数和枚举成员用 lowerCamelCase。文件以主要类型命名。优先 private，包对外才使用 public。以值类型传递快照，跨并发边界的数据遵循 Sendable。

简单视图直接使用 SwiftUI 状态。存在加载、重试或异步事件时，在同目录新增与页面对应的 Model。以 @MainActor 和 @Observable 声明，视图用 @State 持有，子视图只在需要双向编辑时接收 Binding。通过构造器注入服务，避免全局可变单例。

以下为会话加载的示意代码。

```swift
enum LoadState<Value> {
    case idle, loading, loaded(Value), failed(String)
}

@MainActor @Observable
final class ConversationModel {
    private(set) var state: LoadState<[Message]> = .idle
    private let repository: any MessageRepository

    init(repository: any MessageRepository) {
        self.repository = repository
    }

    func load(id: ConversationID) async {
        state = .loading
        do {
            let messages = try await repository.history(for: id)
            try Task.checkCancellation()
            state = .loaded(messages)
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed("历史加载失败，请重试")
        }
    }
}
```

在视图使用 `.task(id: conversationID)` 启动加载，切换会话时取消旧任务。相同 ID 的刷新也要取消上一次请求或核对请求代次。长连接由 actor 持有，窗口关闭释放本窗口的订阅。禁止在 body 里启动网络请求或同步读库。错误转为可恢复的用户提示，诊断日志不记录消息正文、二维码、令牌或密钥。

## Rust 与 Swift 边界

Rust 使用 rustfmt 和 snake_case。协议库接受字节、时间与事件，返回显式动作和 Result。协议库不直接访问 Apple API、文件或套接字。生产输入解析不能使用 unwrap 或 expect。FFI 层只转换类型、管理句柄并映射错误，禁止让 panic 穿越边界。动态 protobuf 类型留在 Rust。向 Swift 传递原字段名 JSON，64 位整数使用十进制字符串，枚举使用数字。

协议变更先更新固定的 proto 来源、提交号、校验值和向量，再实现 Rust 处理、Swift 映射和页面呈现。用 Linux 测试验证分块、错误密钥和断线重放，用 macOS 验证两种目标架构的链接与行为。

## 单会话概要

ConversationSummary 和 SummaryInput 定义缓存记录与输入裁剪规则。SummaryStore 按会话合并请求、管理取消和缓存，LocalSummaryEngine 只接收裁剪后的文字。ConversationSummaryView 负责显示流式进度、刷新与模型设置。新增入口复用相同会话键和 SummaryStore，禁止另起标题请求。SummaryContract 使用可控的生成函数验证竞态，模拟器会话样例固定走本机摘录，系统模型输出需要在启用 Apple 智能的真机验证。

RemoteWorkspace 在打开时持有设备的 SummaryStore。没有设备库的调试会话使用当前窗口共用的内存实例。实时会话收到对话 ID 后同步更新列表。保存标题或读取概要前先确认对话 ID，防止把前一个对话的结果写入当前会话。

## 会话列表

RemoteEntry 保存用于搜索的原始预览和用于展示的短文本。HistoryGroup 在过滤归档范围之后，按工具和对话 ID 索引已加载的会话。分组时迭代查找父节点并缓存根节点，保留首个出现的组顺序，遇到缺失父节点、置顶项或循环引用时停止。搜索结果保持平铺。HistoryConnections 合并聊天页按工具加载的历史和列表已有的记录，支持先收到上级、后收到当前记录的分页顺序。

Features/Remote/Components/SessionEntryRow 负责进行中、历史及关联列表的公共展示。列表只读取已缓存的标题和关系元数据。用户打开概要时才按需加载对应正文，展开关联项本身不会触发推理。

## 模型档位

SessionOptions 负责模型过滤、匹配顺序和当前模型的档位。ReasoningScale 负责顺序、落点、颜色位置和读屏值。ReasoningControl 处理手势与档位按钮，ReasoningTrack 绘制轨道和滑块。拖动预览留在视图内，ChatTools 调用 RemoteChat.changeConfiguration 核对会话和目标值。缺少上下文占用时在 700、1500、1500 毫秒间隔后最多补读三次，断开或再次切换即取消。测试同时检查模型专属档位、切换后的回退、点击标签和拖动后工作站回传的值。

## 附件和下载记录

TransferList 从已加载消息按时间倒序收集附件，用媒体 ID 去重。RemoteWorkspace 为在线会话和历史注入同一工作站的保存回调。RemoteMedia 在校验和临时文件写入都成功后调用它。记录写入失败时仍可预览文件。自动预览不调用保存回调。

DownloadBatch 在系统目录授权期间逐项读取并校验附件，每个文件写入成功后才更新下载记录。任务由 ChatTools 持有，关闭面板取消任务。MediaContract 覆盖筛选、内容变化、部分失败、同名文件和取消。

## 审批回执与检查器

InlineApproval 按原始选项 ID 回传决定。RemoteChat 在收到确认且连接代次仍匹配时更新回执。RemoteComposer 负责回执显示和触觉反馈。ConversationView 的宽屏检查器与窄屏菜单复用 ChatTools 的工作区改动页面。模拟会话提供固定的文件改动，可检查引用路径和审批预览。

## 投屏和系统提醒

DesktopSession 独占本次授权的随机 token，借用当前 ChatChannel 发送信令。DesktopPeer 负责 WebRTC Objective-C 回调、Metal 画面、输入通道与释放。输入前核对 input-N 的能力位，禁止重放。DesktopContract 使用替身验证请求、权限、ICE、切屏和清理。真机分别测只读、控制、拒绝、切后台和关闭后停止采集。

Shared/SessionSignal.swift 在主程序和 SidekickActivity 中共用，Widget 扩展不链接通信核心。SessionAlerts 每个在线对话一份，切换或离开时结束。测试真实通知需打开系统授权，分别验证前台、锁屏、灵动岛、终止和重启。确认通知无正文及命令。

## MLX 离线概要

MLXChoice 固定下载清单，MLXFiles 负责安装。MLXSummaryEngine 负责单次推理、下载状态与选择持久化，失去前台时取消推理。SummaryInput.mlxResult 丢弃思考片段、校验 JSON 并复用标题校验。SummaryContract 在无 GPU 环境覆盖结果解析、错误保留与来源恢复。真机另测取消下载、切换模型、断网推理、切后台和删除。

## 提交前验证

1. 界面变更覆盖 iPhone 和 iPad，检查紧凑宽度、分屏、动态字体与深浅色。测试使用稳定的 accessibilityIdentifier，不依赖翻译文本或固定睡眠。
2. 状态变化用 Swift 命令行测试配合可控的服务替身验证成功、取消、失败和重试。存储变更验证迁移、事务回滚与账号隔离。Rust 模块建立后运行 cargo fmt --check、cargo clippy 和 cargo test。
3. 构建入口和实际可用命令见 [README](../README.md)。模拟器、未签名 IPA、真机自签分别记录结果。行为或结构变化同步更新本文、相关设计文档与 CHANGELOG。

## 终端验证

运行 `scripts/test-chat` 检查分包输出、顺序输入、尺寸同步和重连隔离。Xcode 中运行 `WorkspaceTests/testTerminalTabs` 检查离线终端切换。真机连接支持原始 PTY 的工作站后，从「新建会话」选择「独立 Shell」。用 Vim 检查方向键、中文输入和 Esc，用 htop 检查旋转与双指缩放后的重绘。iPad 宽屏从聊天菜单打开「并排终端」，检查切换标签或收起终端后聊天仍可接收回复。
