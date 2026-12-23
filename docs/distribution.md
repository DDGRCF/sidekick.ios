# 云端构建与 iPhone、iPad 免费自签

**iPad 需要 iPadOS 26.0 或更高版本。** 在「设置 → 通用 → 关于本机」查看系统版本。iPhone 与 iPad 共用同一个 IPA。首次安装准备一台 Linux 或 Windows 电脑、一根 USB 数据线、Wi-Fi 和免费 Apple 账号。无需 Mac，也无需把 Apple 账号、验证码或配对文件上传到 GitHub。

## GitHub Actions 构建

[工作流](../.github/workflows/ios.yml)放在 iOS 仓库。Apple SDK 编译与模拟器测试使用 GitHub 托管的 macOS 运行器。

| 触发条件 | 工作与产物 |
| --- | --- |
| 拉取请求 | 生成工程，在 iPhone 和 iPad 模拟器上验证会话导航与重启后的草稿，保存测试报告。 |
| main 非纯 Markdown 推送或手动构建 | 并行运行两类模拟器测试，同时针对 generic/platform=iOS 构建 Release，设置 CODE_SIGNING_ALLOWED=NO。将设备版应用放入 Payload/Sidekick.app，压缩为 Sidekick-unsigned.ipa，附提交号和 SHA-256，上传到 Actions Artifacts。 |

工作流使用 [xcode-27 镜像](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)，通过 DEVELOPER_DIR 选择 Xcode 27.3，记录 Xcode、Swift 与 SDK 版本。固定 XcodeGen 2.49.1 并校验下载摘要。打包前核对主程序为 iOS 真机 arm64 且最低系统为 26.0。流程不需要 Apple 账号、签名证书或设备配对文件。测试仅使用虚构会话。

安装前确认设备已运行 iOS / iPadOS 26 或更新系统。模拟器以运行器上实际可用的系统为准，较新模拟器通过不代表已经在 26.0 真机上验证。

构建通过 Swift Package Manager 获取固定版本 WebRTC 159.0.0。设备包同时包含 SidekickActivity.appex，安装时保留扩展并一同签名。移除扩展后无法显示实时活动。打包脚本会检查扩展二进制和主应用实时活动开关。

## 每台设备首次安装

1. 按 [SideStore 准备指南](https://docs.sidestore.io/docs/installation/prerequisites) 在电脑安装 iLoader。Linux 还需要 `usbmuxd`，Windows 按指南安装 iTunes。在 iPad 或 iPhone 上设置锁屏密码并安装 LocalDevVPN。通过 USB 连接、解锁并信任电脑。
2. 按 [安装指南](https://docs.sidestore.io/docs/installation/install) 在 iLoader 登录 Apple 账号，安装 SideStore 稳定版。按系统提示信任开发者、开启开发者模式并重启。
3. 连接 Wi-Fi，开启 LocalDevVPN，在 SideStore 登录相同账号并先刷新 SideStore 本身。
4. 登录 GitHub，在 [iOS Actions](https://github.com/DDGRCF/sidekick.ios/actions/workflows/ios.yml) 选择成功的 main 构建，下载 `Sidekick-unsigned`。在「文件」中只解压外层 ZIP，保留 `Sidekick-unsigned.ipa`。也可以在 Linux 解压后运行 `sha256sum -c SHA256SUMS`，再将 IPA 传到设备。
5. 保持 Wi-Fi 和 LocalDevVPN 已连接，在 SideStore 的 My Apps 页面点加号，选择 IPA 完成本机签名和安装。

## iPad 首次测试

- 打开「浏览离线示例」，横屏、竖屏和缩小窗口各试一次。切换会话、展开代码、输入草稿，确认键盘不会挡住输入框，重启后草稿仍在。
- 在「浏览离线示例」里打开任一示例，点顶部「本地演示」查看概要。打开「端侧模型设置」确认可用性。设备支持时核对生成的主题、进展与状态，设备暂不支持时核对「本机摘录」和原文，点复制检查 Markdown。这个步骤无需登录或连接工作站。
- 按[工作站连接流程](../README.md#连接真实工作站)登录并扫码配对。在测试目录发一条消息，核对流式回复、断线重连及历史是否重复。选两个无敏感信息的小文件，逐个预览并移除其中一个。点「上传并引用」，核对草稿中只有一个路径，发送后再验证附件下载和预览。
- 从会话菜单保存离线副本，断网后到「工作站 → 离线副本」核对内容。测试期间保持登录，退出登录会清除远程草稿和离线副本。
- 记录 iPad 型号、系统版本、构建包内的 `commit.txt` 和复现步骤。截图时遮住账号信息、配对码和二维码。

## 更新与续签

[Apple 免费个人团队](https://developer.apple.com/help/account/basics/about-your-developer-account)的描述文件有效期为 7 天，每台设备最多安装 3 个此类应用，SideStore 自身占一个名额。建议第 5 天检查并刷新 SideStore 和 Sidekick，确认两者到期时间都已更新。续签同一版本无需重新构建。若 SideStore 已失效，回到电脑用 iLoader 恢复。

更新时保持相同账号和应用标识，先尝试覆盖安装。若签名身份变化导致 Keychain 不可访问，应重新登录和配对。首版只做主应用，避免额外扩展占用标识或引入额外签名要求。
