import Foundation
import Combine
import UIKit

/// 执行引擎（对应安卓版 AutoClickService + OverlayService 的运行/暂停/定时部分）
final class RunEngine: ObservableObject {
    static let shared = RunEngine()
    private let state = AppState.shared

    @Published var running = false
    @Published var paused = false
    @Published var taps = 0
    @Published var showMarkers = true
    @Published var status = ""

    // 倒计时
    @Published var cdActive = false
    @Published var cdPaused = false
    @Published var cdHead = ""
    @Published var cdEndEpochMs: Int64 = 0
    @Published var cdRemainPausedMs: Int64 = -1
    @Published var cdRemainMs: Int64 = 0

    // 画布涟漪
    struct Ripple: Identifiable {
        let id = UUID()
        let x: Double
        let y: Double
        let kind: Int
    }
    @Published var ripples: [Ripple] = []

    private var generation = 0
    private var runTask: Task<Void, Never>?
    private var cdTask: Task<Void, Never>?

    private init() {}

    var playingIcon: String {
        (cdActive && !cdPaused) || (running && !paused) ? "‖" : "▶"
    }

    private func alive(_ gen: Int) -> Bool {
        gen == generation && running
    }

    private func screenSize() -> CGSize {
        UIScreen.main.bounds.size
    }

    // MARK: - 启动 / 暂停 / 停止

    func startScript(_ script: Script) {
        generation += 1
        let gen = generation
        state.runningScript = script
        state.runningName = script.name
        running = true
        paused = false
        Log.w("AutoClickEngine.startScript name=\(script.name) gen=\(gen)")
        runTask?.cancel()
        runTask = Task { @MainActor in
            await self.runScript(script, gen: gen)
        }
    }

    func pauseScript() {
        paused = true
    }

    func resumeScript() {
        paused = false
    }

    func stopScript() {
        generation += 1
        running = false
        paused = false
        runTask?.cancel()
        runTask = nil
        state.runningScript = nil
        state.runningName = ""
        stopCountdown()
        Log.w("stopScript")
    }

    @MainActor
    private func runScript(_ script: Script, gen: Int) async {
        Log.w("runScript begin name=\(script.name) ops=\(script.totalStepCount) gen=\(gen)")
        var infinite = script.loop
        if script.orderedOps().contains(where: { $0.count <= 0 }) { infinite = true }
        if infinite {
            while alive(gen) {
                if !(await runOnce(script, gen: gen)) { break }
            }
        } else {
            _ = await runOnce(script, gen: gen)
        }
        if gen == generation {
            running = false
            paused = false
            state.runningScript = nil
            state.runningName = ""
            Log.w("runScript cleared state gen=\(gen)")
        }
    }

    @MainActor
    private func runOnce(_ script: Script, gen: Int) async -> Bool {
        for op in script.ops {
            if !alive(gen) { return false }
            await safeRun(op, gen: gen)
        }
        for g in script.groups {
            for _ in 0..<max(1, g.repeatCount) {
                if !alive(gen) { return false }
                for op in g.ops {
                    if !alive(gen) { return false }
                    await safeRun(op, gen: gen)
                }
            }
        }
        return true
    }

    @MainActor
    private func safeRun(_ op: Operation, gen: Int) async {
        await runOperation(op, gen: gen)
    }

    @MainActor
    private func runOperation(_ op: Operation, gen: Int) async {
        let total = op.count <= 0 ? 1 : op.count
        for _ in 0..<total {
            if !alive(gen) { return }
            await waitWhilePaused(gen)
            if !alive(gen) { return }
            await performOnce(op, gen: gen)
            taps += 1
            Log.w("  fired op gen=\(gen) type=\(op.type) at \(op.x1),\(op.y1)")
            if alive(gen) { await sleepMs(op.intervalMs, gen: gen) }
        }
    }

    @MainActor
    private func performOnce(_ op: Operation, gen: Int) async {
        switch op.type {
        case OpType.click:
            let x = jitter(op.x1, op)
            let y = jitter(op.y1, op)
            emit(x, y, op.type)
            Log.w("click at \(x),\(y) dur=\(max(10, op.clickDurationMs))")
            await sleepMs(max(10, op.clickDurationMs), gen: gen)
        case OpType.doubleClick:
            let x = jitter(op.x1, op)
            let y = jitter(op.y1, op)
            emit(x, y, op.type)
            Log.w("double click at \(x),\(y)")
            await sleepMs(200, gen: gen)
        case OpType.longClick:
            let x = jitter(op.x1, op)
            let y = jitter(op.y1, op)
            emit(x, y, op.type)
            Log.w("long click at \(x),\(y) dur=800")
            await sleepMs(800, gen: gen)
        case OpType.longClick10s:
            let x = jitter(op.x1, op)
            let y = jitter(op.y1, op)
            emit(x, y, op.type)
            Log.w("long click at \(x),\(y) dur=10000")
            await sleepMs(10000, gen: gen)
        case OpType.swipe:
            let ax = jitter(op.x1, op)
            let ay = jitter(op.y1, op)
            let bx = jitter(op.x2, op)
            let by = jitter(op.y2, op)
            emit(ax, ay, op.type)
            Log.w("swipe \(ax),\(ay) -> \(bx),\(by) dur=\(op.swipeDurationMs)")
            await sleepMs(max(1, op.swipeDurationMs), gen: gen)
        case OpType.home:
            Log.w("home key")
        case OpType.back:
            Log.w("back key")
        case OpType.notification:
            Log.w("notification shade")
        default:
            break
        }
    }

    private func jitter(_ v: Double, _ op: Operation) -> Double {
        var out = v
        if op.randomOffset, op.offsetRadius > 0 {
            out += Double.random(in: -Double(op.offsetRadius)...Double(op.offsetRadius))
        }
        return out
    }

    @MainActor
    private func emit(_ x: Double, _ y: Double, _ kind: Int) {
        let r = Ripple(x: x, y: y, kind: kind)
        ripples.append(r)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            self.ripples.removeAll(where: { $0.id == r.id })
        }
    }

    @MainActor
    private func waitWhilePaused(_ gen: Int) async {
        while paused && alive(gen) {
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
    }

    @MainActor
    private func sleepMs(_ ms: Int, gen: Int) async {
        if ms <= 0 { return }
        let end = Date().timeIntervalSince1970 + Double(ms) / 1000.0
        while alive(gen) && Date().timeIntervalSince1970 < end {
            if paused {
                await waitWhilePaused(gen)
                continue
            }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    // MARK: - 悬浮条按钮

    func onPlayPauseClicked() {
        state.menuOpen = false
        state.opPanelId = nil
        let runningNow = running
        let pausedNow = running && paused

        if state.timerEnabled {
            if runningNow && !pausedNow {
                pauseScript()
                status = "已暂停"
                return
            }
            if cdActive {
                toggleCountdownPause()
                return
            }
            Log.w("timer play: reset countdown from \(state.targetDesc())")
            if runningNow { stopScript() }
            state.targetEpochMs = 0
            guard let sc = state.currentEditScript else {
                status = "没有可运行的脚本：请先点首页「开始」或从存档「加载」"
                return
            }
            status = "脚本[\(sc.name)] \(sc.totalStepCount)个操作 · 定时\(state.targetDesc())"
            startWaitUntilTarget()
            return
        }

        if cdActive {
            toggleCountdownPause()
            return
        }
        if runningNow {
            if pausedNow {
                resumeScript()
                status = "已继续运行"
            } else {
                pauseScript()
                status = "已暂停"
            }
            return
        }
        guard let s = state.currentEditScript else {
            status = "没有可运行的脚本：请先点首页「开始」或从存档「加载」"
            return
        }
        status = "脚本[\(s.name)] \(s.totalStepCount)个操作 · 立即运行"
        startScriptNow()
    }

    func startScriptNow() {
        guard let s = state.currentEditScript else {
            status = "没有可运行的脚本，请先从存档加载"
            return
        }
        if s.totalStepCount == 0 {
            status = "脚本没有操作，请先添加点击/滑动"
            return
        }
        let out = outOfScreenCount(s)
        if out > 0 {
            status = "有 \(out) 个点位超出当前屏幕范围（可能来自其他设备），请重新拖动定位"
        }
        startScript(s)
        status = "已开始运行：\(s.name)"
    }

    func outOfScreenCount(_ s: Script) -> Int {
        let size = screenSize()
        var n = 0
        for op in s.orderedOps() where op.needsPoint {
            if op.x1 < 0 || op.x1 > Double(size.width) || op.y1 < 0 || op.y1 > Double(size.height) {
                n += 1
            } else if op.isSwipe && (op.x2 < 0 || op.x2 > Double(size.width) || op.y2 < 0 || op.y2 > Double(size.height)) {
                n += 1
            }
        }
        return n
    }

    func toggleMarkers() {
        showMarkers.toggle()
        status = showMarkers ? "已显示点位" : "已隐藏点位（不影响运行）"
    }

    func toggleTimer() {
        state.timerEnabled.toggle()
        if var cur = state.currentEditScript {
            cur.runTimeEnabled = state.timerEnabled
            cur.runTimeHour = state.targetHour
            cur.runTimeMinute = state.targetMinute
            cur.runTimeSecond = state.targetSecond
            cur.runTimeMillis = state.targetMillis
            cur.timeSource = state.timeSource
            state.currentEditScript = cur
            state.dirty = true
        }
        if state.timerEnabled {
            if state.targetEpochMs <= 0 {
                state.targetEpochMs = nowMillis() + state.millisToTarget(
                    state.targetHour, state.targetMinute, state.targetSecond, state.targetMillis)
            }
            status = "运行时间已开启：将在 \(state.targetDesc()) 运行"
        } else {
            status = "运行时间已关闭（直接运行）"
            stopCountdown()
        }
    }

    // MARK: - 倒计时

    private func startWaitUntilTarget() {
        var delayMs = state.millisToTarget()
        if delayMs <= 0 {
            state.targetEpochMs = 0
            delayMs = state.millisToTarget()
            Log.w("startWaitUntilTarget: epoch expired, recalc delay=\(delayMs)")
        }
        if delayMs <= 0 {
            startScriptNow()
            return
        }
        createCountdown(delayMs)
    }

    private func createCountdown(_ delayMs: Int64) {
        let tomorrow = state.targetIsTomorrow()
        cdHead = "\(TimeSource.name(state.timeSource)) 将在\(tomorrow ? "明天 " : "今天 ")\(state.targetDesc())"
        if tomorrow { status = "设定时间今天已过，已顺延到明天 \(state.targetDesc()) 运行" }
        cdActive = true
        cdPaused = false
        cdRemainPausedMs = -1
        cdEndEpochMs = nowMillis() + delayMs
        cdRemainMs = delayMs
        cdTask?.cancel()
        cdTask = Task { @MainActor in await self.tickCountdown() }
    }

    @MainActor
    private func tickCountdown() async {
        while cdActive && !Task.isCancelled {
            if !cdPaused {
                let remain = max(0, cdEndEpochMs - nowMillis())
                cdRemainMs = remain
                if remain <= 0 {
                    closeCountdownWindow()
                    startScriptNow()
                    break
                }
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    func toggleCountdownPause() {
        if cdPaused {
            let remain = max(0, cdRemainPausedMs)
            cdEndEpochMs = nowMillis() + remain
            cdRemainPausedMs = -1
            cdPaused = false
            status = "已继续倒计时"
            Log.w("countdown resumed, remain=\(remain)")
        } else {
            cdRemainPausedMs = max(0, cdEndEpochMs - nowMillis())
            cdPaused = true
            status = "倒计时已暂停，再点继续"
            Log.w("countdown paused, remain=\(cdRemainPausedMs)")
        }
    }

    private func closeCountdownWindow() {
        cdActive = false
        cdPaused = false
        cdRemainPausedMs = -1
        cdEndEpochMs = 0
        cdTask?.cancel()
        cdTask = nil
    }

    func stopCountdown() {
        closeCountdownWindow()
    }

    // MARK: - 脚本操作

    func addOp(type: Int) {
        state.menuOpen = false
        guard var s = state.currentEditScript else {
            status = "请先在脚本编辑页打开要编辑的脚本"
            return
        }
        var op = Operation(type: type)
        if state.globalEnabled {
            op.count = state.globalCount
            op.intervalMs = state.globalIntervalMs
            op.clickDurationMs = state.globalClickDurationMs
            op.offsetRadius = state.globalOffsetRadius
            op.randomOffset = state.globalOffset
        }
        let size = screenSize()
        let cx = Double(size.width) / 2
        let cy = Double(size.height) / 2
        op.x1 = cx; op.y1 = cy
        op.x2 = cx; op.y2 = cy + 200
        s.ops.append(op)
        state.currentEditScript = s
        state.dirty = true
        let idx = s.indexOf(op)
        let label = op.isSwipe ? "s\(idx) / e\(idx)" : "\(idx)"
        status = "已添加：\(label)，拖动悬浮标记定位"
    }

    func removeOperation(_ id: String) {
        state.removeOperation(id)
        status = "已删除该操作，序号已重排"
    }

    func deleteLastOp() {
        state.menuOpen = false
        guard var s = state.currentEditScript else {
            status = "请先在脚本编辑页打开要编辑的脚本"
            return
        }
        var removed = false
        for i in stride(from: s.groups.count - 1, through: 0, by: -1) where !removed {
            if let last = s.groups[i].ops.popLast() {
                _ = last
                removed = true
            }
        }
        if !removed, !s.ops.isEmpty {
            s.ops.removeLast()
            removed = true
        }
        state.currentEditScript = s
        state.dirty = true
        status = removed ? "已删除最后一个操作" : "没有可删除的操作"
    }

    // MARK: - 加载 / 结束

    func load(_ s: Script) {
        state.currentEditScript = s
        state.timeSource = s.timeSource
        state.targetHour = s.runTimeHour
        state.targetMinute = s.runTimeMinute
        state.targetSecond = s.runTimeSecond
        state.targetMillis = s.runTimeMillis
        state.timerEnabled = s.runTimeEnabled
        state.targetEpochMs = 0
        state.barVisible = true
        state.barMinimized = false
        status = "已加载：\(s.name)，点悬浮菜单 ▶ 开始"
    }

    func hideAll() {
        state.menuOpen = false
        state.opPanelId = nil
        stopCountdown()
        if state.currentEditScript != nil && state.dirty {
            saveUnsaved()
        }
        stopScript()
        state.barVisible = false
        state.barMinimized = false
        Log.w("overlay hideAll")
    }

    func saveUnsaved() {
        guard var cur = state.currentEditScript else { return }
        var all = Store.load()
        if let i = all.firstIndex(where: { $0.id == cur.id }) {
            cur.unsaved = true
            all[i] = cur
        } else {
            if cur.totalStepCount == 0 { return }   // 0 个操作不生成新的未保存存档
            cur.name = "未保存"
            cur.unsaved = true
            all.append(cur)
        }
        cur.savedAt = nowMillis()
        if let i = all.firstIndex(where: { $0.id == cur.id }) { all[i] = cur }
        if !Store.save(all) {
            status = "自动保存失败：无法写入 \(Store.scriptsFile.path)"
            return
        }
        state.dirty = false
        state.currentEditScript = cur
        status = "已自动保存到「未保存存档」"
    }
}
