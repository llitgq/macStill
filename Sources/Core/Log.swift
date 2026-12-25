// Core 统一日志:全项目唯一写日志入口,落 ~/Library/Logs/macStill/app.log 并同步 stderr
import Foundation

enum Log {
    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/macStill", isDirectory: true)
    static let file = dir.appendingPathComponent("app.log")
    private static let queue = DispatchQueue(label: "com.macstill.log")
    private static var handle: FileHandle?
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func boot() {
        queue.sync {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: file.path) {
                FileManager.default.createFile(atPath: file.path, contents: nil)
            }
            handle = try? FileHandle(forWritingTo: file)
            try? handle?.seekToEnd()
        }
    }

    static func info(_ msg: String) { write("INFO", msg) }
    static func error(_ msg: String) { write("ERROR", msg) }

    private static func write(_ level: String, _ msg: String) {
        let line = "\(formatter.string(from: Date())) [\(level)] \(msg)\n"
        let data = Data(line.utf8)
        queue.sync {
            try? handle?.write(contentsOf: data)
            try? FileHandle.standardError.write(contentsOf: data)
        }
    }
}
