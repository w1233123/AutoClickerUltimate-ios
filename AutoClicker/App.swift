import SwiftUI

enum SheetKind: Identifiable {
    case archive(Bool)
    case edit(String)
    case global
    case timer
    case export

    var id: String {
        switch self {
        case .archive(let u): return "archive-\(u)"
        case .edit(let id): return "edit-\(id)"
        case .global: return "global"
        case .timer: return "timer"
        case .export: return "export"
        }
    }
}

@main
struct AutoClickerApp: App {
    @StateObject private var state = AppState.shared
    @StateObject private var engine = RunEngine.shared
    @StateObject private var time = TimeSource.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .environmentObject(engine)
                .environmentObject(time)
                .onAppear {
                    Store.ensureAppDir()
                }
                .onChange(of: scenePhase) { phase in
                    if phase != .active && engine.running && !engine.paused {
                        engine.pauseScript()
                        engine.status = "锁屏/切后台 -> 已暂停"
                        Log.w("screen off -> paused")
                    }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    @State private var sheet: SheetKind?

    var body: some View {
        ZStack {
            NavigationStack {
                HomeView(open: { sheet = $0 })
            }

            // 画布层：点位标记 + 点击涟漪（按整屏坐标）
            if state.barVisible && engine.showMarkers {
                CanvasLayer()
            }

            // 悬浮条
            if state.barVisible {
                FloatingBar(open: { sheet = $0 })
            }

            // 添加菜单
            if state.menuOpen {
                BarMenu()
            }

            // 倒计时
            if engine.cdActive {
                CountdownChip()
            }

            // 点位设置面板
            if let opId = state.opPanelId {
                OpPanel(opId: opId)
            }
        }
        .sheet(item: $sheet) { kind in
            sheetView(kind)
        }
    }

    @ViewBuilder
    private func sheetView(_ kind: SheetKind) -> some View {
        switch kind {
        case .archive(let unsaved): ArchiveView(showUnsaved: unsaved)
        case .edit(let id): EditView(scriptId: id)
        case .global: GlobalSettingsView()
        case .timer: TimerSettingView()
        case .export: ExportView()
        }
    }
}
