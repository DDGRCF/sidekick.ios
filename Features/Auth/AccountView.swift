import SwiftUI
import AuthenticationServices

struct AccountView: View {
    @Bindable var account: AccountModel
    @Environment(\.webAuthenticationSession) private var browser
    @Environment(\.scenePhase) private var phase
    @State private var demo = false
    @State private var code = ""

    var body: some View {
        NavigationStack {
            switch account.screen {
            case .stations:
                StationsView(account: account)
            default:
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        TerminalMark(size: 44)
                        switch account.screen {
                        case .login:
                            login
                        case .verify(_, let secret):
                            verification(secret)
                        case .recovery(let codes, _):
                            recovery(codes)
                        case .stations:
                            EmptyView()
                        }
                        if let message = account.error {
                            Label(message, systemImage: "exclamationmark.circle")
                                .accessibilityIdentifier("loginError")
                                .foregroundStyle(.red)
                                .font(.subheadline)
                        }
                        if account.busy { ProgressView().frame(maxWidth: .infinity) }
                    }
                    .disabled(account.busy)
                    .frame(maxWidth: 440, alignment: .leading)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 52)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(SidekickStyle.paper)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("外观", systemImage: "circle.lefthalf.filled") {
                            AppearancePicker().pickerStyle(.inline)
                        }.accessibilityIdentifier("appearance")
                    }
                }
            }
        }
        .task { await account.restore() }
        .fullScreenCover(isPresented: $demo) { WorkspaceView() }
        .overlay {
            if phase != .active {
                SidekickStyle.paper.ignoresSafeArea()
            }
        }
    }

    @ViewBuilder private var login: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sidekick").font(.largeTitle.bold())
            Text("在这里继续工作站上的对话。")
                .foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 8) {
            Text("中继地址").font(.subheadline.weight(.medium))
            TextField("https://relay.example.com", text: $account.address)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(16)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                .accessibilityIdentifier("relayAddress")
            Text("仅使用受信任的中继。登录后会在该账号下登记这台设备。")
                .font(.footnote).foregroundStyle(.secondary)
        }
        VStack(spacing: 12) {
            Button {
                Task {
                    await account.login { url in
                        try await browser.authenticate(using: url, callbackURLScheme: "sidekick")
                    }
                }
            } label: {
                Text("通过 GitHub 登录").font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("githubLogin")
            Button("浏览离线示例") { demo = true }
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("openDemo")
        }
    }

    @ViewBuilder private func verification(_ secret: String?) -> some View {
        Text(secret == nil ? "两步验证" : "设置验证器").font(.title.bold())
        if let secret {
            Text("在验证器中手动添加以下密钥，再输入生成的动态验证码。")
            Text(secret).font(.body.monospaced()).textSelection(.enabled).privacySensitive()
        } else {
            Text("输入验证器的动态验证码或未使用的恢复码。")
        }
        TextField("验证码", text: $code)
            .textContentType(.oneTimeCode)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .textFieldStyle(.roundedBorder)
            .privacySensitive()
        Button("验证") {
            let submitted = code
            code = ""
            Task { await account.verify(submitted) }
        }
        .buttonStyle(.borderedProminent)
        .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        Button("返回登录") {
            code = ""
            account.cancelChallenge()
        }
    }

    @ViewBuilder private func recovery(_ codes: [String]) -> some View {
        Text("保存恢复码").font(.title.bold())
        Text("每条恢复码只能使用一次。离开后无法再次查看，请先安全保存。")
        Text(codes.joined(separator: "\n")).font(.body.monospaced()).lineSpacing(6)
            .textSelection(.enabled).privacySensitive()
        Button("已保存，继续") { Task { await account.finishEnrollment() } }
            .buttonStyle(.borderedProminent)
    }
}
