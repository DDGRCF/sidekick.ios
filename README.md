# Sidekick for iPhone & iPad

面向 iPhone 和 iPad 的原生远程会话客户端。首版目标是在手机上配对工作站、查看历史、发送消息，并在切换网络或回到前台后恢复会话。

**需要 iOS / iPadOS 26.0 或更高版本。** 旧设备可从提交 `4f5b97f` 重新构建支持系统 17 的离线演示版。

当前可搜索五条示例会话、置顶多条会话、归档与恢复、复制对话 ID 和代码，分别输入和管理草稿。草稿保存在设备的应用偏好设置中，演示版不连接 Relay，也不发送消息。请勿输入敏感信息。

在 [iOS Actions](https://github.com/DDGRCF/sidekick.ios/actions/workflows/ios.yml) 选择成功的 main 构建，下载 Sidekick-unsigned。解压外层 ZIP 后按[免费自签步骤](docs/distribution.md)安装。此包未经 Apple 签名，不能直接点开安装。

## 开发

Linux 上编辑 Swift 和 project.yml，推送后查看 Actions 的构建日志和 Simulator-results。要在 macOS 复现，选择 Xcode 27.3、安装 XcodeGen 2.49.1，确保有系统 26 或以上的 iPhone 和 iPad 模拟器，在 iOS 仓库根目录执行以下命令。

```sh
xcodegen generate
scripts/build iPhone
scripts/build iPad
scripts/build ipa
```

最后一条命令在 build/ 生成设备包、SHA256SUMS 和 commit.txt。模拟器测试使用干净安装的应用，测试报告中附有会话截图。

## 设计与仓库

- [iOS 设计语言 · 墨色工作台](docs/design-language.md) 定义布局、字体、交互与视觉验收标准。
- [技术栈与协议](docs/architecture.md) 说明 Swift、Rust 的职责和 V3 互操作要求。
- [Android 功能对齐进度](docs/android-parity.md) 列出当前操作和后续阶段。
- [目录结构与代码范式](docs/development.md) 规定文件归属、依赖方向、状态管理及测试方式。
- [构建与免费自签](docs/distribution.md) 说明如何在 Linux 开发、在 GitHub Actions 构建、在设备上安装。

可独立检出，也可在 [sidekick.nvim](https://github.com/DDGRCF/sidekick.nvim) 中作为 `app/ios` 开发。

```sh
git clone git@github.com:DDGRCF/sidekick.ios.git
```

在主仓库根目录同时检出服务端和客户端，用于核对协议。

```sh
git submodule update --init app/server app/ios
```
