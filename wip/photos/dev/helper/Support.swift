import Foundation

/// Alfred's JSON output. Each mode writes one object of items to stdout.
enum Alfred {
    static func write(_ items: [[String: Any]]) {
        let data = try! JSONSerialization.data(withJSONObject: ["items": items])
        // write(2) rather than FileHandle: if the Script Filter was stopped by a newer keystroke
        // the pipe has no reader, and the helper should carry on with any work after answering.
        data.withUnsafeBytes { buf in
            var offset = 0
            while offset < buf.count {
                let n = Darwin.write(1, buf.baseAddress! + offset, buf.count - offset)
                if n <= 0 { break }
                offset += n
            }
        }
    }

    /// Closes stdout, so the script reading it hands the answer to Alfred while the helper
    /// carries on (writing thumbnails, refreshing the album list).
    static func finishOutput() {
        close(1)
    }

    static func message(_ title: String, _ subtitle: String = "") -> [String: Any] {
        ["title": title, "subtitle": subtitle, "valid": false]
    }
}

/// The workflow's cache folder.
struct Cache {
    let root: String
    var thumbs: String { root + "/thumbs" }
    var albums: String { root + "/albums.json" }

    init(root: String) {
        self.root = root
        try? FileManager.default.createDirectory(atPath: root + "/thumbs", withIntermediateDirectories: true)
    }

    func thumb(_ id: String) -> String {
        thumbs + "/" + id.replacingOccurrences(of: "/", with: "_") + ".jpg"
    }
}

/// Timings and events on stderr, which run-helper.zsh saves to helper.log in the cache while
/// Alfred's debugger is open, and discards otherwise.
enum Log {
    static let start = Date()

    static func write(_ message: String) {
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        FileHandle.standardError.write("\(ms) ms  \(message)\n".data(using: .utf8)!)
    }
}

let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("d MMM yyyy")
    return f
}()

let dateTimeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("EEE d MMM yyyy HH:mm")
    return f
}()

extension Int {
    /// "1 item", "1,324 items".
    func counted(_ singular: String, _ plural: String? = nil) -> String {
        let n = NumberFormatter.localizedString(from: NSNumber(value: self), number: .decimal)
        return "\(n) \(self == 1 ? singular : plural ?? singular + "s")"
    }
}
