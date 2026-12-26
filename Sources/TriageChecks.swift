import Foundation
import SQLite3

func triageChecks() throws {
    let suite = "org.taskprogress.tests.queue." + UUID().uuidString
    let p = UserDefaults(suiteName: suite)!
    // Unique synthetic preference domain retained.
    let t = Date()
    let m = Model(preferences: p, now: t)
    var items: [TaskRow] = []
    for i in 0..<20 {
        var r = TaskRow(id: "w\(i)", title: "剪辑 \(i)", project: "同名项目", path: "/test", projectKey: "p\(i%2)")
        r.state = i < 6 ? "本轮结束" : i < 10 ? "已中断" : "运行中"
        r.updated = t.addingTimeInterval(Double(i))
        if i < 6 {
            r.completionKey = "w\(i):A"
            r.completedAt = r.updated
        } else if i < 10 {
            r.abortStamp = "a\(i)"
        } else {
            r.steps = [("核对口播", "in_progress")]
        }
        items.append(r)
    }
    m.rows = items
    m.togglePin(items[0].id)
    let first = items[0]
    let stopped = items[6]
    let filter = DeskFilter(project: "p0")
    let result = DeskSnapshot(m, filter)
    precondition(result.list.count == 10 && result.counts[.result] == 3 && result.groups.count == 2)
    var cursor = DeskFilter()
    cursor.align(m.queue(.all))
    let prior = cursor.selection
    m.uncertain = [first.id]
    cursor.align(m.queue(.all))
    precondition(m.queue(.all).first?.id == first.id && cursor.selection == prior)
    cursor.move(-1, in: m.queue(.all))
    precondition(cursor.selection == first.id)
    cursor.move(-1, in: m.queue(.all))
    precondition(cursor.selection == first.id)
    m.deferTask(first, to: t.addingTimeInterval(60))
    precondition(m.holds.isEmpty)
    m.uncertain = []
    print("PASS 20 个并行会话的分组、同名项目隔离、重排保留选择、导航边界和待核对保护")
    m.deferTask(first, to: t.addingTimeInterval(60))
    m.deferTask(stopped, to: t.addingTimeInterval(120))
    precondition(m.visible.count == 18 && m.queue(.later).map(\.id) == [first.id, stopped.id])
    precondition(m.queue(.action).count == 3 && m.queue(.result).count == 5)
    let other = Model(preferences: p, now: t.addingTimeInterval(4))
    other.rows = items
    precondition(other.queue(.later).count == 2)
    other.tick(t.addingTimeInterval(61))
    precondition(other.isPendingCompletion(first) && other.queue(.later).count == 1)
    other.tick(t.addingTimeInterval(121))
    precondition(other.recentlyInterrupted(stopped) && other.queue(.later).isEmpty)
    m.switchPromptSet([first.id])
    precondition(!m.held(first) && m.reason(first) != nil)
    m.tick(t)
    m.switchPromptSet([])
    precondition(m.isPendingCompletion(first))
    m.rows[6].abortStamp = "different"
    m.tick(t)
    precondition(m.holds.isEmpty && m.recentlyInterrupted(m.rows[6]))
    print("PASS 稍后处理跨重启、到期恢复、审批穿透、第二轮中断重现及浮窗同步")
    m.finishReview(first)
    precondition(!m.isPendingCompletion(first))
    m.undoTriage()
    precondition(m.isPendingCompletion(first))
    m.finishReview(m.rows[6])
    precondition(!m.recentlyInterrupted(m.rows[6]))
    m.undoTriage()
    precondition(m.recentlyInterrupted(m.rows[6]))
    m.deferTask(first, to: t.addingTimeInterval(60))
    m.undoTriage()
    precondition(m.holds.isEmpty)
    m.finishReview(first)
    m.rows[0].completionKey = "w0:B"
    m.undoTriage()
    precondition(m.isPendingCompletion(m.rows[0]) && !m.isPendingCompletion(first))
    m.finishReview(m.rows[0])
    m.tick(t.addingTimeInterval(30))
    m.undoTriage()
    precondition(!m.isPendingCompletion(m.rows[0]))
    print("PASS 已读、中断和推迟可撤销，撤销仅作用于原轮次且会超时")
    m.setNote(first.id, "二校后补上字幕")
    precondition(Model(preferences: p).notes[first.id] == "二校后补上字幕")
    let notes = DeskFilter(mode: .noted, query: "剪辑 字幕")
    precondition(DeskSnapshot(m, notes).focus?.id == first.id)
    precondition(DeskSnapshot(m, notes, privateMode: true).list.isEmpty)
    precondition(DeskSnapshot(m, .init(query: "口播"), privateMode: true).list.isEmpty)
    precondition(m.queue(.all, "口播").count == 10)
    m.setNote(first.id, "  ")
    precondition(m.queue(.noted).isEmpty)
    print("PASS 备忘持久化、组合搜索、隐藏正文时排除计划和备忘、清空备忘")
    let chat = ChatService(model: m)
    let phantom = TaskRow(id: "not-written", title: "新对话", project: "测试", path: "/test")
    let session = chat.session(for: phantom)
    session.ownedExecutor = true
    session.ownedTurnID = "new-turn"
    let question: [String: Any] = [
        "threadId": phantom.id, "turnId": "new-turn", "questions": [["isSecret": true, "question": "私密内容"]],
    ]
    for _ in 0..<2 { chat.request(1331, "item/tool/requestUserInput", question) }
    precondition(m.queue(.action).first?.id == phantom.id && session.prompts.count == 1)
    precondition(m.summaries[phantom.id]?.line.contains("私密内容") == false)
    chat.receive(
        "turn/completed", ["threadId": phantom.id, "turn": ["id": "previous-turn", "status": "completed"]])
    chat.receive("item/agentMessage/delta", ["threadId": phantom.id, "turnId": "previous-turn", "delta": "late"])
    precondition(session.ownedTurnID == "new-turn" && !session.prompts.isEmpty && session.messages.isEmpty)
    chat.receive("serverRequest/resolved", ["threadId": phantom.id, "requestId": 1331])
    precondition(!m.prompted.contains(phantom.id) && session.prompts.isEmpty)
    print("PASS 索引写入前的问题、重复请求、私密问题隐藏、迟到的旧轮次事件不覆盖当前请求")
    let stale=Model(preferences:p,now:Date().addingTimeInterval(-7200))
    stale.rows=items
    stale.deferTask(items[4],to:Date().addingTimeInterval(600))
    precondition(stale.held(items[4]) && stale.reversal!.expires>Date())
    stale.undoTriage()
    precondition(stale.isPendingCompletion(items[4]))
    print("PASS 撤销期限按操作时刻计算，旧快照不缩短有效期")
    let draft1 = chat.newSession(workspace: "/project", prompt: "只改第一句")
    let draft2 = chat.newSession(workspace: "/project", prompt: "核对最后一个数据")
    precondition(m.draftIDs.count == 2 && draft1.initialDraftKey != draft2.initialDraftKey)
    let afterRestart = Model(preferences: p)
    let chat2 = ChatService(model: afterRestart)
    let copy1 = chat2.restoreDraft(afterRestart.drafts.first { $0.id == draft1.initialDraftKey }!)!
    precondition(copy1.draft == "只改第一句" && copy1.workspace == "/project" && copy1.threadID == nil)
    copy1.threadID = "server-id"
    chat2.saveDraft(copy1)
    precondition(afterRestart.draftIDs == ["server-id", draft2.initialDraftKey])
    copy1.draft = ""
    chat2.saveDraft(copy1)
    precondition(afterRestart.drafts.count == 1 && afterRestart.drafts[0].text == draft2.draft)
    print("PASS 同项目双草稿重启恢复，服务分配编号后迁移且互不覆盖")
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    // Keep generated synthetic fixture.
    var db: OpaquePointer?
    precondition(sqlite3_open(dir.appendingPathComponent("state_5.sqlite").path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    func run(_ s: String) { precondition(sqlite3_exec(db, s, nil, nil, nil) == SQLITE_OK) }
    run(
        "CREATE TABLE threads(id TEXT,title TEXT,cwd TEXT,rollout_path TEXT,archived INTEGER,updated_at INTEGER);BEGIN"
    )
    for i in 1...161 { run("INSERT INTO threads VALUES('row\(i)','test','/test','',0,\(i))") }
    let log = dir.appendingPathComponent("record.jsonl")
    run(
        "UPDATE threads SET rollout_path='\(log.path.replacingOccurrences(of:"'",with:"''"))' WHERE id='row157';COMMIT"
    )
    let body = String(repeating: "逐句核对原文。\n", count: 340) + "文末"
    func save(_ answer: String) throws {
        var s = Data()
        for payload in [["type": "task_started"], ["type": "task_complete", "last_agent_message": answer]] {
            s.append(try JSONSerialization.data(withJSONObject: ["type": "event_msg", "payload": payload]))
            s.append(10)
        }
        try s.write(to: log, options: .atomic)
    }
    try save(body)
    let reader = Reader(root: dir.path)
    let one = reader.read(including: ["row1"])
    precondition(one.hasMore && one.rows.count == 81 && one.rows.last?.id == "row1")
    let found = one.rows.first { $0.id == "row157" }!
    precondition(found.reply == body && found.shortened && !found.limited)
    let two = reader.read(limit: 160)
    let three = reader.read(limit: 240)
    precondition(two.hasMore && two.rows.count == 160 && !three.hasMore && three.rows.count == 161)
    try save(String(repeating: "甲", count: 32100))
    let long = reader.read().rows.first { $0.id == "row157" }!
    precondition(long.limited && long.reply.count == 32000)
    print("PASS 161 条历史的分批加载和固定项去重、长文段落、完成事件正文与截断提示")
}
