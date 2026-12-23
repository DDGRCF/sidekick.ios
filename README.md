# Docklet for iPhone & iPad

面向 iPhone 和 iPad 的原生远程会话客户端。通过中继连接工作站，阅读代码、发送消息、处理审批和查看工作区改动。

**需要 iOS / iPadOS 26.0 或更高版本。** 旧设备可从提交 `4f5b97f` 重新构建支持系统 17 的离线演示版。

界面、实时活动和权限说明支持简体中文和英文，默认跟随系统。需要单独切换时，在系统「设置 → App → Docklet → 语言」中选择。

## 连接真实工作站

1. 确认中继地址。默认与 Android 正式版一致，自建中继填写系统信任的 HTTPS 地址，只含主机和可选端口。
2. 点「通过 GitHub 登录」，在系统浏览器中授权。按提示输入验证器动态码或恢复码。若首次绑定验证器，先安全保存一次性恢复码。
3. 登录后会向中继登记当前设备，并显示账号下的工作站。下拉刷新在线状态。退出会清除本机登录凭据，不会删除中继设备记录。再次授权可能产生新的设备记录。
4. 在工作站生成配对二维码，在手机点「配对工作站」。可以扫码、粘贴二维码内容，或输入六位配对码和配套的一次性 PSK。退出登录会清除配对记录。
5. 在「进行中」打开会话，或用右上角新建按钮选择工具和目录。历史记录先以只读方式打开，支持恢复的会话会显示「继续这段对话」。子任务只读。
6. 输入栏的加号提供照片、文件、工作区路径、命令和旁白追问。选择本机文件或照片后，可点文件名预览、逐个移除。点「上传并引用」后上传到工作区并在草稿中插入路径，最后点发送。移除草稿中的路径不会删除已上传的文件。长按消息可复制或分享，右边箭头可引用。
7. 更多菜单提供模型、权限、交接、上下文压缩、工作区改动与结束会话。在模型设置中可以把当前模型与推理强度设为该工作站上此工具的默认值。停止生成只中断当前回复。审批直接显示在对话输入框上方，点标题可收起或展开，点气泡可补充反馈。收起不代表同意或拒绝。

点顶部会话标题或长按历史记录可打开「对话概要」。设备端一次生成标题和概要，点刷新可同时更新，也可以选择「增量更新」或复制为 Markdown。账号菜单里的「端侧模型」可开启自动增量更新。系统模型不可用时显示本机摘录。离线副本可独立整理，无需连接工作站。

远程聊天的文字草稿在本机自动保存。重开同一工作站的同一会话可恢复，终端输入和引用不落盘。断线后点「重新连接」，先核对历史再决定是否重发。

需要离线阅读时，从会话更多菜单点「保存离线副本」，保存当前已加载的消息（含工具输出，不含附件文件），单份最多 8 MiB。在工作站页点「离线副本」可按标题或工作站查找、阅读及左滑删除。退出登录会删除远程草稿与离线副本。功能取决于 Bridge 版本、工具和会话类型，验收范围见[对齐进度](docs/android-parity.md)。

## 离线示例

点「浏览离线示例」可搜索五条示例会话、置顶多条会话、归档与恢复、复制对话 ID 和代码，分别输入和管理草稿。草稿保存在设备的应用偏好设置中，演示版不连接 Relay，也不发送消息。请勿输入敏感信息。

在 [iOS Actions](https://github.com/DDGRCF/sidekick.ios/actions/workflows/ios.yml) 选择成功的 main 构建，下载 Sidekick-unsigned。解压外层 ZIP 后按[免费自签步骤](docs/distribution.md)安装。此包未经 Apple 签名，不能直接点开安装。

## 开发

Linux 上编辑 Swift 和 project.yml，推送后查看 Actions 的构建日志和 Simulator-results。要在 macOS 复现，真机 IPA 选择 Xcode 26.6，模拟器选择 Xcode 27.3，安装 Rust 稳定工具链、rustup 和 XcodeGen 2.49.1，确保有系统 26 或以上的 iPhone 和 iPad 模拟器，在 iOS 仓库根目录执行以下命令。

```sh
scripts/wire iPhone
xcodegen generate
scripts/test-relay
scripts/test-chat
scripts/build iPhone
scripts/build iPad
scripts/wire ipa
scripts/build ipa
```

最后一条命令在 build/ 生成设备包、SHA256SUMS 和 commit.txt。模拟器测试使用干净安装的应用，测试报告中附有会话截图。

## 设计与仓库

- [iOS 设计语言 · 墨色工作台](docs/design-language.md) 定义布局、字体、交互与视觉验收标准。
- [技术栈与协议](docs/architecture.md) 说明 Swift、Rust 的职责和 V3 互操作要求。
- [Android 功能对齐进度](docs/android-parity.md) 列出当前操作和后续阶段。
- [目录结构与代码范式](docs/development.md) 规定文件归属、依赖方向、状态管理及测试方式。
- [构建与免费自签](docs/distribution.md) 说明如何在 Linux 开发、在 GitHub Actions 构建、在设备上安装。

可独立检出，也可在 Docklet 主仓库中作为 `ios` 开发。

```sh
git clone git@github.com:DDGRCF/sidekick.ios.git
```

在主仓库根目录同时检出服务端和客户端，用于核对协议。

```sh
git submodule update --init server ios
```
