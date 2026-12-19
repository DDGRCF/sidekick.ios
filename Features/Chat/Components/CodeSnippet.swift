import SwiftUI

struct CodeSnippet: View {
    let filename: String
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .foregroundStyle(.mint)
                Text(filename)
                    .font(.footnote.monospaced().weight(.medium))
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copied ? "已复制" : "复制代码")
                .accessibilityIdentifier("copyCode")
                .task(id: copied) {
                    guard copied else { return }
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { copied = false }
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)
            .background(.white.opacity(0.06))
            ScrollView(.horizontal) {
                Text(highlighted)
                    .font(.footnote.monospaced())
                    .lineSpacing(5)
                    .fixedSize()
                    .textSelection(.enabled)
                    .padding(16)
            }
        }
        .foregroundStyle(.white)
        .background(Color(red: 0.09, green: 0.11, blue: 0.17), in: .rect(cornerRadius: 16))
        .clipShape(.rect(cornerRadius: 16))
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
