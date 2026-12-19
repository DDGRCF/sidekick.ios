# Sidekick for iPhone & iPad

面向 iPhone 和 iPad 的原生远程会话客户端。首版目标是在手机上配对工作站、查看历史、发送消息，并在切换网络或回到前台后恢复会话。

**当前处于设计阶段。** 还没有 Xcode 工程、可运行的客户端或 IPA。以下文档描述计划和验收条件。

- [技术栈与协议](docs/architecture.md) 说明 Swift、Rust 的职责和 V3 互操作要求。
- [构建与免费自签](docs/distribution.md) 说明如何在 Linux 开发、在 GitHub Actions 构建、在设备上安装。

可独立检出，也可在 [sidekick.nvim](https://github.com/DDGRCF/sidekick.nvim) 中作为 `app/ios` 开发。

```sh
git clone git@github.com:DDGRCF/sidekick.ios.git
```

在主仓库根目录同时检出服务端和客户端，用于核对协议。

```sh
git submodule update --init app/server app/ios
```
