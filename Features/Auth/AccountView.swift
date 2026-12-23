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
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.center, for: .alignment)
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
        VStack(spacing: 12) {
            ConnectionMark()
            Text("Docklet")
                .font(.system(size: 44, weight: .semibold, design: .rounded))
            Text("连接工作站，继续开发会话")
                .font(.body).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 12)
        VStack(alignment: .leading, spacing: 12) {
            Text("中继地址").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Image(systemName: "network").foregroundStyle(.secondary)
                TextField("https://relay.example.com", text: $account.address)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.callout.monospaced())
                    .accessibilityIdentifier("relayAddress")
            }
            .padding(.horizontal, 16).frame(minHeight: 56)
            .background(SidekickStyle.surface, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(SidekickStyle.rule) }
            Label("登录后会登记这台设备，请确认地址可信", systemImage: "lock")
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
                HStack(spacing: 12) {
                    Text("通过 GitHub 登录").font(.body.weight(.semibold))
                    Image(systemName: "arrow.right").font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(SidekickStyle.paper)
                .background(Color.primary, in: .rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("githubLogin")
            Button("浏览离线示例") { demo = true }
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("openDemo")
        }
    }

    @ViewBuilder private func verification(_ secret: String?) -> some View {
        Text(secret == nil ? NSLocalizedString("两步验证", comment: "") : NSLocalizedString("设置验证器", comment: "")).font(.title.bold())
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

private struct ConnectionMark: View {
    var body: some View {
        ZStack {
            Canvas { context, size in
                let tint = SidekickStyle.accent
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                for ring in [54, 70] {
                    let r = CGFloat(ring)
                    let rect = CGRect(x: center.x - r, y: center.y - r, width: 2*r, height: 2*r)
                    context.stroke(Path(ellipseIn: rect), with: .color(tint.opacity(0.15)), lineWidth: 1)
                }
                for side in [CGFloat(-1), CGFloat(1)] {
                    for lane in -6...6 {
                        var path = Path()
                        let start = CGPoint(x: center.x + side * 36, y: center.y + CGFloat(lane) * 2)
                        let end = CGPoint(x: center.x + side * size.width / 2, y: center.y + CGFloat(lane) * 11)
                        path.move(to: start)
                        path.addCurve(to: end,
                                      control1: CGPoint(x: center.x + side * 92, y: center.y - 46 * side),
                                      control2: CGPoint(x: center.x + side * 108, y: center.y + 44 * side))
                        let gradient = Gradient(colors: [tint.opacity(0.6), tint.opacity(0.32), .clear])
                        context.stroke(path, with: .linearGradient(gradient, startPoint: start, endPoint: end), lineWidth: 1)
                    }
                }
            }
            DockletMark(size: 76)
        }
        .frame(height: 152)
        .accessibilityHidden(true)
    }
}
