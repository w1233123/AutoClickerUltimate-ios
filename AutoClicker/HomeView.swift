import SwiftUI

struct HomeView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    let open: (SheetKind) -> Void

    var body: some View {
        List {
            Section("当前") {
                if let s = state.currentEditScript {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("脚本：\(s.name)").font(.headline)
                        Text("\(s.totalStepCount) 个操作 · \(s.unsaved ? "未保存存档" : "已保存")")
                            .font(.caption).foregroundColor(.secondary)
                        Text("定时：\(state.timerEnabled ? "开 " + state.targetDesc() : "关")")
                            .font(.caption)
                        Text("运行：\(engine.running ? (engine.paused ? "已暂停" : "运行中") : "未运行") · 已点 \(engine.taps) 次")
                            .font(.caption)
                    }
                } else {
                    Text("还没有打开的脚本：点下方「开始」或去「存档」加载")
                        .foregroundColor(.secondary)
                }
                Text(engine.status).font(.footnote).foregroundColor(.secondary)
            }

            Section("主菜单") {
                Button("开始") { doStart() }
                Button("结束") { engine.hideAll() }
                Button("编辑当前脚本") {
                    if let s = state.currentEditScript { open(.edit(s.id)) }
                }
                Button("存档") { open(.archive(false)) }
                Button("未保存存档") { open(.archive(true)) }
                Button("全局设置") { open(.global) }
                Button("设置运行时间") { open(.timer) }
                Button("导出 / 跨 App 运行") { open(.export) }
            }

            Section("存储") {
                Text(Store.scriptsFile.path).font(.caption2).foregroundColor(.secondary)
                Text("日志：\(Store.logFile.path)").font(.caption2).foregroundColor(.secondary)
            }

            Section("iOS 说明") {
                Text("未越狱 iOS 不允许任何 App 往别的 App 注入触摸。脚本编辑、存档、未保存存档、分组、定时（4 个网络时间源 + 延迟修正）、全局设置、悬浮条、点位拖动、暂停恢复、锁屏暂停、随机偏移全部与安卓版一致；跨 App 真实点击走「导出」页的 XCUITest 驱动（需 Mac）或 Safari 快捷指令，本 App 内用画布涟漪模拟。")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
        .navigationTitle("自动点击器终极版")
    }

    private func doStart() {
        var cur = Script()
        cur.name = "未保存"
        cur.unsaved = true
        state.dirty = false
        state.currentEditScript = cur
        engine.load(cur)
    }
}
