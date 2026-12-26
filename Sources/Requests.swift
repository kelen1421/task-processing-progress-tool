import Cocoa
import Foundation

struct PromptSummary: Equatable {
    let title: String
    let line: String
    let count: Int
    init(_ prompt: ChatPrompt, count: Int) {
        self.count = count
        if prompt.isQuestion {
            title = "等待回答"
            let first = prompt.questions.first
            if first?["isSecret"] as? Bool == true {
                line = "请在内置对话里查看并填写私密回答。"
            } else {
                let q = first?["question"] as? String ?? ""
                line = q.isEmpty ? "请打开问题，填写回答后继续。" : String(q.prefix(220))
            }
        } else {
            title = prompt.method.contains("fileChange") ? "文件修改待审批" : "命令待审批"
            line = "请在内置对话里检查操作内容，再决定是否允许。"
        }
    }
}
extension Model {
    func syncRequests(_ sessions: [ChatSession]) {
        var pending = [String: PromptSummary]()
        var floating = [TaskRow]()
        for session in sessions {
            guard let id = session.threadID, let prompt = session.prompts.first else { continue }
            pending[id] = PromptSummary(prompt, count: session.prompts.count)
            var row = TaskRow(
                id: id, title: session.title,
                project: session.workspace.isEmpty ? "未分组" : (session.workspace as NSString).lastPathComponent,
                path: session.workspace)
            row.state = "运行中"
            row.updated = deskClock
            row.detail = "任务已在内置对话中等待处理。"
            floating.append(row)
        }
        if summaries != pending { summaries = pending }
        switchPromptSet(Set(pending.keys))
        liveRequests = floating
        let new = missingRequests(from: rows)
        if !new.isEmpty { rows.append(contentsOf: new) }
    }
    func missingRequests(from list: [TaskRow]) -> [TaskRow] {
        let saved = Set(list.map(\.id))
        return liveRequests.filter { !saved.contains($0.id) }
    }
    var actionCount: Int { rows.filter { reason($0) != nil }.count }
    var resultCount: Int { rows.filter { matches($0, .result) }.count }
}
extension AppDelegate {
    func refreshTray() {
        let n = model.actionCount
        let done = model.resultCount
        item?.button?.title = n > 0 ? " \(n)" : ""
        item?.button?.toolTip = "任务收件箱   \(n) 项需要处理 · \(done) 份待看结果"
        item?.button?.image = NSImage(
            systemSymbolName: n > 0 ? "tray.and.arrow.down.fill" : done > 0 ? "tray.full" : "tray",
            accessibilityDescription: "任务收件箱")
        item?.menu?.items.first?.title = n + done == 0 ? "任务收件箱" : "任务收件箱   ·   待处理 \(n)   待看 \(done)"
    }
    func editMenu() {
        let bar = NSMenu()
        let app = NSMenu()
        let root = NSMenuItem()
        bar.addItem(root)
        root.submenu = app
        app.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: "退出任务收件箱", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let group = NSMenuItem()
        bar.addItem(group)
        let edit = NSMenu(title: "编辑")
        group.submenu = edit
        for (label, selector, key) in [
            ("撤销", "undo:", "z"), ("重做", "redo:", "Z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
            ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: label, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }
}
