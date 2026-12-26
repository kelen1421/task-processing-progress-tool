import Cocoa
import SwiftUI

struct InboxDraft: Identifiable {
    let id: String
    let text: String
    let workspace: String
    let edited: Double
    var isNew: Bool { id.hasPrefix("draft:") || id.hasPrefix("compose:") }
}
extension Model {
    var drafts: [InboxDraft] {
        let map = preferences.dictionary(forKey: "chatDrafts") as? [String: String] ?? [:]
        let folders = preferences.dictionary(forKey: "draftFolders") as? [String: String] ?? [:]
        let stamps = preferences.dictionary(forKey: "draftTimes") as? [String: Double] ?? [:]
        return map.map { key, text in
            let old = key.hasPrefix("draft:") ? String(key.dropFirst(6)) : ""
            return InboxDraft(id: key, text: text, workspace: folders[key] ?? old, edited: stamps[key] ?? 0)
        }.sorted { $0.edited == $1.edited ? $0.id < $1.id : $0.edited > $1.edited }
    }
    func storeDraft(_ session: ChatSession) {
        var map = preferences.dictionary(forKey: "chatDrafts") as? [String: String] ?? [:]
        var folders = preferences.dictionary(forKey: "draftFolders") as? [String: String] ?? [:]
        var stamps = preferences.dictionary(forKey: "draftTimes") as? [String: Double] ?? [:]
        let id = session.threadID ?? session.initialDraftKey
        if id != session.initialDraftKey {
            map[session.initialDraftKey] = nil
            folders[session.initialDraftKey] = nil
            stamps[session.initialDraftKey] = nil
        }
        let value = session.draft.isEmpty ? nil : session.draft
        if map[id] != value { stamps[id] = value == nil ? nil : Date().timeIntervalSince1970 }
        folders[id] = value == nil ? nil : session.workspace
        map[id] = value
        preferences.set(map, forKey: "chatDrafts")
        preferences.set(folders, forKey: "draftFolders")
        preferences.set(stamps, forKey: "draftTimes")
        let keys = Set(map.keys)
        if keys != draftIDs { draftIDs = keys }
    }
}
extension ChatService {
    func restoreDraft(_ draft: InboxDraft) -> ChatSession? {
        guard let current = model.drafts.first(where: { $0.id == draft.id }) else { return nil }
        if let live = sessions[current.id], live.threadID == nil || live.threadID == current.id { return live }
        if !current.isNew {
            let row =
                model.rows.first { $0.id == current.id }
                ?? TaskRow(id: current.id, title: "继续原会话", project: "", path: current.workspace)
            return session(for: row)
        }
        let new = ChatSession(
            id: UUID().uuidString, threadID: nil, title: "未发送草稿", workspace: current.workspace, draft: current.text,
            draftKey: current.id)
        sessions[current.id] = new
        return new
    }
}
struct DraftShelf: View {
    @ObservedObject var model: Model
    let privacy: Bool
    let close: () -> Void
    let resume: (InboxDraft) -> Void
    @Environment(\.colorScheme) var scheme
    var paint: DeskInk { DeskInk(scheme) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("未发送草稿").font(.title2.bold())
                Spacer()
                Button("关闭", action: close).keyboardShortcut(.cancelAction)
            }
            Text("继续编辑会回到对应窗口，发送前可以再次核对。").foregroundColor(paint.soft)
            if model.draftIDs.isEmpty {
                Text("填写新任务并打开内置对话后，未发送的内容会自动保存在本机。").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 9) {
                        ForEach(model.drafts) { draft in
                            let row = model.rows.first { $0.id == draft.id }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Image(systemName: draft.isNew ? "square.and.pencil" : "bubble.left")
                                    Text(draft.isNew ? "新任务" : row?.label ?? "原会话").font(.headline).lineLimit(1)
                                    Spacer()
                                    if model.uncertain.contains(draft.id) {
                                        Text("发送待核对").foregroundColor(paint.amber)
                                    }
                                    Button("继续编辑") { resume(draft) }
                                }
                                Text(privacy ? "草稿正文已隐藏" : draft.text).lineLimit(3).lineSpacing(3)
                                HStack {
                                    if !privacy {
                                        Text(
                                            row?.projectTitle
                                                ?? (draft.workspace.isEmpty
                                                    ? "无项目" : (draft.workspace as NSString).lastPathComponent)
                                        ).lineLimit(1)
                                    }
                                    Spacer()
                                    if draft.edited > 0 {
                                        Text(
                                            Date(timeIntervalSince1970: draft.edited).formatted(
                                                date: .abbreviated, time: .shortened))
                                    }
                                }.font(.caption).foregroundColor(paint.soft)
                            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
                                RoundedRectangle(cornerRadius: 12).fill(paint.wash))
                        }
                    }
                }
            }
        }.padding(22).frame(width: 540, height: 430).background(paint.paper).foregroundColor(paint.ink)
    }
}
