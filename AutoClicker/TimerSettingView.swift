import SwiftUI

struct TimerSettingView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    @EnvironmentObject var time: TimeSource
    @Environment(\.dismiss) private var dismiss

    @State private var h = "0"
    @State private var m = "0"
    @State private var s = "0"
    @State private var ms = "0"
    @State private var enabled = false
    @State private var src = 0
    @State private var msg = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("时间源（自动延迟修正）") {
                    Picker("时间源", selection: $src) {
                        ForEach(0..<4, id: \.self) { i in
                            Text(TimeSource.names[i]).tag(i)
                        }
                    }
                    .onChange(of: src) { v in
                        state.timeSource = v
                        time.ok = false
                        Task { await time.sync(source: v) }
                    }
                    TimelineView(.periodic(from: Date(), by: 0.05)) { _ in
                        VStack(alignment: .leading, spacing: 2) {
                            if time.ok {
                                Text("\(TimeSource.name(state.timeSource)) \(TimeSource.formatMs(time.nowMs()))")
                                Text("延迟 \(time.latencyMs)ms，本地误差修正 \(time.offsetMs() >= 0 ? "+" : "")\(time.offsetMs())ms")
                                    .font(.caption).foregroundColor(.secondary)
                            } else {
                                Text("网络时间同步失败，使用手机本地时间 \(TimeSource.formatMs(nowMillis()))")
                            }
                        }
                    }
                }

                Section("目标时刻 时:分:秒.毫秒") {
                    HStack {
                        Text("时")
                        TextField("0-23", text: $h).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                        Text("分")
                        TextField("0-59", text: $m).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                        Text("秒")
                        TextField("0-59", text: $s).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("毫秒")
                        TextField("0-999", text: $ms).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    Toggle("启用运行时间", isOn: $enabled)
                    TimelineView(.periodic(from: Date(), by: 0.05)) { _ in
                        Text(previewText).font(.footnote)
                    }
                }

                Section {
                    Button("保存") { save() }
                    if !msg.isEmpty {
                        Text(msg).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("设置运行时间")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("返回") { dismiss() }
                }
            }
            .onAppear {
                h = String(state.targetHour)
                m = String(state.targetMinute)
                s = String(state.targetSecond)
                ms = String(state.targetMillis)
                enabled = state.timerEnabled
                src = state.timeSource
                Task { await time.sync(source: state.timeSource) }
            }
        }
    }

    private func parsed() -> (Int, Int, Int, Int)? {
        guard let ih = Int(h), let im = Int(m), let isv = Int(s), let ims = Int(ms) else { return nil }
        guard (0...23).contains(ih), (0...59).contains(im),
              (0...59).contains(isv), (0...999).contains(ims) else { return nil }
        return (ih, im, isv, ims)
    }

    private var previewText: String {
        guard let p = parsed() else { return "时间范围无效" }
        let tomorrow = state.isTomorrow(p.0, p.1, p.2, p.3)
        let delay = state.millisToTarget(p.0, p.1, p.2, p.3)
        return "将在\(tomorrow ? "明天 " : "今天 ")\(String(format: "%02d:%02d:%02d.%03d", p.0, p.1, p.2, p.3)) 运行\n还有 \(state.formatDuration(delay))"
    }

    private func save() {
        guard let p = parsed() else {
            msg = "时间范围无效（时0-23 分秒0-59 毫秒0-999）"
            return
        }
        state.targetHour = p.0
        state.targetMinute = p.1
        state.targetSecond = p.2
        state.targetMillis = p.3
        state.timerEnabled = enabled
        let delay = state.millisToTarget(p.0, p.1, p.2, p.3)
        state.targetEpochMs = nowMillis() + delay
        if var cur = state.currentEditScript {
            cur.timeSource = state.timeSource
            cur.runTimeEnabled = state.timerEnabled
            cur.runTimeHour = p.0
            cur.runTimeMinute = p.1
            cur.runTimeSecond = p.2
            cur.runTimeMillis = p.3
            state.currentEditScript = cur
        }
        let tomorrow = state.targetIsTomorrow()
        msg = "已保存：将在\(tomorrow ? "明天 " : "今天 ")\(state.targetDesc()) 开始运行"
        engine.status = msg
        dismiss()
    }
}
