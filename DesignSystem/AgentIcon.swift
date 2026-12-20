import SwiftUI

/// Matches Android ToolVisuals. The tool owns the mark, even when its provider changes.
struct AgentIcon: View {
    let tool: String
    var size: CGFloat = 22
    @Environment(\.colorScheme) private var scheme

    private var mark: String {
        let key = tool.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch key {
        case "agy": return "antigravity"
        case "codex", "claude", "openai", "opencode", "devin", "grok", "antigravity", "pi", "omp", "shell":
            return key
        default: return "unknown"
        }
    }

    private var tint: Color {
        let dark = scheme == .dark
        switch mark {
        case "antigravity": return dark ? Color(red: 0.38, green: 0.65, blue: 0.98) : Color(red: 0.15, green: 0.39, blue: 0.92)
        case "omp": return dark ? Color(red: 0.65, green: 0.55, blue: 0.98) : Color(red: 0.49, green: 0.23, blue: 0.93)
        case "shell": return dark ? Color(red: 0.25, green: 0.73, blue: 0.31) : Color(red: 0.08, green: 0.50, blue: 0.24)
        case "unknown": return .secondary
        default: return .primary
        }
    }

    var body: some View {
        Image("agent-" + (mark == "unknown" ? "shell" : mark))
            .resizable().scaledToFit()
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            // The Codex mark includes a white inset within its tile.
            .scaleEffect(mark == "codex" ? 1.1 : 1)
            .accessibilityHidden(true)
    }
}
