import Foundation

// 与安卓版 Operation.java 完全一致的字段与默认值（JSON key 也一致）

public enum OpType {
    public static let click = 0
    public static let swipe = 1
    public static let doubleClick = 2
    public static let longClick = 3
    public static let longClick10s = 4
    public static let home = 5
    public static let back = 6
    public static let notification = 7
}

@inline(__always) func nowMillis() -> Int64 {
    Int64(Date().timeIntervalSince1970 * 1000.0)
}

public struct Operation: Codable, Identifiable, Equatable {
    public var id: String
    public var type: Int
    public var x1: Double
    public var y1: Double
    public var x2: Double
    public var y2: Double
    public var count: Int
    public var intervalMs: Int
    public var swipeDurationMs: Int
    public var randomOffset: Bool
    public var clickDurationMs: Int
    public var offsetRadius: Int
    public var ovCount: Bool
    public var ovInterval: Bool
    public var ovOffset: Bool

    public init(type: Int) {
        self.id = "\(nowMillis())_\(Int.random(in: 0..<1000))"
        self.type = type
        self.x1 = 0; self.y1 = 0; self.x2 = 0; self.y2 = 0
        self.count = 0
        self.intervalMs = 1000
        self.swipeDurationMs = 500
        self.randomOffset = false
        self.clickDurationMs = 60
        self.offsetRadius = 6
        self.ovCount = false
        self.ovInterval = false
        self.ovOffset = false
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, x1, y1, x2, y2, count, intervalMs, swipeDurationMs
        case randomOffset, clickDurationMs, offsetRadius, ovCount, ovInterval, ovOffset
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let t = try c.decodeIfPresent(Int.self, forKey: .type) ?? OpType.click
        self.init(type: t)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? id
        x1 = try c.decodeIfPresent(Double.self, forKey: .x1) ?? 0
        y1 = try c.decodeIfPresent(Double.self, forKey: .y1) ?? 0
        x2 = try c.decodeIfPresent(Double.self, forKey: .x2) ?? 0
        y2 = try c.decodeIfPresent(Double.self, forKey: .y2) ?? 0
        count = max(0, try c.decodeIfPresent(Int.self, forKey: .count) ?? 0)
        intervalMs = try c.decodeIfPresent(Int.self, forKey: .intervalMs) ?? 1000
        swipeDurationMs = try c.decodeIfPresent(Int.self, forKey: .swipeDurationMs) ?? 500
        randomOffset = try c.decodeIfPresent(Bool.self, forKey: .randomOffset) ?? false
        clickDurationMs = max(10, try c.decodeIfPresent(Int.self, forKey: .clickDurationMs) ?? 60)
        offsetRadius = max(0, try c.decodeIfPresent(Int.self, forKey: .offsetRadius) ?? 6)
        ovCount = try c.decodeIfPresent(Bool.self, forKey: .ovCount) ?? false
        ovInterval = try c.decodeIfPresent(Bool.self, forKey: .ovInterval) ?? false
        ovOffset = try c.decodeIfPresent(Bool.self, forKey: .ovOffset) ?? false
    }

    public var isSwipe: Bool { type == OpType.swipe }

    public var needsPoint: Bool {
        type == OpType.click || type == OpType.swipe || type == OpType.doubleClick
            || type == OpType.longClick || type == OpType.longClick10s
    }

    public var typeName: String {
        switch type {
        case OpType.click: return "点击"
        case OpType.swipe: return "滑动"
        case OpType.doubleClick: return "双击"
        case OpType.longClick: return "长按"
        case OpType.longClick10s: return "长按10秒"
        case OpType.home: return "主页键"
        case OpType.back: return "返回键"
        case OpType.notification: return "通知栏"
        default: return "操作"
        }
    }

    public var shortDesc: String {
        let cnt = count <= 0 ? "∞" : "\(count)"
        return "\(typeName) ×\(cnt) 次 · 间隔 \(intervalMs)ms"
            + (isSwipe ? " · 滑动 \(swipeDurationMs)ms" : "")
            + (randomOffset ? " · 偏移±\(offsetRadius)px" : "")
            + " · 时长\(clickDurationMs)ms"
    }
}

public struct Group: Codable, Identifiable {
    public var id: String
    public var name: String
    public var repeatCount: Int
    public var expanded: Bool
    public var ops: [Operation]

    public init() {
        self.id = "\(nowMillis())_\(Int.random(in: 0..<1000))"
        self.name = "分组"
        self.repeatCount = 1
        self.expanded = true
        self.ops = []
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, repeatCount, expanded, ops
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "\(nowMillis())_\(Int.random(in: 0..<1000))"
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "分组"
        repeatCount = max(1, try c.decodeIfPresent(Int.self, forKey: .repeatCount) ?? 1)
        expanded = try c.decodeIfPresent(Bool.self, forKey: .expanded) ?? true
        ops = try c.decodeIfPresent([Operation].self, forKey: .ops) ?? []
    }
}

public struct Script: Codable, Identifiable {
    public var id: String
    public var name: String
    public var loop: Bool
    public var unsaved: Bool
    public var savedAt: Int64
    public var scheduleEnabled: Bool
    public var schedHour: Int
    public var schedMinute: Int
    public var schedSecond: Int
    public var schedMillis: Int
    public var scheduleRepeat: Bool
    public var runTimeEnabled: Bool
    public var runTimeHour: Int
    public var runTimeMinute: Int
    public var runTimeSecond: Int
    public var runTimeMillis: Int
    public var timeSource: Int
    public var ops: [Operation]
    public var groups: [Group]

    public init() {
        self.id = "\(nowMillis())"
        self.name = ""
        self.loop = false
        self.unsaved = false
        self.savedAt = 0
        self.scheduleEnabled = false
        self.schedHour = 9; self.schedMinute = 0; self.schedSecond = 0; self.schedMillis = 0
        self.scheduleRepeat = false
        self.runTimeEnabled = false
        self.runTimeHour = 0; self.runTimeMinute = 0; self.runTimeSecond = 0; self.runTimeMillis = 0
        self.timeSource = 0
        self.ops = []
        self.groups = []
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, loop, unsaved, savedAt, scheduleEnabled, schedHour, schedMinute, schedSecond, schedMillis
        case scheduleRepeat, runTimeEnabled, runTimeHour, runTimeMinute, runTimeSecond, runTimeMillis
        case timeSource, ops, groups
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "\(nowMillis())"
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        loop = try c.decodeIfPresent(Bool.self, forKey: .loop) ?? false
        unsaved = try c.decodeIfPresent(Bool.self, forKey: .unsaved) ?? false
        savedAt = try c.decodeIfPresent(Int64.self, forKey: .savedAt) ?? 0
        scheduleEnabled = try c.decodeIfPresent(Bool.self, forKey: .scheduleEnabled) ?? false
        schedHour = try c.decodeIfPresent(Int.self, forKey: .schedHour) ?? 9
        schedMinute = try c.decodeIfPresent(Int.self, forKey: .schedMinute) ?? 0
        schedSecond = try c.decodeIfPresent(Int.self, forKey: .schedSecond) ?? 0
        schedMillis = try c.decodeIfPresent(Int.self, forKey: .schedMillis) ?? 0
        scheduleRepeat = try c.decodeIfPresent(Bool.self, forKey: .scheduleRepeat) ?? false
        runTimeEnabled = try c.decodeIfPresent(Bool.self, forKey: .runTimeEnabled) ?? false
        runTimeHour = try c.decodeIfPresent(Int.self, forKey: .runTimeHour) ?? 0
        runTimeMinute = try c.decodeIfPresent(Int.self, forKey: .runTimeMinute) ?? 0
        runTimeSecond = try c.decodeIfPresent(Int.self, forKey: .runTimeSecond) ?? 0
        runTimeMillis = try c.decodeIfPresent(Int.self, forKey: .runTimeMillis) ?? 0
        timeSource = try c.decodeIfPresent(Int.self, forKey: .timeSource) ?? 0
        ops = try c.decodeIfPresent([Operation].self, forKey: .ops) ?? []
        groups = try c.decodeIfPresent([Group].self, forKey: .groups) ?? []
    }

    public var scheduleDesc: String {
        String(format: "%02d:%02d:%02d.%03d", schedHour, schedMinute, schedSecond, schedMillis)
    }

    public var runTimeDesc: String {
        String(format: "%02d:%02d:%02d.%03d", runTimeHour, runTimeMinute, runTimeSecond, runTimeMillis)
    }

    public var savedAtDesc: String {
        guard savedAt > 0 else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM-dd HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: Double(savedAt) / 1000.0))
    }

    /// 按执行顺序返回全部操作：先顶层操作，再各分组内操作
    public func orderedOps() -> [Operation] {
        var all = ops
        for g in groups { all.append(contentsOf: g.ops) }
        return all
    }

    /// 操作序号（1 起），找不到返回 0
    public func indexOf(_ op: Operation) -> Int {
        let all = orderedOps()
        if let i = all.firstIndex(where: { $0.id == op.id }) { return i + 1 }
        return 0
    }

    public var totalStepCount: Int {
        var n = ops.count
        for g in groups { n += g.ops.count }
        return n
    }
}
