import SwiftUI
import UIKit

struct ExportView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var copied = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("① 跨 App 真点击（XCUITest，需要 Mac 连着 iPhone）")
                        .font(.headline)
                    Text("把下面 base64 传给测试 Runner（AutoClickerUITests/ScriptRunnerTests/testRunPlan），它用 XCUIApplication 在任意 App 上按坐标执行：点击/双击/长按/长按10秒/滑动/主页/返回/通知栏，循环、分组重复、次数、间隔、随机偏移、无限循环都与安卓版一致。")
                        .font(.footnote).foregroundColor(.secondary)
                    Text(planBase64Preview)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                    Button("复制 base64") {
                        UIPasteboard.general.string = planBase64
                        copied = "已复制 base64"
                    }
                    Text(commandDisplay)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                    Button("复制 xcodebuild 命令") {
                        UIPasteboard.general.string = commandText
                        copied = "已复制命令"
                    }

                    Text("② Safari 页面内连点（快捷指令「在网页上运行 JavaScript」，无需 Mac）")
                        .font(.headline)
                    Text("只对当前脚本里带坐标的点击/双击/长按生效（按屏幕比例换算到网页坐标），滑动和系统键不适用。")
                        .font(.footnote).foregroundColor(.secondary)
                    Text(safariJS)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                    Button("复制 JS") {
                        UIPasteboard.general.string = safariJS
                        copied = "已复制 JS"
                    }

                    Text("③ iOS 不支持的部分")
                        .font(.headline)
                    Text("未越狱 iOS 没有「悬浮于其他 App 之上并注入触摸」的接口：本 App 的悬浮条/点位只在 App 内显示，退出到别的 App 后要用 ① 或 ②。App 内运行时用画布涟漪模拟每次点击。")
                        .font(.footnote).foregroundColor(.secondary)

                    if !copied.isEmpty {
                        Text(copied).font(.footnote).foregroundColor(.green)
                    }
                }
                .padding()
            }
            .navigationTitle("导出")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var jsonData: Data? {
        if let s = state.currentEditScript {
            return try? JSONEncoder().encode([s])
        }
        return try? JSONEncoder().encode(Store.load())
    }

    private var planBase64: String {
        jsonData?.base64EncodedString() ?? ""
    }

    private var planBase64Preview: String {
        let b = planBase64
        if b.isEmpty { return "（当前没有脚本）" }
        return b.count > 400 ? String(b.prefix(400)) + "…（共 \(b.count) 字符）" : b
    }

    private var commandDisplay: String {
        if planBase64.isEmpty { return commandText }
        return commandText.replacingOccurrences(of: planBase64, with: "<base64：点上方「复制 base64」>")
    }

    private var commandText: String {
        let name = state.currentEditScript?.name ?? ""
        return """
        xcodebuild test -project AutoClicker.xcodeproj -scheme AutoClicker \\
          -destination 'platform=iOS,id=你的UDID' \\
          -only-testing:AutoClickerUITests/ScriptRunnerTests/testRunPlan \\
          TEST_RUNNER_TAP_PLAN_B64='\(planBase64)' \\
          TEST_RUNNER_TAP_SCRIPT='\(name)' \\
          TEST_RUNNER_TAP_TARGET=com.apple.springboard
        """
    }

    private var safariJS: String {
        guard let s = state.currentEditScript else { return "// 没有脚本" }
        let sw = Double(UIScreen.main.bounds.width)
        let sh = Double(UIScreen.main.bounds.height)
        let ops = s.orderedOps().filter { $0.needsPoint && !$0.isSwipe }
        guard !ops.isEmpty, sw > 0, sh > 0 else { return "// 当前脚本没有可注入网页的点击点位" }
        var pts: [String] = []
        for op in ops {
            let nx = min(max(op.x1 / sw, 0), 1)
            let ny = min(max(op.y1 / sh, 0), 1)
            pts.append(String(format: "[%.4f, %.4f]", nx, ny))
        }
        let interval = max(30, ops.first?.intervalMs ?? 1000)
        return """
        (function () {
          if (window.__autoclickerTimer) clearInterval(window.__autoclickerTimer);
          var pts = [\(pts.joined(separator: ", "))];
          var interval = \(interval);
          var i = 0;
          window.__autoclickerTimer = setInterval(function () {
            var p = pts[i % pts.length];
            i++;
            var x = p[0] * window.innerWidth, y = p[1] * window.innerHeight;
            var el = document.elementFromPoint(x, y);
            if (!el) return;
            try { el.click(); } catch (e) {}
          }, interval);
          return 'autoclicker started; reload page to stop';
        })();
        """
    }
}
