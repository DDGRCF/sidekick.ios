# iOS 通信核心

src/noise/{session,chunk}.rs 来自 DDGRCF/sidekick.server 的 8dde2827c4d40413818fe92712799e869cc7c117。proto/remote.proto 同步自 b8bab0505d4abc7678aef33449876b0145ac17a6 的 proto/sidekick/v1/remote.proto，包含 Rig 请求和工作区快照。更新时一起核对握手、重组上限和协议字段。保持 Noise 源文件原样。Linux 在此目录运行 cargo test --locked --lib。Swift 通过 UniFFI 调用，底层的 prost-reflect 使用编译时固定的 schema，在 Swift 边界使用原字段名、数字枚举和字符串形式的 64 位整数。中继只接收 Noise 密文。

在 Apple Silicon 上，先执行 scripts/wire iPhone 或 scripts/wire ipa 再运行 xcodegen generate。两者分别生成模拟器和设备静态库，切换目标时重新运行。绑定与静态库由同一份 Cargo.lock 生成，不提交生成文件。

## 上游文件校验值

| 文件 | SHA-256 |
| --- | --- |
| src/noise/chunk.rs | 6f7b3b7ceecbfcb85fed823d9f98c6e96b01a3c22676d5a1a780097236a5e823 |
| src/noise/session.rs | 699dbd232d9cb96fb02cd1ec5dfb252388be10265f03bd9b07df34db4d4ec8a4 |
| proto/remote.proto | a4eed3b36ec0ad074e07d60c2af56894e205ba6d2a482150110156f989c04f34 |
