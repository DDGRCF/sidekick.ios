import Foundation

enum InlineMedia {
    case image, video, markdown, text, pdf, html, svg, file

    init(name: String, mime: String, kind: Int) {
        let type = mime.lowercased().split(separator: ";").first.map(String.init) ?? ""
        let ext = (name as NSString).pathExtension.lowercased()
        if ext == "svg" || type == "image/svg+xml" { self = .svg }
        else if ["html", "htm"].contains(ext) || type == "text/html" { self = .html }
        else if ext == "pdf" || type == "application/pdf" { self = .pdf }
        else if ["md", "markdown"].contains(ext) || type == "text/markdown" { self = .markdown }
        else if kind == 1 || type.hasPrefix("image/") || ["jpeg","jpg","png","gif","webp","heic","avif"].contains(ext) { self = .image }
        else if kind == 2 || type.hasPrefix("video/") || ["mp4","mov","m4v"].contains(ext) { self = .video }
        else if type.hasPrefix("text/") || type == "application/json" ||
            ["txt","json","csv","tsv","log","diff","yaml","yml","swift","py","rs","js","ts"].contains(ext) { self = .text }
        else { self = .file }
    }

    func automaticLimit(size: Int) -> Int? {
        guard size > 0 else { return nil }
        let limit: Int
        switch self {
        case .image: limit = 6 * 1024 * 1024
        case .video: limit = 1024 * 1024
        case .file: return nil
        default: limit = 512 * 1024
        }
        return size <= limit ? limit : nil
    }
}
