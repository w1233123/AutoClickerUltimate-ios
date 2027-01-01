import SwiftUI

struct GlobalSettingsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    @Environment(\.dismiss) private var dismiss

    @State private var countText = "0"
    @State private var intervalText = "1000"
    @State private var durText = "60"
    @State private var radiusText = "6"
    @State private var offsetOn = false
    @State private var msg = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("全局覆盖（保存后覆盖当前脚本所有操作）") {
                    HStack {
                        Text("次数")
                        TextField("0=无限次", text: $countText).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("间隔(ms)")
                        TextField("", text: $intervalText).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("点击时长(ms)")
                        TextField("", text: $durText).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("随机偏移量(px)")
                        TextField("", text: $radiusText).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    Toggle("位置随机偏移", isOn: $offsetOn)
                    Button("保存") { save() }
                    if !msg.isEmpty {
                        Text(msg).font(.footnote).foregroundColor(.secondary)
                    }
                }

                if !state.overrideNotices.isEmpty {
                    Section("单独改动过的项") {
                        ForEach(state.overrideNotices, id: \.self) { n in
                            Text(n).font(.footnote)
                        }
                    }
                }
            }
            .navigationTitle("全局设置")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("返回") { dismiss() }
                }
            }
            .onAppear {
                countText = String(state.globalCount)
                intervalText = String(state.globalIntervalMs)
                durText = String(state.globalClickDurationMs)
                radiusText = String(state.globalOffsetRadius)
                offsetOn = state.globalOffset
            }
        }
    }

    private func save() {
        guard let cnt = Int(countText), let iv = Int(intervalText),
              let durIn = Int(durText), let radius = Int(radiusText) else {
            msg = "输入无效"
            return
        }
        if cnt < 0 || iv < 0 || durIn < 0 || radius < 0 {
            msg = "请输入非负整数"
            return
        }
        var dur = durIn
        if dur < 10 { dur = 10 }
        if dur > 500 {
            dur = 500
            msg = "点击时长超过 500ms，已自动改为 500ms（太长会变成长按）"
        }

        state.globalCount = cnt
        state.globalIntervalMs = iv
        state.globalClickDurationMs = dur
        state.globalOffsetRadius = radius
        state.globalOffset = offsetOn
        state.globalEnabled = true
        state.clearOverrideNotices()

        if var cur = state.currentEditScript {
            for gi in cur.groups.indices {
                for oi in cur.groups[gi].ops.indices {
                    cur.groups[gi].ops[oi].count = cnt
                    cur.groups[gi].ops[oi].intervalMs = iv
                    cur.groups[gi].ops[oi].clickDurationMs = dur
                    cur.groups[gi].ops[oi].offsetRadius = radius
                    cur.groups[gi].ops[oi].randomOffset = offsetOn
                    cur.groups[gi].ops[oi].ovCount = false
                    cur.groups[gi].ops[oi].ovInterval = false
                    cur.groups[gi].ops[oi].ovOffset = false
                }
            }
            for oi in cur.ops.indices {
                cur.ops[oi].count = cnt
                cur.ops[oi].intervalMs = iv
                cur.ops[oi].clickDurationMs = dur
                cur.ops[oi].offsetRadius = radius
                cur.ops[oi].randomOffset = offsetOn
                cur.ops[oi].ovCount = false
                cur.ops[oi].ovInterval = false
                cur.ops[oi].ovOffset = false
            }
            state.currentEditScript = cur
            state.dirty = true
        }
        if msg.isEmpty { msg = "已保存全局设置并覆盖所有操作" }
        engine.status = msg
        dismiss()
    }
}
