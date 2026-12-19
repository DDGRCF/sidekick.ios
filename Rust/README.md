# iOS 通信核心

src/noise/{session,chunk}.rs 与 proto/remote.proto 来自 DDGRCF/sidekick.server 的 1a552437ea8723a6a166a9618e45e58a299691f2，分别对应 src/noise 和 proto/sidekick/v1。更新时一起核对握手、重组上限和协议字段。保持 Noise 源文件原样。Linux 在此目录运行 cargo test --locked --lib。Swift 通过 UniFFI 调用，底层的 prost-reflect 使用编译时固定的 schema，在 Swift 边界使用原字段名、数字枚举和字符串形式的 64 位整数。中继只接收 Noise 密文。

在 Apple Silicon 上，先执行 scripts/wire iPhone 或 scripts/wire ipa 再运行 xcodegen generate。两者分别生成模拟器和设备静态库，切换目标时重新运行。绑定与静态库由同一份 Cargo.lock 生成，不提交生成文件。
