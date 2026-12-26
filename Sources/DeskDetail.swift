import Cocoa
import SwiftUI

struct DeskDetail: View {
    @ObservedObject var model: Model
    let row: TaskRow
    @Binding var privacy: Bool
    var open: () -> Void
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var editing = false
    @State var expanded = false
    @State var copied = false
    @State var noteText = ""
    var paint: DeskInk { DeskInk(scheme) }
    var tint: Color { paint.tint(model.priority(row)) }
    var prompt: Bool { model.prompted.contains(row.id) }
    var uncertain: Bool { model.uncertain.contains(row.id) }
    var held: Bool { model.held(row) }
    var cta: String {
        if prompt { return model.summaries[row.id]?.title == "等待回答" ? "回答问题" : "查看请求" }
        if uncertain { return "核对发送记录" }
        if row.state == "已中断" { return "返回对话" }
        if model.rawResult(row) { return "打开完整结果" }
        return "进入对话"
    }
    var hint: String {
        if prompt {
            if !privacy, let info = model.summaries[row.id] {
                return (info.count > 1 ? "共 \(info.count) 项 · " : "") + info.line
            }
            return "在内置对话里回答问题或审批，任务才能继续。"
        }
        if uncertain { return "上次发送没有收到回执。核对最新消息后再解锁，草稿不会自动重发。" }
        if held, let h = model.holds[row.id] {
            return "将在 " + h.until.formatted(date: .abbreviated, time: .shortened) + " 回到待办列表。"
        }
        if model.rawInterruption(row) { return "这轮执行已停止。可以回到对话继续，或确认中断并移出待办。" }
        if row.state == "记录不可读" { return "日志暂时不可用。请检查原会话，应用也会自动重试。" }
        return ""
    }
    func later(_ title: String, _ minutes: Int) -> some View {
        Button(title) {
            let now = Date()
            let day = Calendar.current
            let until =
                minutes > 0
                ? now.addingTimeInterval(Double(minutes) * 60)
                : day.date(
                    bySettingHour: 9, minute: 0, second: 0, of: day.date(byAdding: .day, value: 1, to: now)!)!
            model.deferTask(row, to: until)
        }
    }
    var actions: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                Label(cta, systemImage: "arrow.up.right")
            }.buttonStyle(DeskButton(bg: Color(red: 0.14, green: 0.36, blue: 0.87), fg: .white)).keyboardShortcut(
                .return, modifiers: .command
            ).help("⌘ 回车")
            if held {
                Button("现在处理") { model.dropHold(row) }.buttonStyle(DeskButton(bg: paint.select, fg: paint.blue))
            } else if model.holdable(row) {
                Button(model.rawInterruption(row) ? "确认中断" : "标为已读") { model.finishReview(row) }.buttonStyle(
                    DeskButton(bg: paint.wash, fg: paint.ink))
                Menu {
                    later("10 分钟后", 10)
                    later("1 小时后", 60)
                    later("明天 09:00", 0)
                } label: {
                    Label("稍后", systemImage: "clock")
                }.menuStyle(.borderlessButton).fixedSize().help("在收件箱里定时恢复这轮待办")
            } else if !model.requiresDecision(row) && row.state == "本轮结束" && row.completionKey != nil {
                Button("标为未读") { model.markUnread(row) }.buttonStyle(DeskButton(bg: paint.wash, fg: paint.ink))
            }
        }.padding(.top, 3)
    }
    var toolbar: some View {
        HStack(spacing: 17) {
            Label(row.projectTitle, systemImage: "folder").lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            Button {
                model.togglePin(row.id)
            } label: {
                Image(systemName: model.isPinned(row.id) ? "pin.fill" : "pin").foregroundColor(
                    model.isPinned(row.id) ? paint.blue : paint.soft)
            }.help(model.isPinned(row.id) ? "取消固定" : "固定任务")
            Button {
                privacy.toggle()
            } label: {
                Image(systemName: privacy ? "eye.slash" : "eye")
            }.help(privacy ? "显示任务正文" : "隐藏正文、备忘与计划")
            Menu {
                Button("在访达中查看工作目录") { NSWorkspace.shared.open(URL(fileURLWithPath: row.path, isDirectory: true)) }
                    .disabled(privacy || !FileManager.default.fileExists(atPath: row.path))
                Button("复制会话链接") { copy("codex://threads/" + row.id) }
                Button("复制会话编号") { copy(row.id) }
                Divider()
                Button("设置对话打开方式") { AppDelegate.shared.showPersonalization() }
            } label: {
                Image(systemName: "ellipsis.circle")
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("更多操作")
        }.font(.system(size: 14)).buttonStyle(.plain).foregroundColor(paint.soft).frame(height: 55).padding(
            .horizontal, 23)
    }
    func copy(_ s: String) {
        let b = NSPasteboard.general
        b.clearContents()
        b.setString(s, forType: .string)
    }
    var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Label(model.headline(row), systemImage: paint.icon(model.priority(row))).foregroundColor(tint).font(
                    .system(size: 12.5, weight: .semibold))
                if row.updated != .distantPast {
                    Text("·  " + row.updated.formatted(date: .abbreviated, time: .shortened)).font(
                        .system(size: 12)
                    ).foregroundColor(paint.soft)
                }
            }
            Text(row.label).font(.system(size: 23, weight: .bold)).lineSpacing(3).textSelection(.enabled).fixedSize(
                horizontal: false, vertical: true)
            if !hint.isEmpty {
                Text(hint).foregroundColor(paint.soft).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
            actions
        }
    }
    var reply: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(row.hasReply ? "最近回复" : "任务状态").font(.system(size: 15, weight: .semibold))
                Spacer()
                if row.hasReply {
                    Button {
                        copy(row.reply)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(
                            copied ? "已复制" : row.limited ? "复制片段" : "复制",
                            systemImage: copied ? "checkmark" : "doc.on.doc")
                    }.buttonStyle(.plain).font(.system(size: 12)).foregroundColor(paint.soft)
                }
            }
            let content =
                row.hasReply
                ? (expanded ? row.reply : String(row.reply.prefix(1600)))
                : row.state == "本轮结束" ? "已收到完成事件，本地记录中没有回复正文。请打开对话核对。" : row.detail
            Text(content).font(.system(size: 14)).lineSpacing(5).textSelection(.enabled).fixedSize(
                horizontal: false, vertical: true
            ).frame(maxWidth: .infinity, alignment: .leading)
            if row.shortened {
                HStack {
                    Button(expanded ? "收起" : "展开本地记录") { expanded.toggle() }.foregroundColor(paint.blue)
                        .buttonStyle(.plain)
                    if row.limited { Text("此处仅保留前 32,000 字，请进入对话看全文。").font(.caption).foregroundColor(paint.soft) }
                }
            }
        }
    }
    var progress: some View {
        let done = row.steps.filter { $0.1 == "completed" }.count
        return VStack(alignment: .leading, spacing: 12) {
            if !row.steps.isEmpty {
                HStack {
                    Text("执行计划").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Text("\(done) / \(row.steps.count)").monospacedDigit().foregroundColor(paint.soft)
                }
                if row.steps.count > 60 {
                    ProgressView(value: Double(done), total: Double(row.steps.count))
                } else {
                    HStack(spacing: 4) {
                        ForEach(0..<min(row.steps.count, 60), id: \.self) { i in
                            Capsule().fill(
                                row.steps[i].1 == "completed"
                                    ? paint.blue
                                    : row.steps[i].1 == "in_progress" ? paint.blue.opacity(0.45) : paint.rule
                            ).frame(height: 4)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(row.steps.indices, id: \.self) { i in
                        let step = row.steps[i]
                        HStack(alignment: .top, spacing: 10) {
                            Image(
                                systemName: step.1 == "completed"
                                    ? "checkmark.circle.fill"
                                    : step.1 == "in_progress" ? "circle.inset.filled" : "circle"
                            ).frame(width: 16).foregroundColor(
                                step.1 == "completed"
                                    ? paint.green : step.1 == "in_progress" ? paint.blue : paint.soft)
                            Text(step.0).font(
                                .system(size: 13, weight: step.1 == "in_progress" ? .semibold : .regular)
                            ).foregroundColor(step.1 == "in_progress" ? paint.ink : paint.soft).textSelection(
                                .enabled)
                        }
                    }
                }.padding(.top, 4)
            } else if row.state == "运行中" {
                Text("推测阶段 · " + row.progress.stage.title).font(.headline)
                Text(row.progress.reason).foregroundColor(paint.soft).lineSpacing(4)
            }
        }
    }
    var notes: some View {
        let text = model.notes[row.id]
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("我的备忘", systemImage: "note.text").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(text == nil ? "添加备忘" : "编辑") {
                    noteText = text ?? ""
                    editing = true
                }.foregroundColor(paint.blue).buttonStyle(.plain)
            }
            if let value = text {
                Text(value).lineSpacing(4).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("只保存在这台 Mac，不会发送给 Codex。").font(.caption).foregroundColor(paint.soft)
            }
        }.padding(15).background(RoundedRectangle(cornerRadius: 12).fill(paint.wash))
    }
    var body: some View {
        VStack(spacing: 0) {
            toolbar
            paint.rule.frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 21) {
                    summary
                    paint.rule.frame(height: 1)
                    if privacy {
                        Label("已隐藏回复、计划、目录和备忘。标题和项目名仍然可见。", systemImage: "eye.slash").foregroundColor(paint.soft)
                            .lineSpacing(4)
                        Button("显示正文") { privacy = false }
                    } else {
                        reply
                        if !row.steps.isEmpty || (row.state == "运行中" && !prompt && !uncertain) {
                            paint.rule.frame(height: 1)
                            progress
                        }
                        notes
                    }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
            paint.rule.frame(height: 1)
            HStack {
                Text(model.requiresDecision(row) || model.chatDestination == .builtIn ? "内置对话" : "在 Codex 中打开")
                Spacer()
                Text("⌘F  搜索     ⌘↑ ↓  切换     ⌘↩  进入")
            }.font(.system(size: 11)).foregroundColor(paint.soft).padding(.horizontal, 22).frame(height: 38)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: row.token) { _ in
                expanded = false
                copied = false
            }
            .sheet(isPresented: $editing) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("我的备忘").font(.title3.bold())
                    Text(row.label).lineLimit(2)
                    TextEditor(text: $noteText).font(.body).padding(6).frame(height: 146).overlay(
                        RoundedRectangle(cornerRadius: 8).stroke(paint.rule))
                    HStack {
                        Text("只存本机 · \(noteText.count) / 2000").foregroundColor(
                            noteText.count > 2000 ? paint.amber : paint.soft)
                        Spacer()
                        Button("取消") { editing = false }.keyboardShortcut(.cancelAction)
                        Button(
                            noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                && model.notes[row.id] != nil ? "删除备忘" : "保存"
                        ) {
                            model.setNote(row.id, noteText)
                            editing = false
                        }.keyboardShortcut(.defaultAction).disabled(
                            noteText.count > 2000 || noteText == (model.notes[row.id] ?? ""))
                    }
                }.frame(width: 410).padding(24).background(paint.paper)
            }
    }
}
