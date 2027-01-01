import XCTest

/// 跨 App 执行安卓版脚本（点击/双击/长按/长按10秒/滑动/主页/返回/通知栏）
///
/// 环境变量（xcodebuild 里用 TEST_RUNNER_ 前缀传入）：
///   TAP_PLAN_B64    scripts.json 内容的 base64（App「导出」页可一键复制）
///   TAP_SCRIPT      脚本 name 或 id；留空 = 第一个
///   TAP_TARGET      目标 bundle id，默认 com.apple.springboard（界面坐标基于整屏）
///   TAP_SCREEN_W/H  可选：屏幕点尺寸覆盖（默认取 springboard 的 frame）
///   TAP_SECONDS     最长运行秒数，默认 3600（0 = 不限）
final class ScriptRunnerTests: XCTestCase {

    func testRunPlan() throws {
        let env = ProcessInfo.processInfo.environment
        guard let b64 = env["TAP_PLAN_B64"], let data = Data(base64Encoded: b64) else {
            XCTFail("缺少 TAP_PLAN_B64")
            return
        }
        let scripts = try JSONDecoder().decode([Script].self, from: data)
        guard !scripts.isEmpty else {
            XCTFail("脚本列表为空")
            return
        }
        let key = env["TAP_SCRIPT"] ?? ""
        let script = scripts.first(where: { $0.name == key || $0.id == key }) ?? scripts[0]

        let target = env["TAP_TARGET"] ?? "com.apple.springboard"
        let app = XCUIApplication(bundleIdentifier: target)
        app.activate()
        Thread.sleep(forTimeInterval: 2.0)

        let root = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let w = env["TAP_SCREEN_W"].flatMap(Double.init) ?? Double(root.frame.size.width)
        let h = env["TAP_SCREEN_H"].flatMap(Double.init) ?? Double(root.frame.size.height)
        XCTAssertGreaterThan(w, 0)
        XCTAssertGreaterThan(h, 0)

        func point(_ x: Double, _ y: Double) -> XCUICoordinate {
            let nx = min(max(x / w, 0.0), 1.0)
            let ny = min(max(y / h, 0.0), 1.0)
            return root.coordinate(withNormalizedOffset: CGVector(dx: nx, dy: ny))
        }

        func sleepMs(_ ms: Int) {
            if ms > 0 { Thread.sleep(forTimeInterval: Double(ms) / 1000.0) }
        }

        func jitter(_ v: Double, _ op: Operation) -> Double {
            guard op.randomOffset, op.offsetRadius > 0 else { return v }
            let r = Double(op.offsetRadius)
            return v + Double.random(in: -r...r)
        }

        func perform(_ op: Operation) {
            switch op.type {
            case 0:
                point(jitter(op.x1, op), jitter(op.y1, op)).tap()
                sleepMs(max(10, op.clickDurationMs))
            case 2:
                point(jitter(op.x1, op), jitter(op.y1, op)).doubleTap()
                sleepMs(200)
            case 3:
                point(jitter(op.x1, op), jitter(op.y1, op)).press(forDuration: 0.8)
            case 4:
                point(jitter(op.x1, op), jitter(op.y1, op)).press(forDuration: 10.0)
            case 1:
                let a = point(jitter(op.x1, op), jitter(op.y1, op))
                let b = point(jitter(op.x2, op), jitter(op.y2, op))
                a.press(forDuration: 0.05, thenDragTo: b, withVelocity: .default, thenHoldForDuration: 0)
                sleepMs(max(1, op.swipeDurationMs))
            case 5:
                XCUIDevice.shared.press(.home)
            case 6:
                // 返回：左缘右滑（iOS 系统返回手势）
                let a = root.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
                let b = root.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
                a.press(forDuration: 0.05, thenDragTo: b, withVelocity: .default, thenHoldForDuration: 0)
            case 7:
                // 通知栏：顶部下拉
                let a = root.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.003))
                let b = root.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                a.press(forDuration: 0.05, thenDragTo: b, withVelocity: .default, thenHoldForDuration: 0)
            default:
                break
            }
        }

        func runOp(_ op: Operation) {
            let total = op.count <= 0 ? 1 : op.count
            for _ in 0..<total {
                perform(op)
                sleepMs(op.intervalMs)
            }
        }

        func runOnce() {
            for op in script.ops { runOp(op) }
            for g in script.groups {
                for _ in 0..<max(1, g.repeatCount) {
                    for op in g.ops { runOp(op) }
                }
            }
        }

        let infinite = script.loop || script.orderedOps().contains(where: { $0.count <= 0 })
        let maxSeconds = env["TAP_SECONDS"].flatMap(Double.init) ?? 3600
        let deadline = Date().addingTimeInterval(maxSeconds)
        var rounds = 0

        if infinite {
            while maxSeconds <= 0 || Date() < deadline {
                runOnce()
                rounds += 1
                print("AutoClicker 完成第 \(rounds) 轮")
            }
        } else {
            runOnce()
        }
        print("AutoClicker 结束，共 \(rounds) 轮")
    }
}
