import Foundation

enum SessionSignal: String, Codable, Hashable, Sendable {
    case idle, working, approval, question, failed, finished, disconnected

    var label: String {
        switch self {
        case .idle: NSLocalizedString("等待任务", comment: "")
        case .working: NSLocalizedString("正在处理", comment: "")
        case .approval: NSLocalizedString("等待审批", comment: "")
        case .question: NSLocalizedString("等待回答", comment: "")
        case .failed: NSLocalizedString("任务异常", comment: "")
        case .finished: NSLocalizedString("本轮已结束", comment: "")
        case .disconnected: NSLocalizedString("连接已断开", comment: "")
        }
    }

    var icon: String {
        switch self {
        case .working: "terminal.fill"
        case .approval: "hand.raised.fill"
        case .question: "questionmark.bubble.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .finished: "checkmark.circle.fill"
        case .disconnected: "wifi.slash"
        case .idle: "clock"
        }
    }

    var pending: Bool { self == .approval || self == .question }

    static func resolve(connected: Bool, requests: [Int], running: Bool, failed: Bool) -> Self {
        guard connected else { return .disconnected }
        if let first = requests.first { return first == 1 ? .approval : .question }
        if failed { return .failed }
        return running ? .working : .idle
    }
}

#if os(iOS)
import ActivityKit

struct SessionAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let phase: SessionSignal
        let pending: Int
        let since: Date
    }
    let tool: String
}
#endif
