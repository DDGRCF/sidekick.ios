import SwiftUI

struct CodeSnippet: View {
    let filename: String
    let code: String
    let query: String
    @State private var expanded = false
    @State private var copiedAt: Int?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .foregroundStyle(.mint)
                Text(AttributedString(filename).marking(query))
                    .font(.footnote.monospaced().weight(.medium))
                Spacer(minLength: 0)
                Button {
                    expanded = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("展开代码")
                .accessibilityIdentifier("expandCode")
                Button {
                    UIPasteboard.general.string = code
                    copiedAt = UIPasteboard.general.changeCount
                } label: {
                    Image(systemName: copiedAt == nil ? "doc.on.doc" : "checkmark")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copiedAt == nil ? "复制代码" : "已复制")
                .accessibilityIdentifier("copyCode")
                .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                    checkClipboard()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { checkClipboard() }
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)
            .background(.white.opacity(0.06))
            ScrollView(.horizontal) {
                source.padding(16)
            }
        }
        .foregroundStyle(.white)
        .background(SidekickStyle.editor)
        .clipShape(.rect(cornerRadius: 16))
        .sheet(isPresented: $expanded) {
            NavigationStack {
                ScrollView([.vertical, .horizontal]) {
                    source.padding(20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(SidekickStyle.editor)
                .navigationTitle(filename)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("完成") { expanded = false }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: code)
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private func checkClipboard() {
        if let copiedAt, copiedAt != UIPasteboard.general.changeCount { self.copiedAt = nil }
    }

    private var source: some View {
        let count = code.split(separator: "\n", omittingEmptySubsequences: false).count
        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text((1...count).map { String($0) }.joined(separator: "\n"))
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.white.opacity(0.54))
                .accessibilityHidden(true)
            Text(highlighted.marking(query))
                .foregroundStyle(.white)
                .textSelection(.enabled)
        }
        .fixedSize()
        .font(expanded ? .body.monospaced() : .footnote.monospaced())
        .lineSpacing(5)
    }

    // Only the sample snippets use this palette. Copy always uses the original source.
    private var highlighted: AttributedString {
        var result = AttributedString(code)
        let tokens = ["struct", "private", "var", "some", "enum", "case", "SELECT", "FROM",
                      "WHERE", "ORDER", "LIMIT", "AND", "DESC", "BY", "git"]
        for match in code.matches(of: /"[^"\n]*"|@?\w+/) {
            let word = String(match.output)
            guard let range = Range(match.range, in: result) else { continue }
            if word.hasPrefix("\"") {
                result[range].foregroundColor = .mint
            } else if tokens.contains(word) {
                result[range].foregroundColor = Color(red: 0.83, green: 0.72, blue: 1)
            } else if word.first?.isUppercase == true || word.hasPrefix("@") {
                result[range].foregroundColor = .cyan
            }
        }
        return result
    }
}
