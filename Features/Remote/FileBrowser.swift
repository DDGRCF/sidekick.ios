import SwiftUI
import QuickLook

struct FileBrowser: View {
    let chat: RemoteChat
    let path: String
    let directory: Bool
    let attach: (String) -> Void
    @State private var rows: [Fields] = []
    @State private var bytes = Data()
    @State private var more = false
    @State private var binary = false
    @State private var document: PreviewFile?
    @State private var preview: URL?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.red) }
            if loading { ProgressView() }
            if directory {
                ForEach(rows.indices, id: \.self) { i in
                    let name = rows[i].string("name")
                    let child = path.isEmpty ? name : path + "/" + name
                    let folder = rows[i].flag("is_dir")
                    NavigationLink {
                        FileBrowser(chat: chat, path: child, directory: folder, attach: attach)
                    } label: {
                        Label(name, systemImage: folder ? "folder" : "doc")
                    }
                }
            } else {
                Button("引用文件", systemImage: "at") { attach(path) }
                if let document {
                    Button("预览文件", systemImage: "eye") { preview = document.url }
                } else if !binary && !bytes.isEmpty {
                    CodeSnippet(filename: (path as NSString).lastPathComponent, code: String(decoding: bytes, as: UTF8.self),
                                query: "")
                }
                if more { Button("加载更多") { Task { await read() } }.disabled(loading) }
            }
        }
        .navigationTitle(path.isEmpty ? NSLocalizedString("工作区", comment: "") : (path as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .quickLookPreview($preview)
        .task { if bytes.isEmpty && rows.isEmpty && document == nil { await read() } }
    }

    private func read() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            var fields: Fields = ["session_id": chat.entry.sessionID, "cwd": chat.entry.cwd, "rel_path": path]
            if directory {
                let response = try await chat.link.call("list_dir", fields, "list_dir_resp")
                rows = response.rows("entries")
                if response.flag("truncated") { error = NSLocalizedString("仅显示部分目录项，请使用搜索。", comment: "") }
            } else {
                repeat {
                    try Task.checkCancellation()
                    fields["offset"] = String(bytes.count)
                    fields["limit"] = 32 * 1024
                    let page = try await chat.link.call("read_file", fields, "read_file_resp")
                    binary = binary || page.flag("is_binary")
                    let limit = 256 * 1024
                    guard let data = page.bytes("data"), bytes.count + data.count == page.number("next_offset"),
                          bytes.count + data.count <= limit else { throw LinkError.invalid }
                    if binary && (page.flag("truncated") || page.number("total_size") > limit) {
                        throw LinkError.rejected(NSLocalizedString("工作区二进制文件无法完整读取，仍可引用。", comment: ""))
                    }
                    bytes.append(data)
                    more = !page.flag("eof") && !data.isEmpty && bytes.count < limit
                    if !more && !page.flag("eof") { error = NSLocalizedString("已达到文件预览上限。", comment: "") }
                    if binary && page.flag("eof") {
                        guard bytes.count == page.number("total_size") else { throw LinkError.invalid }
                        document = try PreviewFile(data: bytes, name: path)
                        bytes.removeAll()
                    }
                } while binary && more
            }
        } catch { self.error = error.localizedDescription }
    }
}
