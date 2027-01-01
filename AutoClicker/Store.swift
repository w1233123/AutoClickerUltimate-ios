import Foundation

/// 存档目录：Documents/自动点击器终极版/（与安卓版同名目录；Info.plist 开了文件共享，可在「文件」App 里看到）
/// 文件：scripts.json（与安卓版同格式）、autoclicker.log
public enum Store {
    public static var appDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("自动点击器终极版", isDirectory: true)
    }

    public static var scriptsFile: URL { appDir.appendingPathComponent("scripts.json") }
    public static var logFile: URL { appDir.appendingPathComponent("autoclicker.log") }

    public static func ensureAppDir() {
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
    }

    /// 真实写一个探测文件判断可写
    public static func writable(_ dir: URL) -> Bool {
        let probe = dir.appendingPathComponent(".write_test")
        let ok = FileManager.default.createFile(atPath: probe.path, contents: Data([1]))
        let exists = FileManager.default.fileExists(atPath: probe.path)
        try? FileManager.default.removeItem(at: probe)
        return ok && exists
    }

    public static func load() -> [Script] {
        guard let data = try? Data(contentsOf: scriptsFile) else { return [] }
        do {
            return try JSONDecoder().decode([Script].self, from: data)
        } catch {
            Log.w("load scripts failed: \(error)")
            return []
        }
    }

    @discardableResult
    public static func save(_ list: [Script]) -> Bool {
        ensureAppDir()
        guard writable(appDir) else {
            Log.w("save scripts failed: dir not writable \(appDir.path)")
            return false
        }
        do {
            let data = try JSONEncoder().encode(list)
            try data.write(to: scriptsFile, options: .atomic)
            let attrs = try? FileManager.default.attributesOfItem(atPath: scriptsFile.path)
            let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            if size == 0 {
                Log.w("save verify failed: file empty \(scriptsFile.path)")
                return false
            }
            return true
        } catch {
            Log.w("save scripts failed: \(error) path=\(scriptsFile.path)")
            return false
        }
    }

    public static func findById(_ list: [Script], _ id: String) -> Script? {
        list.first(where: { $0.id == id })
    }

    public static func deleteById(_ id: String) {
        var all = load()
        all.removeAll(where: { $0.id == id })
        _ = save(all)
    }
}

/// 诊断日志
public enum Log {
    private static let queue = DispatchQueue(label: "autoclicker.log")

    private static func stamp(_ ms: Int64) -> String {
        let day = ms % 86400000
        let h = day / 3600000
        let m = (day % 3600000) / 60000
        let s = (day % 60000) / 1000
        let milli = day % 1000
        return String(format: "%02d:%02d:%02d.%03d", h, m, s, milli)
    }

    public static func w(_ msg: String) {
        let line = "\(stamp(nowMillis())) \(msg)\n"
        guard let data = line.data(using: .utf8) else { return }
        queue.async {
            Store.ensureAppDir()
            let url = Store.logFile
            if FileManager.default.fileExists(atPath: url.path),
               let h = try? FileHandle(forWritingTo: url) {
                defer { try? h.close() }
                _ = try? h.seekToEnd()
                try? h.write(contentsOf: data)
            } else {
                try? data.write(to: url)
            }
        }
    }
}
