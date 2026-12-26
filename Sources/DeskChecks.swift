import Foundation
import SQLite3

func runInboxTests() {
    let suite = "org.taskprogress.tests.inbox." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    // Unique synthetic preference domain retained.
    let t = Date()
    let model = Model(preferences: prefs, now: t)
    var a = TaskRow(id: "one", title: "核对口播", project: "拍摄", path: "/fixture", state: "已中断")
    a.updated = t.addingTimeInterval(2)
    a.abortStamp = "round1"
    var b = TaskRow(id: "two", title: "拆解分镜", project: "拍摄", path: "/fixture", state: "本轮结束")
    b.completionKey = "two:turn1"
    b.completedAt = a.updated
    var c = TaskRow(id: "three", title: "核对人数", project: "排期", path: "/fixture", state: "运行中")
    c.steps = [("发出邀请", "in_progress")]
    let rows = [c, b, a]
    model.rows = rows
    precondition(model.visible.count == 3 && model.queue(.all).map(\.id) == ["one", "two", "three"])
    precondition(model.queue(.all, "拍摄 核对").map(\.id) == ["one"] && model.queue(.all, "邀请").first?.id == "three")
    model.clearAbort(a)
    precondition(model.visible.count == 2 && !Model(preferences: prefs).recentlyInterrupted(a))
    a.abortStamp = "round2"
    precondition(Model(preferences: prefs).recentlyInterrupted(a))
    precondition(!model.openTaskChat(b) { false } && model.isPendingCompletion(b))
    model.acknowledge(model.card(for: b))
    precondition(model.queue(.result).isEmpty)
    model.markUnread(b)
    precondition(Model(preferences: prefs).isPendingCompletion(b))
    precondition(model.openTaskChat(b) { true } && !Model(preferences: prefs).isPendingCompletion(b))
    model.switchPromptSet([c.id])
    precondition(model.queue(.action).first?.id == c.id && model.queue(.active).isEmpty)
    model.switchPromptSet([])
    model.beginDelivery(b.id)
    model.beginDelivery(c.id)
    model.setDelivery(c.id, waiting: false)
    precondition(model.uncertain.isEmpty)
    let restarted = Model(preferences: prefs)
    restarted.rows = rows
    precondition(restarted.uncertain == [b.id] && restarted.queue(.action).first?.id == b.id)
    let session = ChatService(model: restarted).session(for: b)
    session.draft = "测试"
    precondition(session.uncertainDelivery && !session.canSend)
    restarted.setDelivery(b.id, waiting: false)
    precondition(Model(preferences: prefs).uncertain.isEmpty)
    print(
        "PASS inbox: priorities, terms, prompts, interruption rounds, failed open, follow-up, independent receipts and restart guard"
    )
}

func runInboxFileTests() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inbox-test-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // Keep generated synthetic fixture.
    var db: OpaquePointer?
    precondition(sqlite3_open(folder.appendingPathComponent("state_5.sqlite").path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    func query(_ s: String) { precondition(sqlite3_exec(db, s, nil, nil, nil) == SQLITE_OK) }
    // Only required columns are present. The reader must tolerate omitted metadata.
    query("CREATE TABLE threads(id TEXT,title TEXT,cwd TEXT,rollout_path TEXT,archived INTEGER,updated_at INTEGER)")
    let log = folder.appendingPathComponent("events.jsonl")
    query(
        "INSERT INTO threads VALUES ('alpha','测试','/test','\(log.path.replacingOccurrences(of:"'",with:"''"))',0,1)"
    )
    func line(_ kind: String) -> Data {
        Data(("{\"type\":\"event_msg\",\"payload\":{\"type\":\"" + kind + "\"}}\n").utf8)
    }
    let reader = Reader(root: folder.path)
    func state() -> String {
        let sn = reader.read()
        precondition(sn.error == nil && sn.rows.count == 1)
        return sn.rows[0].state
    }
    let start = line("task_started")
    let stop = line("task_aborted")
    precondition(stop.count == start.count)
    try start.write(to: log)
    precondition(state() == "运行中")
    try stop.write(to: log)
    precondition(state() == "已中断")
    try start.write(to: log, options: .atomic)
    let complete = line("task_complete")
    let f = try FileHandle(forWritingTo: log)
    try f.seekToEnd()
    try f.write(contentsOf: complete.dropLast())
    precondition(state() == "运行中")
    try f.write(contentsOf: Data([10]))
    try f.close()
    precondition(state() == "本轮结束")
    try FileManager.default.moveItem(at:log,to:folder.appendingPathComponent("events-before-missing-test.jsonl"))
    precondition(state() == "记录不可读")
    try start.write(to: log)
    precondition(state() == "运行中")
    query("ALTER TABLE threads RENAME TO prior_threads")
    precondition(reader.read().error != nil)
    print("PASS: minimal SQLite schema, replacement, split event, deletion, recovery, invalid schema")
}
