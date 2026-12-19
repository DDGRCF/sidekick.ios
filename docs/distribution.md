# Linux 开发、云端构建与免费自签

开发者可使用 Linux 和个人 Apple 账号在自己的设备上测试。GitHub 负责构建，设备负责签名。首次真机安装和续签仍需在设备上验证。

## GitHub Actions 构建

[工作流](../.github/workflows/ios.yml)放在 iOS 仓库。Apple SDK 编译与模拟器测试使用 GitHub 托管的 macOS 运行器。

| 触发条件 | 工作与产物 |
| --- | --- |
| 拉取请求 | 生成工程，在 iPhone 和 iPad 模拟器上验证会话导航与重启后的草稿，保存测试报告。 |
| main 非纯 Markdown 推送或手动构建 | 并行运行两类模拟器测试，同时针对 generic/platform=iOS 构建 Release，设置 CODE_SIGNING_ALLOWED=NO。将设备版应用放入 Payload/Sidekick.app，压缩为 Sidekick-unsigned.ipa，附提交号和 SHA-256，上传到 Actions Artifacts。 |

工作流使用 [xcode-27 镜像](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)，通过 DEVELOPER_DIR 选择 Xcode 27.3，记录 Xcode、Swift 与 SDK 版本。固定 XcodeGen 2.49.1 并校验下载摘要。打包前核对主程序为 iOS 真机 arm64 且最低系统为 26.0。流程不需要 Apple 账号、签名证书或设备配对文件。测试仅使用虚构会话。

安装前确认设备已运行 iOS / iPadOS 26 或更新系统。模拟器以运行器上实际可用的系统为准，较新模拟器通过不代表已经在 26.0 真机上验证。

## 每台设备首次安装

1. 按 [SideStore 准备指南](https://docs.sidestore.io/docs/installation/prerequisites) 在 Linux 安装 iLoader，在设备安装 LocalDevVPN。通过 USB 连接、解锁并信任电脑。
2. 按 [安装指南](https://docs.sidestore.io/docs/installation/install) 在 iLoader 登录 Apple 账号，安装 SideStore 稳定版。按系统提示信任开发者、开启开发者模式并重启。
3. 连接 Wi-Fi，开启 LocalDevVPN，在 SideStore 登录相同账号并先刷新 SideStore 本身。
4. 构建可用后，下载并解压 Actions 产物的外层 ZIP，保留 IPA 文件。核对摘要后，在 SideStore 的 My Apps 页面点加号，选择 IPA 完成本机签名和安装。

## 更新与续签

[Apple 免费个人团队](https://developer.apple.com/help/account/basics/about-your-developer-account)的描述文件有效期为 7 天，每台设备最多安装 3 个此类应用，SideStore 自身占一个名额。建议第 5 天检查并刷新 SideStore 和 Sidekick，确认两者到期时间都已更新。续签同一版本无需重新构建。若 SideStore 已失效，回到电脑用 iLoader 恢复。

更新时保持相同账号和应用标识，先尝试覆盖安装。若签名身份变化导致 Keychain 不可访问，应重新登录和配对。首版只做主应用，避免额外扩展占用标识或引入额外签名要求。
