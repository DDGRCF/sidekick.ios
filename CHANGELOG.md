# Changelog

## [Unreleased]

### Features
- 重绘工作站与对话页，支持搜索、单会话置顶、代码复制和草稿预览、复制与清空。

- 升级到 Xcode 27.3 和 iOS / iPadOS 26，草稿编辑区采用原生 Liquid Glass，打包时检查最低系统版本。

- 新增 iPhone 和 iPad 本地会话演示、草稿持久化、模拟器界面测试与未签名 IPA 构建。

- 两类模拟器与真机构建独立并行运行，分别保存测试报告。

### Bug Fixes

- 加深 iPad 侧栏选中背景，提高深色模式下白字和草稿占位文字的对比度。

- 修正 lipo 参数顺序，使真机包在压缩前正确检查 arm64 架构。

### Docs
- 规定 SwiftUI 功能目录、Rust 与 Swift 边界、依赖注入和测试范式。

- 记录 Xcode 27.3、Swift 6.4.4、最低系统 26 与 Rust 协议核心的迁移边界。
- 记录 iPhone 和 iPad 客户端技术栈、V3 会话恢复、云端构建与免费自签方案。
