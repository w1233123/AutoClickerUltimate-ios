import SwiftUI

struct IDItem: Identifiable {
    let id: String
}

struct ArchiveView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var engine: RunEngine
    @Environment(\.dismiss) private var dismiss
    let showUnsaved: Bool

    @State private var scripts: [Script] = []
    @State private var editItem: IDItem?
    @State private var showUnsavedSheet = false
    @State private var renameItem: IDItem?
    @State private var renameText = ""
    @State private var showRename = false
    @State private var deleteItem: IDItem?
    @State private var showDeleteConfirm = false
    @State private var showDeleteAll = false
    @State private var showSaveAs = false
    @State private var saveAsText = ""
    @State private var msg = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if scripts.isEmpty {
                        Text(showUnsaved ? "暂无未保存的存档" : "暂无脚本")
                            .foregroundColor(.secondary)
                    }
                    ForEach(scripts) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).font(.headline)
                            Text("\(s.totalStepCount) 个操作 · 保存于 \(s.savedAtDesc)")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { editItem = IDItem(id: s.id) }
                        .contextMenu {
                            Button("重命名") {
                                renameItem = IDItem(id: s.id)
                                renameText = s.name
                                showRename = true
                            }
                            Button("删除", role: .destructive) { requestDelete(s) }
                        }
                    }
                } header: {
                    Text("\(showUnsaved ? "未保存存档" : "存档") · \(scripts.count) 个")
                }

                Section("操作") {
                    if !showUnsaved {
                        Button("保存") { saveCurrent() }
                        Button("另存为") {
                            saveAsText = state.currentEditScript?.name ?? ""
                            showSaveAs = true
                        }
                        Button("未保存存档") { showUnsavedSheet = true }
                    }
                    if showUnsaved {
                        Button("删除全部未保存存档", role: .destructive) { showDeleteAll = true }
                    }
                }

                if !msg.isEmpty {
                    Section {
                        Text(msg).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle(showUnsaved ? "未保存存档" : "存档")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("返回") { dismiss() }
                }
            }
            .onAppear { refresh() }
            .sheet(item: $editItem) { item in
                EditView(scriptId: item.id)
            }
            .sheet(isPresented: $showUnsavedSheet) {
                ArchiveView(showUnsaved: true)
            }
            .alert("重命名脚本", isPresented: $showRename) {
                TextField("名称", text: $renameText)
                Button("确定") { doRename() }
                Button("取消", role: .cancel) {}
            }
            .alert("另存为", isPresented: $showSaveAs) {
                TextField("输入新存档名称", text: $saveAsText)
                Button("保存") { doSaveAs() }
                Button("取消", role: .cancel) {}
            }
            .alert("删除全部未保存存档", isPresented: $showDeleteAll) {
                Button("删除全部", role: .destructive) { deleteAllUnsaved() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("确定删除所有未保存存档？此操作不可恢复。")
            }
            .alert("删除脚本", isPresented: $showDeleteConfirm) {
                Button("删除", role: .destructive) {
                    if let item = deleteItem { doDelete(item.id) }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("确定删除「\(deleteName)」？此操作不可恢复。")
            }
        }
    }

    private var deleteName: String {
        if let id = deleteItem?.id, let s = scripts.first(where: { $0.id == id }) { return s.name }
        return ""
    }

    private func refresh() {
        scripts = Store.load().filter { $0.unsaved == showUnsaved }
    }

    /// 保存：覆盖当前打开的存档
    private func saveCurrent() {
        guard var cur = state.currentEditScript else {
            msg = "当前没有打开的脚本"
            return
        }
        let nm = cur.name.trimmingCharacters(in: .whitespaces)
        if nm.isEmpty || cur.name == "未保存" { cur.name = "未命名存档" }
        cur.unsaved = false
        cur.savedAt = nowMillis()
        cur.runTimeEnabled = state.timerEnabled
        cur.runTimeHour = state.targetHour
        cur.runTimeMinute = state.targetMinute
        cur.runTimeSecond = state.targetSecond
        cur.runTimeMillis = state.targetMillis
        cur.timeSource = state.timeSource

        var all = Store.load()
        if let i = all.firstIndex(where: { $0.id == cur.id }) {
            all[i] = cur
        } else {
            all.append(cur)
        }
        if !Store.save(all) {
            msg = "保存失败：无法写入 \(Store.scriptsFile.path)"
            return
        }
        state.currentEditScript = cur
        state.dirty = false
        msg = "已保存：\(cur.name)（\(Store.scriptsFile.path)）"
        refresh()
    }

    /// 另存为：新建一个存档
    private func doSaveAs() {
        guard var cur = state.currentEditScript else {
            msg = "当前没有打开的脚本"
            return
        }
        var nm = saveAsText.trimmingCharacters(in: .whitespaces)
        if nm.isEmpty { nm = "未命名脚本" }
        var all = Store.load()
        if let i = all.firstIndex(where: { $0.id == cur.id }) {
            all[i] = cur
        }
        cur.id = "\(nowMillis())_\(Int.random(in: 0..<1000))"
        cur.name = nm
        cur.unsaved = false
        cur.savedAt = nowMillis()
        cur.runTimeEnabled = state.timerEnabled
        cur.runTimeHour = state.targetHour
        cur.runTimeMinute = state.targetMinute
        cur.runTimeSecond = state.targetSecond
        cur.runTimeMillis = state.targetMillis
        cur.timeSource = state.timeSource
        all.append(cur)
        if !Store.save(all) {
            msg = "另存失败：无法写入 \(Store.scriptsFile.path)"
            return
        }
        state.currentEditScript = cur
        state.dirty = false
        msg = "已另存为：\(nm)"
        refresh()
    }

    private func requestDelete(_ s: Script) {
        if showUnsaved {
            doDelete(s.id)
        } else {
            deleteItem = IDItem(id: s.id)
            showDeleteConfirm = true
        }
    }

    private func doDelete(_ id: String) {
        var all = Store.load()
        all.removeAll(where: { $0.id == id })
        if !Store.save(all) {
            msg = "删除失败：无法写入存档文件"
            return
        }
        if state.currentEditScript?.id == id {
            state.currentEditScript = nil
        }
        refresh()
        msg = "已删除"
    }

    private func doRename() {
        guard let item = renameItem else { return }
        let nm = renameText.trimmingCharacters(in: .whitespaces)
        guard !nm.isEmpty else { return }
        var all = Store.load()
        if let i = all.firstIndex(where: { $0.id == item.id }) {
            all[i].name = nm
        }
        if !Store.save(all) {
            msg = "重命名失败：无法写入存档文件"
            return
        }
        refresh()
    }

    private func deleteAllUnsaved() {
        var all = Store.load()
        let before = all.count
        all.removeAll(where: { $0.unsaved })
        let removed = before - all.count
        if removed == 0 {
            msg = "没有未保存存档"
            return
        }
        if state.currentEditScript?.unsaved == true {
            state.currentEditScript = nil
        }
        if !Store.save(all) {
            msg = "删除失败：无法写入存档文件"
            return
        }
        refresh()
        msg = "已删除 \(removed) 个未保存存档"
    }
}
