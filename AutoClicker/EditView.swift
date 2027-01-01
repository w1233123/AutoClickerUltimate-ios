import SwiftUI

struct EditView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    @Environment(\.dismiss) private var dismiss
    let scriptId: String

    @State private var loaded = false
    @State private var opSheetId: String?
    @State private var showOpSheet = false
    @State private var showNewGroup = false
    @State private var groupName = ""
    @State private var renameGroupId: String?
    @State private var renameName = ""
    @State private var showRenameGroup = false

    var body: some View {
        NavigationStack {
            Form {
                if let s = state.currentEditScript {
                    Section("脚本") {
                        TextField("名称", text: Binding(
                            get: { state.currentEditScript?.name ?? "" },
                            set: { v in state.updateScript { $0.name = v } }
                        ))
                        Toggle("循环整个脚本", isOn: Binding(
                            get: { state.currentEditScript?.loop ?? false },
                            set: { v in state.updateScript { $0.loop = v } }
                        ))
                        Toggle("定时时间", isOn: Binding(
                            get: { state.currentEditScript?.scheduleEnabled ?? false },
                            set: { v in state.updateScript { $0.scheduleEnabled = v } }
                        ))
                        Text(s.scheduleEnabled
                             ? "定时时间：\(s.scheduleDesc)（在「设置运行时间」里改）"
                             : "定时时间：未设置（在「设置运行时间」里改）")
                            .font(.caption).foregroundColor(.secondary)
                    }

                    Section("操作") {
                        ForEach(s.ops) { op in opRow(op) }
                    }

                    ForEach(s.groups) { g in
                        Section {
                            Button {
                                state.toggleGroup(g.id)
                            } label: {
                                Text("\(g.expanded ? "▼" : "▶") 【\(g.name)】 \(g.ops.count) 个操作 ×\(g.repeatCount) 次")
                                    .foregroundColor(.blue)
                            }
                            .contextMenu {
                                Button("重命名") {
                                    renameGroupId = g.id
                                    renameName = g.name
                                    showRenameGroup = true
                                }
                                Button("删除分组", role: .destructive) { state.removeGroup(g.id) }
                            }
                            if g.expanded {
                                ForEach(g.ops) { op in opRow(op) }
                            }
                        }
                    }

                    Section("添加") {
                        Button("添加点击") { engine.addOp(type: OpType.click) }
                        Button("添加滑动") { engine.addOp(type: OpType.swipe) }
                        Button("新建分组") {
                            groupName = ""
                            showNewGroup = true
                        }
                    }

                    Section {
                        Button("运行") { runNow() }
                    }
                } else {
                    Text("脚本已不存在")
                }
            }
            .navigationTitle("编辑脚本")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("返回") { dismiss() }
                }
            }
            .onAppear { load() }
            .sheet(isPresented: $showOpSheet) {
                if let id = opSheetId {
                    OpEditSheet(opId: id)
                }
            }
            .alert("新建分组", isPresented: $showNewGroup) {
                TextField("分组名称", text: $groupName)
                Button("创建") { state.addGroup(name: groupName) }
                Button("取消", role: .cancel) {}
            }
            .alert("重命名分组", isPresented: $showRenameGroup) {
                TextField("分组名称", text: $renameName)
                Button("确定") {
                    if let id = renameGroupId { state.renameGroup(id, name: renameName) }
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func opRow(_ op: Operation) -> some View {
        Text("\(state.indexOf(op.id)). \(op.shortDesc)")
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { openEdit(op) }
            .contextMenu {
                Button("编辑") { openEdit(op) }
                Button("删除", role: .destructive) { engine.removeOperation(op.id) }
            }
    }

    private func openEdit(_ op: Operation) {
        opSheetId = op.id
        showOpSheet = true
    }

    private func load() {
        if loaded { return }
        loaded = true
        if let s = Store.findById(Store.load(), scriptId) {
            state.setEditScript(s)
        } else if state.currentEditScript?.id != scriptId {
            dismiss()
        }
    }

    private func runNow() {
        guard var s = state.currentEditScript else { return }
        s.name = s.name.trimmingCharacters(in: .whitespaces)
        if s.name.isEmpty { s.name = "未命名脚本" }
        var all = Store.load()
        if let i = all.firstIndex(where: { $0.id == s.id }) {
            all[i] = s
        } else {
            all.append(s)
        }
        if !Store.save(all) {
            engine.status = "保存失败：无法写入 \(Store.scriptsFile.path)"
        }
        state.currentEditScript = s
        state.dirty = false
        engine.load(s)
        dismiss()
    }
}

struct OpEditSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let opId: String
    @State private var countText = ""
    @State private var intervalText = ""
    @State private var swipeText = ""
    @State private var msg = ""

    var body: some View {
        NavigationStack {
            Form {
                if let op = state.operation(opId) {
                    Section("编辑\(op.typeName)") {
                        TextField("执行几次（0=无限次）", text: $countText)
                            .keyboardType(.numberPad)
                        TextField("每次间隔(ms)", text: $intervalText)
                            .keyboardType(.numberPad)
                        if op.isSwipe {
                            TextField("滑动时长(ms)", text: $swipeText)
                                .keyboardType(.numberPad)
                        }
                    }
                    Section {
                        Button("确定") { save(op) }
                        if !msg.isEmpty {
                            Text(msg).font(.caption).foregroundColor(.red)
                        }
                    }
                } else {
                    Text("操作已不存在")
                }
            }
            .navigationTitle("编辑操作")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                if let op = state.operation(opId) {
                    countText = String(op.count)
                    intervalText = String(op.intervalMs)
                    swipeText = String(op.swipeDurationMs)
                }
            }
        }
    }

    private func save(_ op: Operation) {
        guard let c = Int(countText), let iv = Int(intervalText) else {
            msg = "输入无效"
            return
        }
        var sw = op.swipeDurationMs
        if op.isSwipe {
            guard let v = Int(swipeText) else {
                msg = "输入无效"
                return
            }
            sw = max(50, v)
        }
        state.updateOperation(opId) { o in
            o.count = max(0, c)
            o.intervalMs = max(0, iv)
            if o.isSwipe { o.swipeDurationMs = sw }
        }
        dismiss()
    }
}
