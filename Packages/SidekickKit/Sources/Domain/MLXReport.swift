import Foundation

enum MLXChoice: String, CaseIterable, Identifiable, Sendable {
    case small = "Qwen3-0.6B-4bit"
    case medium = "Qwen3-1.7B-4bit"

    var id: String { rawValue }
    var label: String { self == .small ? "Qwen3 0.6B" : "Qwen3 1.7B" }
    var revision: String {
        self == .small ? "73e3e38d981303bc594367cd910ea6eb48349da8" : "3b1b1768f8f8cf8351c712464f906e86c2b8269e"
    }

    struct Asset: Sendable {
        let name: String
        let bytes: Int64
        let digest: String
    }

    var assets: [Asset] {
        [
            Asset(name: "config.json", bytes: 937, digest: self == .small
                ? "15d3ac26c043ae477273ed5802ee0f0b33bb14f18c9d3dd70910c02d906e3f1f"
                : "507a6701220524eb8b283425bf0856a9ae4f21f4052e563896ddd668994b1dc7"),
            Asset(name: "tokenizer_config.json", bytes: 9706,
                  digest: "253153d0738ceb4c668d2eff957714dd2bea0b56de772a9fdccd96cbf517e6a0"),
            Asset(name: "tokenizer.json", bytes: 11422654,
                  digest: "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
            Asset(name: "model.safetensors", bytes: self == .small ? 335450584 : 968080210, digest: self == .small
                ? "392e8d466d56100ada00eb82031fb854297fc9e389b7d303eba3af114e87bce2"
                : "0e86d9677e519323849eac1bc272caae88567a481ff188c431f70be543d9995f")
        ]
    }

    var bytes: Int64 { assets.reduce(0) { $0 + $1.bytes } }
}

enum MLXIssue: LocalizedError {
    case invalid, unavailable, busy, inactive
    var errorDescription: String? {
        switch self {
        case .invalid: NSLocalizedString("模型返回的概要不完整，已保留原记录。请重试或切换模型。", comment: "")
        case .unavailable: NSLocalizedString("本地模型文件不可用，请在端侧模型设置中重新下载。", comment: "")
        case .busy: NSLocalizedString("另一个会话正在使用本地模型，请稍后重试。", comment: "")
        case .inactive: NSLocalizedString("请在应用前台使用 MLX 生成概要。", comment: "")
        }
    }
}

private struct MLXReport: Decodable {
    let title: String
    let progress: String
    let status: String
}

extension SummaryInput {
    func mlxResult(_ raw: String, model: MLXChoice) throws -> ConversationSummary {
        let output = raw.components(separatedBy: "</think>").last ?? raw
        guard !output.contains("<think>"), let first = output.firstIndex(of: "{"),
              let last = output.lastIndex(of: "}"), first < last,
              let report = try? JSONDecoder().decode(MLXReport.self, from: Data(output[first...last].utf8)),
              !report.progress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !report.status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MLXIssue.invalid }
        var summary = result(title: report.title, progress: report.progress, status: report.status)
        summary.engine = "MLX · " + model.label
        return summary
    }
}
