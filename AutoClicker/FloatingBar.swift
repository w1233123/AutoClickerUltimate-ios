import SwiftUI
import UIKit

extension View {
    /// 铺满整屏、忽略安全区，内容按屏幕左上角偏移
    func pinTopLeft(_ p: CGPoint = .zero) -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
            .offset(x: p.x, y: p.y)
    }
}

// MARK: - 悬浮条

struct FloatingBar: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    let open: (SheetKind) -> Void
    @State private var origin = CGPoint(x: 4, y: 180)
    @State private var dragBase: CGPoint?

    var body: some View {
        VStack(spacing: 2) {
            if state.barMinimized {
                icon("△") { state.barMinimized = false }
            } else {
                icon("▽") { state.barMinimized = true }
                icon(engine.playingIcon) { engine.onPlayPauseClicked() }
                icon("＋") { state.menuOpen.toggle() }
                icon("－") { engine.deleteLastOp() }
                icon("⚙") { open(.global); state.menuOpen = false }
                icon("👁") { engine.toggleMarkers() }
                icon("⏱", color: state.timerEnabled ? .red : .black, bold: state.timerEnabled) {
                    engine.toggleTimer()
                }
                icon("✕") { engine.hideAll() }
                Text(engine.status)
                    .font(.system(size: 10))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 80)
                    .foregroundColor(Color(white: 0.2))
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.8))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.08)))
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { v in
                    if dragBase == nil { dragBase = origin }
                    let b = dragBase ?? origin
                    let size = UIScreen.main.bounds.size
                    origin = CGPoint(
                        x: min(max(0, b.x + v.translation.width), max(0, size.width - 48)),
                        y: min(max(0, b.y + v.translation.height), max(0, size.height - 80))
                    )
                }
                .onEnded { _ in dragBase = nil }
        )
        .pinTopLeft(origin)
    }

    private func icon(_ label: String, color: Color = .black, bold: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: bold ? 22 : 18, weight: bold ? .bold : .regular))
                .foregroundColor(color)
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 添加菜单

struct BarMenu: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine

    var body: some View {
        VStack(spacing: 0) {
            Text("选择要添加的功能")
                .font(.caption)
                .foregroundColor(.gray)
                .padding(6)
            Button("点击") { engine.addOp(type: OpType.click) }
                .padding(10)
            Button("滑动") { engine.addOp(type: OpType.swipe) }
                .padding(10)
            Button("取消") { state.menuOpen = false }
                .foregroundColor(.gray)
                .padding(10)
        }
        .frame(width: 150)
        .background(Color.white)
        .cornerRadius(14)
        .shadow(radius: 3)
        .pinTopLeft(CGPoint(x: 60, y: 240))
    }
}

// MARK: - 倒计时窗

struct CountdownChip: View {
    @EnvironmentObject var engine: RunEngine
    @State private var origin = CGPoint(x: 60, y: 80)
    @State private var dragBase: CGPoint?

    var body: some View {
        HStack(spacing: 6) {
            Text("\(engine.cdHead)  \(format(engine.cdRemainMs))")
                .font(.system(size: 13))
                .foregroundColor(.white)
            Button("✕") { engine.stopCountdown() }
                .foregroundColor(.white)
                .font(.system(size: 13))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(white: 0.12).opacity(0.92))
        .cornerRadius(20)
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { v in
                    if dragBase == nil { dragBase = origin }
                    let b = dragBase ?? origin
                    let size = UIScreen.main.bounds.size
                    origin = CGPoint(
                        x: min(max(0, b.x + v.translation.width), max(0, size.width - 120)),
                        y: min(max(0, b.y + v.translation.height), max(0, size.height - 40))
                    )
                }
                .onEnded { _ in dragBase = nil }
        )
        .pinTopLeft(origin)
    }

    private func format(_ ms: Int64) -> String {
        let v = max(0, ms)
        let h = v / 3600000
        let m = (v % 3600000) / 60000
        let s = (v % 60000) / 1000
        let milli = v % 1000
        return String(format: "%02d:%02d:%02d.%03d", h, m, s, milli)
    }
}

// MARK: - 画布层（点位标记 + 涟漪）

struct CanvasLayer: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ripples
                if let s = state.currentEditScript {
                    ForEach(s.orderedOps()) { op in
                        markerViews(op)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(!engine.running || engine.paused)
    }

    @ViewBuilder
    private func markerViews(_ op: Operation) -> some View {
        if op.needsPoint && op.isSwipe {
            let idx = state.indexOf(op.id)
            MarkerDot(label: "s\(idx)", color: .blue, x: op.x1, y: op.y1,
                      onMove: { state.moveMarker(op.id, 0, $0) },
                      onLong: { state.opPanelId = op.id })
            MarkerDot(label: "e\(idx)", color: .green, x: op.x2, y: op.y2,
                      onMove: { state.moveMarker(op.id, 1, $0) },
                      onLong: { state.opPanelId = op.id })
        } else if op.needsPoint {
            let idx = state.indexOf(op.id)
            MarkerDot(label: "\(idx)", color: .red, x: op.x1, y: op.y1,
                      onMove: { state.moveMarker(op.id, 0, $0) },
                      onLong: { state.opPanelId = op.id })
        }
    }

    @ViewBuilder
    private var ripples: some View {
        ForEach(engine.ripples) { r in
            Circle()
                .stroke(r.kind == OpType.longClick || r.kind == OpType.longClick10s ? Color.orange : Color.red,
                        lineWidth: 2)
                .frame(width: 44, height: 44)
                .position(x: CGFloat(r.x), y: CGFloat(r.y))
                .allowsHitTesting(false)
        }
    }
}

struct MarkerDot: View {
    let label: String
    let color: Color
    let x: Double
    let y: Double
    let onMove: (CGPoint) -> Void
    let onLong: () -> Void
    @State private var dragBase: CGPoint?

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.9))
                .frame(width: 26, height: 26)
                .overlay(Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white))
        }
        .frame(width: 48, height: 48)
        .contentShape(Rectangle())
        .position(x: CGFloat(x), y: CGFloat(y))
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { v in
                    if dragBase == nil { dragBase = CGPoint(x: x, y: y) }
                    let b = dragBase ?? CGPoint(x: x, y: y)
                    onMove(CGPoint(x: b.x + v.translation.width, y: b.y + v.translation.height))
                }
                .onEnded { _ in dragBase = nil }
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5).onEnded { _ in onLong() }
        )
    }
}

// MARK: - 点位设置面板

struct OpPanel: View {
    @EnvironmentObject var state: AppState
    let opId: String
    @State private var countText = ""
    @State private var intervalText = ""
    @State private var swipeText = ""
    @State private var loaded = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .onTapGesture { state.opPanelId = nil }

            if let op = state.operation(opId) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(op.typeName) 设置")
                        .font(.caption)
                        .foregroundColor(.gray)
                    Button("类型：\(op.typeName)（点击切换）") { cycleType(op) }
                        .buttonStyle(.bordered)
                    HStack {
                        Text("执行次数")
                        TextField("0=无限次", text: $countText)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("每次间隔(ms)")
                        TextField("", text: $intervalText)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    if op.isSwipe {
                        HStack {
                            Text("滑动时长(ms)")
                            TextField("", text: $swipeText)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    Toggle("位置随机偏移", isOn: Binding(
                        get: { state.operation(opId)?.randomOffset ?? false },
                        set: { v in
                            state.updateOperation(opId) { o in
                                o.randomOffset = v
                                o.ovOffset = true
                            }
                            state.addOverrideNotice(state.indexOf(opId), "偏移")
                        }
                    ))
                    Button("保存") { save() }
                        .buttonStyle(.borderedProminent)
                    Button("删除此操作") {
                        state.removeOperation(opId)
                        state.opPanelId = nil
                    }
                    .foregroundColor(.red)
                    Button("关闭") { state.opPanelId = nil }
                        .foregroundColor(.gray)
                }
                .padding(14)
                .frame(width: 260)
                .background(Color.white)
                .cornerRadius(14)
                .shadow(radius: 6)
            }
        }
        .onAppear {
            if !loaded, let op = state.operation(opId) {
                countText = String(op.count)
                intervalText = String(op.intervalMs)
                swipeText = String(op.swipeDurationMs)
                loaded = true
            }
        }
    }

    private func cycleType(_ op: Operation) {
        let types = [OpType.click, OpType.swipe, OpType.doubleClick, OpType.longClick,
                     OpType.longClick10s, OpType.home, OpType.back, OpType.notification]
        let i = types.firstIndex(of: op.type) ?? 0
        let next = types[(i + 1) % types.count]
        state.updateOperation(opId) { $0.type = next }
        state.opPanelId = nil
    }

    private func save() {
        guard let op = state.operation(opId) else { return }
        let newCount = max(0, Int(countText) ?? op.count)
        let newInterval = max(0, Int(intervalText) ?? op.intervalMs)
        let newSwipe = max(50, Int(swipeText) ?? op.swipeDurationMs)
        state.updateOperation(opId) { o in
            if newCount != o.count {
                o.count = newCount
                o.ovCount = true
            }
            if newInterval != o.intervalMs {
                o.intervalMs = newInterval
                o.ovInterval = true
            }
            if o.isSwipe { o.swipeDurationMs = newSwipe }
        }
        if newCount != op.count { state.addOverrideNotice(state.indexOf(opId), "执行次数") }
        if newInterval != op.intervalMs { state.addOverrideNotice(state.indexOf(opId), "间隔") }
        state.opPanelId = nil
    }
}
