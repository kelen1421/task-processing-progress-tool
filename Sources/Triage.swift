import Foundation

enum DeskMode: String, CaseIterable, Identifiable {
    case all, action, result, active, later, pinned, noted
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部任务"
        case .action: return "需要处理"
        case .result: return "待看结果"
        case .active: return "进行中"
        case .later: return "稍后处理"
        case .pinned: return "已固定"
        case .noted: return "有备忘"
        }
    }
    var symbol: String {
        switch self {
        case .all: return "tray"
        case .action: return "exclamationmark.bubble"
        case .result: return "checkmark.circle"
        case .active: return "waveform"
        case .later: return "clock"
        case .pinned: return "pin"
        case .noted: return "note.text"
        }
    }
}
struct Hold: Codable, Equatable {
    let turn: String
    let until: Date
}
struct Reversal: Equatable {
    let id: String
    let turn: String
    let message: String
    let hold: Hold?
    let wasUnread: Bool
    let wasAlert: Bool
    let expires: Date
}
extension TaskRow {
    var token: String {
        if let key = completionKey { return key }
        return id + "/" + (abortStamp ?? String(updated.timeIntervalSince1970))
    }
    var folder: String { projectKey.isEmpty ? (path.isEmpty ? project : path) : projectKey }
    var label: String { title.isEmpty ? "未命名任务" : title }
    var projectTitle: String { project.isEmpty ? "未分组" : project }
    var hasReply: Bool { !reply.isEmpty }
    var shortened: Bool { reply.count > 1600 || limited }
}
struct DeskFilter: Equatable {
    var mode: DeskMode = .all
    var project = ""
    var query = ""
    var selection: String?
    var terms: [String] { query.split(whereSeparator: \.isWhitespace).map(String.init) }
    func active(_ visible: [TaskRow]) -> TaskRow? { visible.first { $0.id == selection } ?? visible.first }
    mutating func align(_ visible: [TaskRow]) {
        let next = active(visible)?.id
        if next != selection { selection = next }
    }
    mutating func move(_ delta: Int, in list: [TaskRow]) {
        guard !list.isEmpty else {
            selection = nil
            return
        }
        let i = list.firstIndex { $0.id == selection } ?? 0
        selection = list[max(0, min(list.count - 1, i + delta))].id
    }
}
struct DeskSnapshot {
    var groups: [SidebarProject] = []
    var counts: [DeskMode: Int] = [:]
    var projectCounts: [String: Int] = [:]
    var list: [TaskRow] = []
    var focus: TaskRow?
    init(_ model: Model, _ filter: DeskFilter, privateMode: Bool = false) {
        let terms = filter.terms
        var seen = Set<String>()
        for r in model.rows {
            if seen.insert(r.folder).inserted {
                groups.append(.init(id: r.folder, name: r.projectTitle, path: r.path))
            }
            let source = [r.title, r.project] + (privateMode ? [] : r.steps.map(\.0) + [model.notes[r.id] ?? ""])
            if !terms.isEmpty {
                let s = source.joined(separator: " ")
                guard terms.allSatisfy({ s.localizedCaseInsensitiveContains($0) }) else { continue }
            }
            if model.matches(r, filter.mode) {
                projectCounts[r.folder, default: 0] += 1
            }
            guard filter.project.isEmpty || r.folder == filter.project else { continue }
            for m in DeskMode.allCases where model.matches(r, m) { counts[m, default: 0] += 1 }
            if model.matches(r, filter.mode) { list.append(r) }
        }
        groups.sort {
            $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        list.sort(by: model.firstInQueue)
        focus = filter.active(list)
    }
}
extension Model {
    func rawInterruption(_ row: TaskRow) -> Bool {
        row.state == "已中断" && (row.abortTime ?? row.updated) >= trackingSince
            && !dismissedAborts.contains(row.token)
    }
    func recentlyInterrupted(_ row: TaskRow) -> Bool { rawInterruption(row) && !held(row) }
    func rawResult(_ row: TaskRow) -> Bool {
        row.state == "本轮结束" && row.completionKey != nil
            && ((row.completedAt ?? row.updated) >= trackingSince || manualReads.contains(row.completionKey ?? ""))
            && !hasViewedCompletion(row)
    }
    func requiresDecision(_ r: TaskRow) -> Bool { prompted.contains(r.id) || uncertain.contains(r.id) }
    func holdable(_ r: TaskRow) -> Bool { !requiresDecision(r) && (rawInterruption(r) || rawResult(r)) }
    func held(_ r: TaskRow) -> Bool {
        guard let h = holds[r.id], h.turn == r.token, h.until > deskClock else { return false }
        return holdable(r)
    }
    func saveHolds() {
        if let data = try? JSONEncoder().encode(holds) { preferences.set(data, forKey: "turnHolds");recordOverlayAdoption("turnHolds") }
    }
    func tick(_ now: Date) {
        deskClock = now
        let recent = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let keep = holds.filter { id, h in
            guard h.until > now else { return false }
            guard let row = recent[id], row.state != "记录不可读", row.state != "暂无状态" else { return true }
            return row.token == h.turn && holdable(row)
        }
        if keep != holds {
            holds = keep
            saveHolds()
        }
        if let undo = reversal, undo.expires <= now || recent[undo.id]?.token != undo.turn { reversal = nil }
    }
    func setNote(_ id: String, _ value: String) {
        let s = String(value.prefix(2000))
        if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            notes.removeValue(forKey: id)
        } else {
            notes[id] = s
        }
        preferences.set(notes, forKey: "deskNotes")
    }
    func remember(_ r: TaskRow, _ message: String) {
        reversal = Reversal(
            id: r.id, turn: r.token, message: message, hold: holds[r.id], wasUnread: rawResult(r),
            wasAlert: rawInterruption(r), expires: Date().addingTimeInterval(12))
    }
    func deferTask(_ r: TaskRow, to until: Date) {
        guard until > deskClock, holdable(r), rows.contains(where: { $0.id == r.id && $0.token == r.token }) else {
            return
        }
        remember(r, "已移入稍后处理")
        holds[r.id] = Hold(turn: r.token, until: until)
        saveHolds()
    }
    func dropHold(_ row: TaskRow) {
        guard let h = holds[row.id], h.turn == row.token else { return }
        holds.removeValue(forKey: row.id)
        saveHolds()
    }
    func undoTriage() {
        guard let previous = reversal else { return }
        reversal = nil
        guard previous.expires > Date(),
            let r = rows.first(where: { $0.id == previous.id && $0.token == previous.turn })
        else { return }
        if previous.wasUnread && !rawResult(r) { markUnread(r) }
        if previous.wasAlert {
            dismissedAborts.remove(r.token)
            preferences.set(Array(dismissedAborts), forKey: "clearedInterruptions");recordOverlayAdoption("clearedInterruptions")
        }
        holds[r.id] = previous.hold
        saveHolds()
    }
    func finishReview(_ row: TaskRow) {
        guard !requiresDecision(row), rows.contains(where: { $0.id == row.id && $0.token == row.token }) else {
            return
        }
        if rawInterruption(row) {
            remember(row, "已确认中断")
            clearAbort(row)
        } else if rawResult(row) {
            remember(row, "已标为已读")
            acknowledge(card(for: row))
        }
    }
    func clearAbort(_ row: TaskRow) {
        dropHold(row)
        dismissedAborts.insert(row.token)
        preferences.set(Array(dismissedAborts), forKey: "clearedInterruptions");recordOverlayAdoption("clearedInterruptions")
    }
    func markUnread(_ row: TaskRow) {
        guard let k = row.completionKey else { return }
        manualReads.insert(k)
        preferences.set(Array(manualReads), forKey: "manualFollowUp");recordOverlayAdoption("manualFollowUp")
    }
    func removeFollowUp(_ row: TaskRow) {
        dropHold(row)
        if let k = row.completionKey, manualReads.remove(k) != nil {
            preferences.set(Array(manualReads), forKey: "manualFollowUp");recordOverlayAdoption("manualFollowUp")
        }
    }
    func reason(_ row: TaskRow) -> String? {
        if prompted.contains(row.id) { return summaries[row.id]?.title ?? "等待回答或审批" }
        if uncertain.contains(row.id) { return "发送待核对" }
        if recentlyInterrupted(row) { return "上轮中断" }
        if row.state == "记录不可读" && isPinned(row.id) { return "记录暂不可读" }
        return nil
    }
    func matches(_ r: TaskRow, _ mode: DeskMode) -> Bool {
        switch mode {
        case .action: return reason(r) != nil
        case .result: return isPendingCompletion(r) && reason(r) == nil
        case .active: return r.state == "运行中" && reason(r) == nil
        case .later: return held(r)
        case .pinned: return isPinned(r.id)
        case .noted: return notes[r.id] != nil
        case .all: return true
        }
    }
    func priority(_ row: TaskRow) -> Int {
        if prompted.contains(row.id) { return 0 }
        if uncertain.contains(row.id) { return 1 }
        if reason(row) != nil { return 2 }
        if isPendingCompletion(row) { return 3 }
        if row.state == "运行中" { return 4 }
        if held(row) { return 6 }
        if isPinned(row.id) { return 5 }
        return 7
    }
    func firstInQueue(_ a: TaskRow, _ b: TaskRow) -> Bool {
        let l = priority(a)
        let r = priority(b)
        if l != r { return l < r }
        if l == 6, let x = holds[a.id], let y = holds[b.id], x.until != y.until { return x.until < y.until }
        if isPinned(a.id) != isPinned(b.id) { return isPinned(a.id) }
        if a.updated != b.updated { return a.updated > b.updated }
        return a.id < b.id
    }
    func queue(_ mode: DeskMode, _ query: String = "") -> [TaskRow] {
        DeskSnapshot(self, .init(mode: mode, query: query)).list
    }
    func headline(_ row: TaskRow) -> String {
        if let issue = reason(row) { return issue }
        if held(row) { return "稍后处理" }
        if isPendingCompletion(row) { return "结果待查看" }
        if row.state == "运行中" { return "进行中" }
        if row.state == "本轮结束" { return hasViewedCompletion(row) ? "已查看" : "本轮结束" }
        if row.state == "已中断" { return dismissedAborts.contains(row.token) ? "中断已确认" : "已中断" }
        return row.state
    }
    func switchPromptSet(_ ids: Set<String>) { if prompted != ids { prompted = ids } }
    func beginDelivery(_ id: String) {
        var pending = Set(preferences.stringArray(forKey: "unconfirmedDelivery") ?? []).union(uncertain)
        pending.insert(id)
        preferences.set(Array(pending), forKey: "unconfirmedDelivery");recordOverlayAdoption("unconfirmedDelivery")
        preferences.synchronize()
    }
    func setDelivery(_ id: String, waiting: Bool) {
        if waiting { uncertain.insert(id) } else { uncertain.remove(id) }
        var pending = Set(preferences.stringArray(forKey: "unconfirmedDelivery") ?? []).union(uncertain)
        if waiting { pending.insert(id) } else { pending.remove(id) }
        preferences.set(Array(pending), forKey: "unconfirmedDelivery");recordOverlayAdoption("unconfirmedDelivery")
    }
}
