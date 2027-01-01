import SwiftUI

struct CheatState: Decodable {
    struct Mod: Decodable, Identifiable {
        struct Row: Decodable {
            let name: String
            let value: Int
            let note: String
        }
        let id, label, title, ask, unit: String
        let on: Bool?
        let value: Int?
        let rows: [Row]?
    }
    let width, count: Int
    let info: String
    let hits, locks: [[Int]]
    let mods: [Mod]
}

enum CheatSwitches {
    private static let key = "mods"

    static var on: [String] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Bool] ?? [:])
            .filter(\.value).keys.sorted()
    }

    static func remember(_ id: String, _ v: Bool) {
        var d = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        d[id] = v
        UserDefaults.standard.set(d, forKey: key)
    }
}

struct CheatButton: View {
    @ObservedObject var engine: Engine
    var willOpen: () -> Void
    @State private var open = false

    var body: some View {
        Button("修改器…") {
            willOpen()
            open = true
        }
        .disabled(!engine.running)
        .sheet(isPresented: $open, onDismiss: { engine.pause(false) }) { CheatPanel(engine: engine) }
        .onChange(of: engine.running) { r in if !r { open = false } }
    }
}

struct CheatPanel: View {
    private struct Edit {
        let title: String
        var text: String
        let actions: [(label: String, command: String)]
    }

    private struct Row: Identifiable {
        let id: Int
        let text: String
        let action: () -> Void
    }

    @ObservedObject var engine: Engine
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var width = 4
    @State private var picking: String?
    @State private var edit: Edit?

    private var state: CheatState? { engine.cheats }
    private var picked: CheatState.Mod? { state?.mods.first { $0.id == picking } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("修改器").font(.title3.bold())
                Text("游戏已暂停").font(.caption).foregroundStyle(.secondary)
            }
            if let mods = state?.mods, !mods.isEmpty {
                HStack(spacing: 12) { ForEach(mods) { mod($0) } }
            }
            HStack(spacing: 8) {
                TextField("游戏里看到的数值", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { run("search \(width) \(query)") }
                Picker("", selection: $width) {
                    ForEach([4, 2, 1], id: \.self) { Text("\($0) 字节").tag($0) }
                }
                .labelsHidden().frame(width: 84)
                Button((state?.count ?? -1) < 0 ? "搜索" : "筛选") { run("search \(width) \(query)") }
                Button("重新开始") { run("reset") }
            }
            Text(picked?.title ?? state?.info ?? "")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
            if let e = edit { editor(e) }
            list(rows)
            Text("已锁定（点一下解锁）").font(.caption).foregroundStyle(.secondary)
            list(locks).frame(height: 84)
            HStack {
                Spacer()
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 460, height: 520)
        .onAppear {
            engine.pause(true)
            if let w = state?.width, w > 0 { width = w }
            engine.cheat("list")
        }
        .onDisappear { engine.pause(false) }
    }

    private var rows: [Row] {
        if let m = picked, let people = m.rows {
            return people.enumerated().map { i, r in
                Row(id: i, text: "\(r.name)    \(r.value) \(m.unit)\(r.note.isEmpty ? "" : "    " + r.note)") {
                    edit = Edit(title: "\(r.name) \(m.ask)", text: String(r.value),
                                actions: [("确定", "set \(m.id) \(i)")])
                }
            }
        }
        guard let s = state else { return [] }
        return s.hits.map { h in
            Row(id: h[0], text: String(format: "0x%08lX    当前值 %ld", h[0], h[1])) {
                edit = Edit(title: String(format: "0x%08lX", h[0]), text: String(h[1]),
                            actions: [("改一次", "write \(h[0]) \(s.width)"), ("锁定", "lock \(h[0]) \(s.width)")])
            }
        }
    }

    private var locks: [Row] {
        (state?.locks ?? []).map { l in
            Row(id: l[0], text: String(format: "0x%08lX    锁定为 %ld（%ld 字节）", l[0], l[2], l[1])) {
                engine.cheat("unlock \(l[0])")
            }
        }
    }

    private func run(_ command: String) {
        edit = nil
        picking = nil
        engine.cheat(command)
    }

    private func valid(_ e: Edit) -> Bool {
        Int(e.text.trimmingCharacters(in: .whitespaces)) != nil
    }

    private func editor(_ e: Edit) -> some View {
        HStack(spacing: 8) {
            Text(e.title).font(.callout).fixedSize()
            TextField("", text: Binding(get: { edit?.text ?? "" }, set: { edit?.text = $0 }))
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 60)
                .onSubmit {
                    if valid(e), let a = e.actions.first { run("\(a.command) \(e.text)") }
                }
            ForEach(e.actions, id: \.label) { a in
                Button(a.label) { run("\(a.command) \(e.text)") }
            }
            .disabled(!valid(e))
            Button("取消") { edit = nil }
        }
    }

    @ViewBuilder private func mod(_ m: CheatState.Mod) -> some View {
        if let on = m.on {
            Toggle(m.label, isOn: Binding(get: { on }, set: {
                CheatSwitches.remember(m.id, $0)
                run("set \(m.id) \($0 ? 1 : 0)")
            }))
            .toggleStyle(.checkbox)
        } else if m.rows != nil {
            Toggle(m.label, isOn: Binding(get: { picking == m.id }, set: {
                edit = nil
                picking = $0 ? m.id : nil
            }))
            .toggleStyle(.button)
        } else if let v = m.value {
            Button(m.label) {
                picking = nil
                edit = Edit(title: m.ask, text: String(v), actions: [("确定", "set \(m.id)")])
            }
        }
    }

    private func list(_ rows: [Row]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { r in
                    Button(action: r.action) {
                        Text(r.text)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3).padding(.horizontal, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
