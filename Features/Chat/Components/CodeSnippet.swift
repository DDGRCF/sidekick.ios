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
            HStack(spacing: 0) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .foregroundStyle(.mint)
                    .padding(.trailing, 8)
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
                .accessibilityLabel(copiedAt == nil ? NSLocalizedString("复制代码", comment: "") : NSLocalizedString("已复制", comment: ""))
                .accessibilityIdentifier("copyCode")
                .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                    checkClipboard()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { checkClipboard() }
                }
            }
            .font(.system(size: 15, weight: .medium))
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.10)).frame(height: 1) }
            ScrollView(.horizontal) {
                source.padding(16)
            }
        }
        .foregroundStyle(.white)
        .background(SidekickStyle.editor)
        .clipShape(.rect(cornerRadius: 18))
        .sheet(isPresented: $expanded) {
            NavigationStack {
                ScrollView([.vertical, .horizontal]) {
                    source.padding(20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .foregroundStyle(.white)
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
        .lineSpacing(6)
    }

    private var highlighted: AttributedString {
        var result = AttributedString(code)
        guard code.utf8.count < 32_768 else { return result }
        if filename == "git diff" || filename.hasSuffix(".diff") || filename.hasSuffix(".patch") {
            for line in code.split(separator: "\n") {
                guard let range = Range(line.startIndex..<line.endIndex, in: result) else { continue }
                if line.hasPrefix("@@") || line.hasPrefix("+++ ") || line.hasPrefix("--- ") {
                    result[range].foregroundColor = .cyan
                } else if line.hasPrefix("+") { result[range].foregroundColor = .mint }
                else if line.hasPrefix("-") { result[range].foregroundColor = Color(red: 1, green: 0.57, blue: 0.62) }
            }
            return result
        }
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
