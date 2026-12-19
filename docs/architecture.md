# iOS 与 iPadOS 客户端设计

暂定最低系统为 iOS / iPadOS 17，以便直接使用 Observation。一个应用目标覆盖两类设备。工程生成、Rust 跨平台构建和免费签名先做最小验证，再投入完整界面开发。

## 技术栈

| 范围 | 选型与职责 |
| --- | --- |
| 工程 | Swift 6、XcodeGen、Swift Package Manager。提交工程描述和依赖锁文件，在 macOS 上生成 Xcode 工程。 |
| 界面 | SwiftUI、Observation。紧凑宽度用 NavigationStack，宽屏用 NavigationSplitView 展示工作站、会话和对话。按可用宽度切换，保留选择和草稿。 |
| 状态 | 每个窗口持有自己的导航状态。主线程的 @Observable 模型接收快照，actor 统一管理连接、请求表和重连，避免多窗口重复订阅。 |
| 登录和网络 | ASWebAuthenticationSession 处理 GitHub OAuth，URLSession 处理 Relay HTTPS 和 WebSocket 二进制消息。需要二次验证时先完成 TOTP。 |
| 协议 | protoc + SwiftProtobuf 生成 Frame 类型。Swift 负责请求路由、会话订阅和历史恢复。 |
| 加密传输 | 首选与服务端一致的 Rust snow，经 UniFFI 暴露握手、分块与加解密，按设备和模拟器分别构建 XCFramework。先用互操作向量验证。 |
| 本地数据 | Keychain 保存令牌、设备私钥和 Bridge 公钥绑定。GRDB / SQLite 保存会话、消息和同步游标，按 Relay、账号和工作站隔离。 |
| 测试 | Swift Testing 覆盖协议和状态恢复，cargo test 验证传输层，XCUITest 覆盖两类屏幕和关键操作。 |

## 模块边界

计划将应用入口放在 App/，界面按登录、工作站、会话列表和聊天拆到 Features/。Packages/ 下分为 Protocol、Transport、Store 和 Session。Rust/ 只处理 Noise 和分块，不持有登录凭据或 UI 状态。界面通过 Session 读取数据，不直接操作套接字。

独立仓库构建不能依赖相邻目录。引入协议时从服务端固定提交复制 proto 和测试向量，记录来源提交及 SHA-256。生成文件不手改。升级时同时核对服务端设计、重新生成类型并运行互操作测试。

## V3 连接与恢复

基线为 [Rust 服务端设计](https://github.com/DDGRCF/sidekick.server/blob/1a552437ea8723a6a166a9618e45e58a299691f2/docs/design-v3.md)。以下路径相对服务端仓库。

1. 登录后注册本机。首次配对扫描工作站二维码，核对指纹，通过 XXpsk3 完成握手后固定对端公钥。重连使用 KK。公钥不匹配时停止连接，提示重新核实工作站。两种握手均使用 25519_ChaChaPoly_BLAKE2s，测试向量在 `fixtures/noise/interop_vectors.json`。
2. 出站按 Frame 序列化、分块、逐块加密、WSS 发送的顺序处理。按 `src/noise/chunk.rs` 限制每块载荷 60,000 字节、单帧 8 MiB、待重组消息 64 条。
3. `proto/sidekick/v1/remote.proto` 中的 v1 是命名空间。每条新连接都用 `Frame.version = 3`，首个请求 Hello 声明 `chat_identity_v2`。成功前禁止读取历史或执行操作。请求号为递增正数，响应按 reply_to 匹配，事件和单向 Presence 的两个编号都为零。
4. 首屏用 before_seq = 0，向前翻页用 before_seq。消息与已连续提交的 seq 在同一事务写入，按 conversation_id 隔离。草稿 revision 属于 turn_id，连接内的 event_seq 不能充当恢复游标。
5. 进入后台时保存草稿和游标，允许连接中断。回到前台后重建连接、清空旧事件水位、重新握手并按 after_seq 补齐。发现缺口先补历史，游标失效则重新获取首屏。发送后断线且结果未知时，先核对历史，由用户决定是否重发。

## 分阶段验收

- **工程与安装**　同一提交能在两类模拟器启动，并在真实 iPhone 或 iPad 上完成免费签名、安装和续签。记录更新后 Keychain 和本地数据是否保留。
- **协议**　验证配对、重连、错误公钥拒绝、分块边界和 V3 Hello。用测试数据模拟事件缺口和写入中断，检查恢复后无重复消息。
- **最小会话**　完成登录、配对、列表、历史和流式收发。测试锁屏、切网、进程被终止及 iPad 分屏。首版不依赖 APNs 或后台常驻连接。
- **后续**　再扩展权限审批、附件、文件树和终端。未实现审批前，明确显示等待状态，不能自动同意。
