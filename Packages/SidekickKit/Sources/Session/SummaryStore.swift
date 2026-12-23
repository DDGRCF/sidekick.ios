import Foundation
import Observation

@MainActor @Observable
final class SummaryStore {
    enum Mode { case automatic, incremental, full }
    typealias Generate = @MainActor (SummaryInput, @escaping @MainActor (String) -> Void) async throws -> ConversationSummary

    private weak var library: DeviceLibrary?
    private let generate: Generate
    private(set) var titles: [String: String] = [:]
    private(set) var records: [String: ConversationSummary] = [:]
    private(set) var progress: [String: String] = [:]
    private(set) var errors: [String: String] = [:]
    @ObservationIgnored private var runs: [String: (id: UUID, latest: Int, task: Task<Void, Never>)] = [:]

    init(library: DeviceLibrary? = nil, generate: @escaping Generate = LocalSummaryEngine.generate) {
        self.library = library
        self.generate = generate
        if let library { titles = (try? library.summaryTitles()) ?? [:] }
    }

    func title(_ key: String, fallback: String) -> String {
        let saved = titles[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? fallback : saved
    }

    func load(_ key: String) {
        guard records[key] == nil else { return }
        do {
            if let record = try library?.summary(key) {
                records[key] = record
                titles[key] = record.title
            }
        } catch { errors[key] = NSLocalizedString("无法读取本机概要。", comment: "") }
    }

    func refresh(_ key: String, messages: [ChatMessage], mode: Mode = .full) async {
        let automatic = mode == .automatic
        guard let end = messages.last else {
            if !automatic { errors[key] = NSLocalizedString("暂无可整理的消息。", comment: "") }
            return
        }
        let latest = SummaryInput.sequence(end, index: messages.count - 1)
        load(key)
        while let active = runs[key] {
            await active.task.value
            // The preceding attempt may have failed or had only an unanswered request.
            guard !Task.isCancelled, !active.task.isCancelled, latest > active.latest else { return }
        }
        guard !Task.isCancelled else { return }
        if let prior = records[key], latest < prior.covered {
            if !automatic { errors[key] = NSLocalizedString("现有概要已覆盖更新的消息。", comment: "") }
            return
        }
        let prior = mode == .full ? nil : records[key]
        if automatic, let prior, latest == prior.covered && end.id == prior.anchor { return }
        let id = UUID()
        errors[key] = nil
        progress[key] = prior != nil ? NSLocalizedString("正在更新概要…", comment: "") : NSLocalizedString("正在整理对话…", comment: "")
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.runs[key]?.id == id {
                    self.runs[key] = nil
                    self.progress[key] = nil
                }
            }
            do {
                try Task.checkCancellation()
                let preparation = Task.detached(priority: automatic ? .utility : .userInitiated) {
                    SummaryInput.prepare(messages, prior: prior, automatic: automatic)
                }
                let prepared = await withTaskCancellationHandler {
                    await preparation.value
                } onCancel: { preparation.cancel() }
                try Task.checkCancellation()
                guard let input = prepared else {
                    if !automatic {
                        self.errors[key] = prior == nil ? NSLocalizedString("还没有可用于标题的明确请求。", comment: "") : NSLocalizedString("暂无可合并的新内容。", comment: "")
                    }
                    return
                }
                let result = try await self.generate(input) { [weak self] text in
                    guard let self, self.runs[key]?.id == id else { return }
                    self.progress[key] = text
                }
                try Task.checkCancellation()
                guard self.runs[key]?.id == id else { return }
                if !result.generated && self.records[key]?.generated == true {
                    self.errors[key] = NSLocalizedString("系统模型暂不可用，已保留上次生成的概要。", comment: "")
                    return
                }
                try self.library?.saveSummary(result, id: key)
                self.records[key] = result
                self.titles[key] = result.title
            } catch is CancellationError {
            } catch let issue as MLXIssue {
                if self.runs[key]?.id == id { self.errors[key] = issue.localizedDescription }
            } catch {
                if self.runs[key]?.id == id { self.errors[key] = NSLocalizedString("更新失败，原有记录已保留。请稍后重试。", comment: "") }
            }
        }
        runs[key] = (id, latest, task)
        await task.value
    }

    func cancel(_ key: String) {
        runs.removeValue(forKey: key)?.task.cancel()
        progress[key] = nil
    }

    func forget(_ key: String) {
        cancel(key)
        records[key] = nil
        errors[key] = nil
        titles[key] = nil
    }

    func reset() {
        for run in runs.values { run.task.cancel() }
        runs = [:]
        progress = [:]
        errors = [:]
        records = [:]
        titles = [:]
    }
}
