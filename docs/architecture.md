# iOS 与 iPadOS 客户端设计

## 2026-12-19 工具链升级

最低系统从 iOS / iPadOS 17 提高到 26.0，两类设备共用一个应用目标。系统导航栏与侧栏采用原生 Liquid Glass，底部草稿编辑区使用 ComposerSurface。消息正文使用普通背景，避免叠加材质影响阅读。旧系统不能安装升级后的 IPA，免费自签也不会改变最低版本要求。

构建基线为 [Xcode 27.3 (27C47)](https://developer.apple.com/news/releases/release-20261214h/) 和 [Swift 6.4.4](https://forums.swift.org/t/announcing-swift-6-4-4/91745)。工程中 SWIFT_VERSION 保持 6.0，表示 Swift 6 语言模式。编译器随 Xcode 选择，部署版本与 SDK 版本独立。

## 0.5 登录与工作站目录

系统浏览器从 /auth/github/start 开始，Relay 处理 GitHub 的 state 和授权码，最终回到 sidekick://auth/callback。客户端检查每次随机生成的 nonce 和一次性 code，向同一 HTTPS 源的 /auth/token/exchange 换取令牌。202 表示需要二次验证，使用 /auth/totp/verify，首次绑定则使用 /auth/totp/enroll 与 /auth/totp/confirm。恢复码仅在确认页展示，不写入钥匙串。

登记前使用 CryptoKit 生成 X25519 设备密钥，仅向 /devices/pair 提交公钥。登记返回的设备令牌、私钥和中继地址整体写入仅限本机解锁时可读的 Keychain 项。GET /devices 仅展示未吊销的 bridge。临近过期或凭据被拒时，通过 /auth/token/refresh 轮换并持久化，只重试一次。多窗口共享 AccountModel，串行处理登录和刷新，避免重放。退出先清除本机凭据，再通知中继注销刷新令牌。离线示例有独立入口。

scripts/test-relay 使用合成输入检查请求路径、响应、错误处理、轮换及跨源隔离。测试不会在真实中继登记设备。真机需要另外核对浏览器回调、自签后钥匙串读写、重启恢复和退出。本地存储见下文。

## 0.7 会话通道

RelayClient 只把登记号或六位码和手机设备 ID 交给中继，一次性 PSK 留在设备端。扫码时先检查中继来源，再检查中继返回的公钥与二维码一致。手动配对使用中继返回的公钥。两种方式均在 Noise 验证和 Hello 完成后才保存绑定。

每次打开工作站使用独立的 BridgeLink。WebSocket 的 L1 注册完成后，二进制消息前 16 字节标识对端。请求按递增编号配对，单写队列保持密文顺序。超时会断开该连接并结束所有未完成请求。重新连接只恢复订阅和最近一页，不自动重放发送或审批。当前同一设备一次使用一个工作站连接。

RemoteChat 对实时消息和历史页按序号合并。订阅前挂接事件处理器，延迟到达的历史页不会覆盖已经收到的同序号消息。分页用最早消息的序号和 ID 作锚点。事件跳号、历史改写及会话身份变化会重取最新页。置顶和归档只保存按设备和工作站区分的散列标识。

## 0.8 本地记录

DeviceLibrary 使用系统 SQLite3。下载记录表以工作站和媒体 ID 为联合主键，保存名称、大小、下载时间与 SHA-256。写入和按工作站淘汰超过 100 条的旧记录共用事务。文件原件仅用于临时预览。按中继、用户与手机登记标识划分目录，设置 iOS 完整文件保护并排除备份。聊天草稿延迟 300 毫秒写入，清空、切换会话、断线和窗口转为非活动时立即提交待写内容。终端输入和引用不写数据库。用户可保存当前加载的会话快照，列表仅读取摘要，打开时才解码消息。离线副本不参与远程游标计算。退出账号会关闭并删除对应目录，已失效的存储对象拒绝后续写入。

## 推理路径和选型

**远程对话**　RemoteChat 通过 ChatChannel 发送 input，工作站上的 Agent 按自身配置调用模型，iOS 接收流式回复。ChatTools 将所选模型或档位写入 set_session_config，最终显示服务端返回的 session_config。滑杆传递 thinking_level，不调节设备的算力。切换后按当前模型的 thinking_levels 更新档位，缺省时使用 available_thinking_levels。没有可选项时不猜测能力。模型实际部署在本地还是云端取决于工作站配置。

**本机单会话整理**　从 0.17 起使用 [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels) 的 SystemLanguageModel，按[可用性检查](https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models)核实当前设备与简体中文支持。每次整理独立创建 LanguageModelSession，使用 Generable 在一次流式响应中生成标题、进展和当前状态，不注册工具。设备不满足 [Apple 智能条件](https://support.apple.com/zh-cn/121115)时展示标明来源的本机原文摘录。已有模型结果不被降级覆盖。没有工作站简报、跨会话汇总或云端推理回退。

**输入与缓存**　只取当前会话最近 96 条已落定的消息，忽略催促、确认、引用行、常见日志、草稿、思考与工具载荷。正文预算 1800 字符，增量输入先放已有概要，再为最近的请求和结果留出空间。文件名只标为提及。标题和概要作为同一条 SQLite 记录写入，包含覆盖的序号、末条标识、生成时间和来源。会话列表只读取标题索引。实时与历史按设备、来源、工具和对话编号共用缓存，离线副本和本地演示各自隔离。删除副本或退出时取消相应生成并清除记录。关闭面板后在途生成可以完成。

真机可选 [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) 2.30.6 和 MLX Swift 0.30.6。安装器从 Hugging Face 固定版本下载 [Qwen3 0.6B](https://huggingface.co/mlx-community/Qwen3-0.6B-4bit) 或 [1.7B](https://huggingface.co/mlx-community/Qwen3-1.7B-4bit) 的配置、分词器和权重，逐文件校验长度和 SHA-256，再从临时目录移入 Application Support 并排除备份。模型归本机所有，退出账号后保留。每轮从本地目录加载，创建独立会话，不共享对话缓存。输出必须包含可解析的标题、进展和状态。概要记录保存生成引擎，旧版本记录仍可读取。

真机验收时，使用同一批合成中文对话和代码片段，对比事实准确率、遗漏和臆造、首字与完整摘要耗时、峰值内存、耗电及热状态。至少覆盖目标 iPhone 和 iPad，区分首次加载和重复运行。未完成真机对比前，不对引擎速度和质量排名。

## 技术栈

| 范围 | 选型与职责 |
| --- | --- |
| 工程 | Swift 6、XcodeGen、Swift Package Manager。提交工程描述和依赖锁文件，在 macOS 上生成 Xcode 工程。 |
| 界面 | SwiftUI、Observation。紧凑宽度用 NavigationStack，宽屏用 NavigationSplitView 展示工作站、会话和对话。按可用宽度切换，保留选择和草稿。 |
| 状态 | 每个窗口持有自己的导航状态。主线程的 @Observable 模型管理界面。BridgeLink 在 MainActor 串行维护请求表和读写任务。 |
| 登录和网络 | ASWebAuthenticationSession 处理 GitHub OAuth，URLSession 处理 Relay HTTPS 和 WebSocket 二进制消息。需要二次验证时先完成 TOTP。 |
| 协议 | Rust 使用 protox 和 prost-reflect 解析固定的 V3 schema，UniFFI 传输 JSON 字符串与字节。Swift 管理请求号、分页、订阅与事件。 |
| 加密传输 | 使用与服务端同源的 Rust snow、分块与重组代码，按真机和模拟器分别生成 arm64 静态库。 |
| 本地数据 | Keychain 保存令牌、设备私钥和 Bridge 公钥绑定。SQLite 保存远程草稿与主动保存的离线副本。 |
| 测试 | Swift 命令行测试覆盖协议和状态恢复，cargo test 验证传输层，XCUITest 覆盖两类屏幕和关键操作。 |

## 模块边界

具体目录、代码示例与依赖规则见[开发规范](development.md)。

应用入口位于 App/。后续按登录、工作站、会话列表和聊天拆分 Features/。Swift 负责 URLSession、Keychain、持久化和展示，Rust 核心只消费字节与状态事件，在 Linux 上运行互操作测试。界面通过 Session 读取数据，不直接操作套接字。

长会话先测 SwiftUI 的滚动和内存表现，有瓶颈再评估 UICollectionView。Markdown 先用 AttributedString，代码高亮评估 Tree-sitter。Foundation Models 仅在系统和设备支持时提供可选功能，远程会话不依赖本机模型。

独立仓库构建不能依赖相邻目录。引入协议时从服务端固定提交复制 proto 和测试向量，记录来源提交及 SHA-256。生成文件不手改。升级时同时核对服务端设计、重新生成类型并运行互操作测试。

## V3 连接与恢复

基线为 [Rust 服务端设计](https://github.com/DDGRCF/sidekick.server/blob/8dde2827c4d40413818fe92712799e869cc7c117/docs/design-v3.md)。以下路径相对服务端仓库。

1. 登录后注册本机。首次配对扫描工作站二维码，核对指纹，通过 XXpsk3 完成握手后固定对端公钥。重连使用 KK。公钥不匹配时停止连接，提示重新核实工作站。两种握手均使用 25519_ChaChaPoly_BLAKE2s，测试向量在 `fixtures/noise/interop_vectors.json`。
2. 出站按 Frame 序列化、分块、逐块加密、WSS 发送的顺序处理。按 `src/noise/chunk.rs` 限制每块载荷 60,000 字节、单帧 8 MiB、待重组消息 64 条。
3. `proto/sidekick/v1/remote.proto` 中的 v1 是命名空间。每条新连接都用 `Frame.version = 3`，首个请求 Hello 声明 `chat_identity_v2`。成功前禁止读取历史或执行操作。请求号为递增正数，响应按 reply_to 匹配，事件和单向 Presence 的两个编号都为零。
4. 首屏用 before_seq = 0，向前翻页用 before_seq。按 conversation_id 隔离消息，同一窗口按请求代次丢弃过期的分页结果。草稿 revision 属于 turn_id，连接内的 event_seq 不能充当恢复游标。
5. 后台可能中断连接。用户重连后清空旧事件水位、重新握手并获取最新页。持久化游标和按 after_seq 补齐尚未实现。发现缺口先补历史，游标失效则重新获取首屏。发送后断线且结果未知时，先核对历史，由用户决定是否重发。

## 分阶段验收

- **工程与安装**　同一提交能在两类模拟器启动，并在真实 iPhone 或 iPad 上完成免费签名、安装和续签。记录更新后 Keychain 和本地数据是否保留。
- **协议**　验证配对、重连、错误公钥拒绝、分块边界和 V3 Hello。用测试数据模拟事件缺口和写入中断，检查恢复后无重复消息。
- **最小会话**　完成登录、配对、列表、历史和流式收发。测试锁屏、切网、进程被终止及 iPad 分屏。首版不依赖 APNs 或后台常驻连接。
- **后续**　继续验证权限审批、附件、文件树和终端的跨设备行为。

## 远程桌面与实时活动

投屏 v5 使用 V3 帧 92、93 协商。工作站返回 offer，接收端只协商接收视频和可选输入通道。answer 和 poll 捎带第 0 条媒体线上的 ICE，每端最多 32 条。使用 WebRTC 159.0.0 的 Metal 接收视图，未配置外部 STUN 或 TURN，不保存媒体、信令和输入。仅共享选项页可以发起连接。

实时活动只保存白名单工具名、状态、计时起点和待处理数。通知权限与实时活动分开管理。对话断开时清理本机通知并结束活动。进程重启时清理上次遗留活动。

## 远程终端

BridgeLink 按会话 ID 分发事件，宽屏聊天和侧边终端共用已配对的连接。终端订阅 STREAM_PTY，PTYStream 将原始字节交给 SwiftTerm 1.17.0，保留跨包的 ANSI 序列和 UTF-8 字符。键盘及应用启用的鼠标事件通过 pty_write 顺序发送，每次最多 64 KiB。断线后清空待发送输入，重连重新订阅。窗口变化合并 160 毫秒后发送 pty_resize，使用 force=false，工作站报告本地已连接时暂停请求。远程转义序列不能读写系统剪贴板或自动打开链接。

同一终端面板内，TerminalTabs 为每个已打开的标签保留独立订阅和 SwiftTerm 视图。切换标签后只有当前视图接收键盘输入，其他标签收到新输出时显示圆点。iPad 分屏变窄时隐藏侧边终端，恢复宽屏后重新显示。离开终端面板、主动断开其他标签或退出工作站时释放相应订阅。网络断开后仅保留当前标签供手动重连，其他标签可从会话列表重新打开。工作站关闭 PTY 可能导致独立 Shell 中的任务结束。
