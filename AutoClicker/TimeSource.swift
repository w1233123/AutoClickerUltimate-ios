import Foundation
import Combine

/// 网络时间源（对应安卓版 TimeSource.java）
/// 北京 timeapi.io（毫秒）→ 苏宁（秒级）；拼多多（毫秒）；淘宝 mtop（毫秒）；京东 Date 头（秒级）
/// 同一源连测 3 次取「往返最小」的一次，latencyMs = RTT/2，serverTimeMs = 服务器时间 + latencyMs
final class TimeSource: ObservableObject {
    static let shared = TimeSource()
    static let names = ["北京", "拼多多", "淘宝", "京东"]

    @Published var ok = false
    @Published var latencyMs: Int64 = 0
    @Published var serverTimeMs: Int64 = 0
    @Published var syncedAtMs: Int64 = 0

    private init() {}

    static func name(_ src: Int) -> String {
        names[min(max(src, 0), names.count - 1)]
    }

    static func formatMs(_ epoch: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        f.dateFormat = "HH:mm:ss.SSS"
        return f.string(from: Date(timeIntervalSince1970: Double(epoch) / 1000.0))
    }

    func nowMs() -> Int64 {
        ok ? serverTimeMs + (nowMillis() - syncedAtMs) : nowMillis()
    }

    func offsetMs() -> Int64 {
        nowMs() - nowMillis()
    }

    @MainActor
    func sync(source: Int) async {
        var bestRtt = Int64.max
        var bestServer: Int64 = 0
        var bestEnd: Int64 = 0
        for _ in 0..<2 {
            if bestServer > 0 { break }
            for _ in 0..<3 {
                let before = nowMillis()
                let server = await TimeSource.fetch(source)
                let after = nowMillis()
                let rtt = after - before
                if server > 0 && rtt < bestRtt {
                    bestRtt = rtt
                    bestServer = server
                    bestEnd = after
                }
            }
        }
        if bestServer > 0 {
            latencyMs = bestRtt / 2
            serverTimeMs = bestServer + latencyMs
            syncedAtMs = bestEnd
            ok = true
        }
    }

    // MARK: - 抓取

    private static func fetch(_ source: Int) async -> Int64 {
        switch source {
        case 0: return await fetchBeijing()
        case 1: return await fetchPdd()
        case 2: return await fetchTaobao()
        default: return await fetchJD()
        }
    }

    private static func get(_ urlString: String) async -> Data? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        do {
            let (d, _) = try await URLSession.shared.data(for: req)
            return d
        } catch {
            return nil
        }
    }

    private static func shanghaiEpoch(_ y: Int, _ mo: Int, _ d: Int,
                                      _ h: Int, _ mi: Int, _ s: Int, _ ms: Int) -> Int64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone.current
        var comp = DateComponents()
        comp.year = y; comp.month = mo; comp.day = d
        comp.hour = h; comp.minute = mi; comp.second = s
        guard let date = cal.date(from: comp) else { return 0 }
        return Int64(date.timeIntervalSince1970 * 1000.0) + Int64(ms)
    }

    private static func fetchBeijing() async -> Int64 {
        let urls = [
            "https://timeapi.io/api/Time/current/zone?timeZone=Asia/Shanghai",
            "https://timeapi.io/api/time/current/zone?timeZone=Asia/Shanghai"
        ]
        for u in urls {
            if let d = await get(u),
               let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                let y = (obj["year"] as? NSNumber)?.intValue ?? 0
                let mo = (obj["month"] as? NSNumber)?.intValue ?? 0
                let dd = (obj["day"] as? NSNumber)?.intValue ?? 0
                let hh = (obj["hour"] as? NSNumber)?.intValue ?? 0
                let mi = (obj["minute"] as? NSNumber)?.intValue ?? 0
                let ss = (obj["seconds"] as? NSNumber)?.intValue ?? 0
                let ms = (obj["milliSeconds"] as? NSNumber)?.intValue ?? 0
                if y > 0 {
                    return shanghaiEpoch(y, mo, dd, hh, mi, ss, ms)
                }
            }
        }
        // 苏宁回退（秒级）
        if let d = await get("https://quan.suning.com/getSysTime.do"),
           let body = String(data: d, encoding: .utf8),
           let t = jsonStringValue(body, "sysTime1"), t.count >= 14 {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "Asia/Shanghai")
            f.dateFormat = "yyyyMMddHHmmss"
            if let date = f.date(from: String(t.prefix(14))) {
                return Int64(date.timeIntervalSince1970 * 1000.0)
            }
        }
        return 0
    }

    private static func fetchPdd() async -> Int64 {
        guard let d = await get("https://api.pinduoduo.com/api/server/_stm"),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let v = (obj["server_time"] as? NSNumber)?.int64Value, v > 0 else { return 0 }
        return v
    }

    private static func fetchTaobao() async -> Int64 {
        let urls = [
            "https://h5api.m.taobao.com/h5/mtop.common.getTimestamp/1.0/?api=mtop.common.getTimestamp&v=1.0&type=jsonp",
            "https://api.m.taobao.com/rest/api3.do?api=mtop.common.getTimestamp"
        ]
        for u in urls {
            guard let d = await get(u), let body = String(data: d, encoding: .utf8) else { continue }
            guard let a = body.firstIndex(of: "{"), let b = body.lastIndex(of: "}"), a < b else { continue }
            let sub = String(body[a...b])
            if let obj = try? JSONSerialization.jsonObject(with: Data(sub.utf8)) as? [String: Any],
               let data = obj["data"] as? [String: Any],
               let t = (data["t"] as? NSNumber)?.int64Value, t > 0 {
                return t
            }
        }
        return 0
    }

    private static func fetchJD() async -> Int64 {
        guard let url = URL(string: "https://www.jd.com/") else { return 0 }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse,
                  let ds = http.value(forHTTPHeaderField: "Date") else { return 0 }
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "GMT")
            f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            if let date = f.date(from: ds) {
                return Int64(date.timeIntervalSince1970 * 1000.0)
            }
        } catch {}
        return 0
    }

    private static func jsonStringValue(_ body: String, _ key: String) -> String? {
        guard let r = body.range(of: "\"\(key)\"") else { return nil }
        guard let q1 = body.range(of: "\"", range: r.upperBound..<body.endIndex) else { return nil }
        guard let q2 = body.range(of: "\"", range: q1.upperBound..<body.endIndex) else { return nil }
        return String(body[q1.upperBound..<q2.lowerBound])
    }
}
