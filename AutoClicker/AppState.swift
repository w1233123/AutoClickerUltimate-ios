import Foundation
import Combine
import UIKit

/// 全局状态（对应安卓版 AppState.java 的静态字段）
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var runningScript: Script?
    @Published var runningName = ""

    @Published var currentEditScript: Script?
    @Published var dirty = false

    @Published var timerEnabled = false
    @Published var targetHour = 0
    @Published var targetMinute = 0
    @Published var targetSecond = 0
    @Published var targetMillis = 0
    @Published var targetEpochMs: Int64 = 0
    @Published var timeSource = 0

    @Published var globalIntervalMs = 1000
    @Published var globalCount = 0
    @Published var globalOffset = false
    @Published var globalClickDurationMs = 60
    @Published var globalOffsetRadius = 6
    @Published var globalEnabled = false
    @Published var overrideNotices: [String] = []

    // 界面状态
    @Published var barVisible = false
    @Published var barMinimized = false
    @Published var menuOpen = false
    @Published var opPanelId: String?

    private init() {}

    // MARK: - 目标时刻

    func targetDesc() -> String {
        String(format: "%02d:%02d:%02d.%03d", targetHour, targetMinute, targetSecond, targetMillis)
    }

    func millisToTarget() -> Int64 {
        if targetEpochMs > 0 {
            let d = targetEpochMs - nowMillis()
            return d > 0 ? d : 0
        }
        return millisToTarget(targetHour, targetMinute, targetSecond, targetMillis)
    }

    func millisToTarget(_ h: Int, _ m: Int, _ s: Int, _ ms: Int) -> Int64 {
        let cal = Calendar.current
        let now = Date()
        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = h
        comps.minute = m
        comps.second = s
        comps.nanosecond = ms * 1_000_000
        guard let t = cal.date(from: comps) else { return 0 }
        var diff = t.timeIntervalSince(now) * 1000.0
        if diff < 0 {
            if diff > -60000 { return 0 }
            diff = t.addingTimeInterval(86400).timeIntervalSince(now) * 1000.0
        }
        return max(0, Int64(diff.rounded()))
    }

    func isTomorrow(_ h: Int, _ m: Int, _ s: Int, _ ms: Int) -> Bool {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: Date())
        comps.hour = h
        comps.minute = m
        comps.second = s
        comps.nanosecond = ms * 1_000_000
        guard let t = cal.date(from: comps) else { return false }
        return t.timeIntervalSinceNow * 1000.0 < -60000
    }

    func targetIsTomorrow() -> Bool {
        if targetEpochMs > 0 {
            let cal = Calendar.current
            let a = cal.ordinality(of: .day, in: .year, for: Date(timeIntervalSince1970: Double(targetEpochMs) / 1000.0))
            let b = cal.ordinality(of: .day, in: .year, for: Date())
            return a != b
        }
        return isTomorrow(targetHour, targetMinute, targetSecond, targetMillis)
    }

    func formatDuration(_ ms: Int64) -> String {
        let v = max(0, ms)
        let h = v / 3600000
        let mi = (v % 3600000) / 60000
        let s = (v % 60000) / 1000
        let milli = v % 1000
        return String(format: "%d时%02d分%02d秒.%03d毫秒", h, mi, s, milli)
    }

    // MARK: - 全局覆盖提示

    func addOverrideNotice(_ idx: Int, _ what: String) {
        let prefix = "序号\(idx) "
        if let i = overrideNotices.firstIndex(where: { $0.hasPrefix(prefix) }) {
            if !overrideNotices[i].contains(what) {
                overrideNotices[i] += "、" + what
            }
            return
        }
        overrideNotices.append("序号\(idx) \(what)已改动")
    }

    func clearOverrideNotices() {
        overrideNotices.removeAll()
    }

    // MARK: - 编辑当前脚本

    func setEditScript(_ s: Script) {
        currentEditScript = s
        dirty = false
    }

    func updateScript(_ body: (inout Script) -> Void) {
        guard var s = currentEditScript else { return }
        body(&s)
        currentEditScript = s
        dirty = true
    }

    func operation(_ id: String) -> Operation? {
        guard let s = currentEditScript else { return nil }
        if let o = s.ops.first(where: { $0.id == id }) { return o }
        for g in s.groups {
            if let o = g.ops.first(where: { $0.id == id }) { return o }
        }
        return nil
    }

    func updateOperation(_ id: String, _ body: (inout Operation) -> Void) {
        guard var s = currentEditScript else { return }
        if let i = s.ops.firstIndex(where: { $0.id == id }) {
            body(&s.ops[i])
        } else {
            for gi in s.groups.indices {
                if let i = s.groups[gi].ops.firstIndex(where: { $0.id == id }) {
                    body(&s.groups[gi].ops[i])
                    break
                }
            }
        }
        currentEditScript = s
        dirty = true
    }

    func indexOf(_ opId: String) -> Int {
        guard let s = currentEditScript else { return 0 }
        let all = s.orderedOps()
        if let i = all.firstIndex(where: { $0.id == opId }) { return i + 1 }
        return 0
    }

    /// 拖动点位：clamp 到屏幕内（与运行期 clamps 一致）
    func moveMarker(_ opId: String, _ which: Int, _ p: CGPoint) {
        let size = UIScreen.main.bounds.size
        let x = min(max(Double(p.x), 1), Double(size.width) - 1)
        let y = min(max(Double(p.y), 1), Double(size.height) - 1)
        updateOperation(opId) { o in
            if which == 0 { o.x1 = x; o.y1 = y } else { o.x2 = x; o.y2 = y }
        }
    }

    func removeOperation(_ id: String) {
        guard var s = currentEditScript else { return }
        s.ops.removeAll(where: { $0.id == id })
        for gi in s.groups.indices {
            s.groups[gi].ops.removeAll(where: { $0.id == id })
        }
        currentEditScript = s
        dirty = true
    }

    func addGroup(name: String) {
        guard var s = currentEditScript else { return }
        var g = Group()
        let nm = name.trimmingCharacters(in: .whitespaces)
        if !nm.isEmpty { g.name = nm }
        s.groups.append(g)
        currentEditScript = s
        dirty = true
    }

    func removeGroup(_ id: String) {
        guard var s = currentEditScript else { return }
        s.groups.removeAll(where: { $0.id == id })
        currentEditScript = s
        dirty = true
    }

    func renameGroup(_ id: String, name: String) {
        let nm = name.trimmingCharacters(in: .whitespaces)
        guard !nm.isEmpty else { return }
        guard var s = currentEditScript else { return }
        if let i = s.groups.firstIndex(where: { $0.id == id }) {
            s.groups[i].name = nm
            currentEditScript = s
            dirty = true
        }
    }

    func toggleGroup(_ id: String) {
        guard var s = currentEditScript else { return }
        if let i = s.groups.firstIndex(where: { $0.id == id }) {
            s.groups[i].expanded.toggle()
            currentEditScript = s
        }
    }
}
