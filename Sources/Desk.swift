import Cocoa
import SwiftUI

// Compact task detail palette.
struct DeskInk {
    let dark: Bool
    init(_ scheme: ColorScheme) { dark = scheme == .dark }
    func color(_ day: UInt32, _ night: UInt32) -> Color { RGBColor(hex: dark ? night : day).color }
    var paper: Color { color(0xffffff, 0x191c23) }
    var rail: Color { color(0xf2f4f8, 0x11151b) }
    var wash: Color { color(0xf6f8fb, 0x222731) }
    var ink: Color { color(0x181c23, 0xf1f4fb) }
    var soft: Color { color(0x606978, 0xabb4c2) }
    var rule: Color { color(0xe3e7ee, 0x303743) }
    var blue: Color { color(0x245ddf, 0x94b7ff) }
    var select: Color { color(0xeaf0ff, 0x243657) }
    var amber: Color { color(0xb1490d, 0xffaf69) }
    var green: Color { color(0x126450, 0x6ee0b6) }
    var violet: Color { color(0x7151ad, 0xc7b0ff) }
    func tint(_ phase: Int) -> Color {
        switch phase {
        case 0...2: return amber
        case 3: return green
        case 4: return blue
        case 6: return violet
        default: return soft
        }
    }
    func icon(_ phase: Int) -> String {
        [
            "bubble.left.and.exclamationmark.bubble.right", "paperplane", "pause.circle", "checkmark.circle.fill",
            "waveform", "pin", "clock", "checkmark.circle",
        ][phase]
    }
}
struct DeskMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(
                LinearGradient(
                    colors: [Color(red: 0.26, green: 0.51, blue: 1), Color(red: 0.1, green: 0.28, blue: 0.79)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            ForEach(0..<3) { i in
                Capsule().fill(.white.opacity(i == 1 ? 0.65 : 1)).frame(
                    width: i == 1 ? 4 : 3, height: CGFloat([10, 18, 13][i])
                ).offset(x: CGFloat(i - 1) * 5).rotationEffect(.degrees(26))
            }
        }.frame(width: 30, height: 30)
    }
}
struct DeskButton: ButtonStyle {
    var bg: Color
    var fg: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium)).foregroundColor(fg)
            .padding(.horizontal, 13).frame(height: 33)
            .background(RoundedRectangle(cornerRadius: 9).fill(bg))
            .opacity(configuration.isPressed ? 0.67 : 1).contentShape(Rectangle())
    }
}
struct WorkDesk: View {
    @ObservedObject var model: Model
    @State var filter = DeskFilter()
    var restoresUnifiedFilter = false
    @State private var failure = ""
    @State private var draftsOpen = false
    private var privacy:Bool {model.unifiedDeskPrivate}
    @FocusState private var searching: Bool
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private var paint: DeskInk { DeskInk(scheme) }
    @State private var hovering: String?
    private func locate() {
        guard let id = model.revealDesk else { return }
        filter = DeskFilter(selection: id)
        model.revealDesk = nil
    }
    private func open(_ row: TaskRow) {
        failure = ""
        guard let url = URL(string: "codex://threads/" + row.id), AppDelegate.shared.openTaskChatURL(url) else {
            failure = "无法进入对话，任务仍留在列表中。请检查 Codex 安装与打开方式。"
            return
        }
    }
    private func modeButton(_ mode: DeskMode, _ n: Int) -> some View {
        let on = filter.mode == mode
        return Button {
            filter.mode = mode
            filter.selection = nil
            searching = false
        } label: {
            HStack(spacing: 10) {
                Image(systemName: mode.symbol).frame(width: 17)
                    .foregroundColor(on ? paint.blue : mode == .action && n > 0 ? paint.amber : paint.soft)
                Text(mode.title).font(.system(size: 13, weight: on ? .semibold : .regular))
                Spacer()
                Text("\(n)").monospacedDigit().font(.system(size: 12, weight: .medium)).foregroundColor(
                    on ? paint.blue : paint.soft)
            }.frame(height: 33).padding(.horizontal, 10).contentShape(Rectangle())
                .foregroundColor(on ? paint.blue : paint.ink)
                .background(
                    RoundedRectangle(cornerRadius: 8).fill(
                        on ? paint.blue.opacity(0.105) : hovering == mode.id ? paint.rule : .clear))
        }.buttonStyle(.plain).onHover { hovering = $0 ? mode.id : nil }
    }
    func projectButton(_ id: String, _ name: String, _ n: Int) -> some View {
        let on = filter.project == id
        return Button {
            filter.project = id
            filter.selection = nil
        } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "folder.fill" : "folder").font(.system(size: 13)).frame(width: 17)
                Text(name).font(.system(size: 12, weight: on ? .semibold : .regular)).lineLimit(1).truncationMode(
                    .middle)
                Spacer(minLength: 2)
                Text("\(n)").monospacedDigit().font(.caption)
            }.foregroundColor(on ? paint.blue : paint.soft).padding(.horizontal, 10).frame(height: 29).contentShape(
                Rectangle())
        }.buttonStyle(.plain).help(name)
    }
    func rail(_ s: DeskSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                DeskMark()
                Text("任务收件箱").font(.system(size: 16, weight: .bold))
            }
            .padding(.leading, 8).frame(height: 60)
            Button {
                AppDelegate.shared.showTaskChooser()
            } label: {
                Label("新建任务", systemImage: "plus").frame(maxWidth: .infinity)
            }.buttonStyle(DeskButton(bg: Color(red: 0.14, green: 0.36, blue: 0.87), fg: .white)).keyboardShortcut(
                "n"
            )
            .padding(.bottom, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(DeskMode.allCases) { mode in modeButton(mode, s.counts[mode] ?? 0) }
                    Button {
                        draftsOpen = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "square.and.pencil").frame(width: 17).foregroundColor(paint.soft)
                            Text("未发送草稿").font(.system(size: 13))
                            Spacer()
                            Text("\(model.draftIDs.count)").font(.system(size: 12, weight: .medium))
                                .monospacedDigit().foregroundColor(paint.soft)
                        }.frame(height: 33).padding(.horizontal, 10).contentShape(Rectangle())
                    }.buttonStyle(.plain).keyboardShortcut("d", modifiers: [.command, .shift])
                    paint.rule.frame(height: 1).padding(.vertical, 11)
                    Text("按项目筛选").font(.caption).foregroundColor(paint.soft).padding(.leading, 10).padding(
                        .bottom, 3)
                    projectButton("", "全部项目", s.projectCounts.values.reduce(0, +))
                    ForEach(s.groups) { g in projectButton(g.id, g.name, s.projectCounts[g.id] ?? 0) }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                Button {
                    AppDelegate.shared.showPersonalization()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }.help("个性化设置")
                Button {
                    AppDelegate.shared.showGuide()
                } label: {
                    Image(systemName: "questionmark.circle")
                }.help("使用指引")
                Spacer()
                Button {
                    AppDelegate.shared.toggle()
                } label: {
                    Image(systemName: "macwindow.on.rectangle")
                }.help("显示或隐藏悬浮工作台")
            }.font(.system(size: 15)).buttonStyle(.plain).foregroundColor(paint.soft).padding(.horizontal, 10)
                .frame(height: 50)
        }.padding(.horizontal, 13).frame(width: 186).background(paint.rail)
    }
    func clock(_ date: Date) -> String {
        guard date != .distantPast else { return "" }
        if Calendar.current.isDateInToday(date) {
            return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        }
        if Calendar.current.isDateInYesterday(date) { return "昨天" }
        return "\(Calendar.current.component(.month,from:date))/\(Calendar.current.component(.day,from:date))"
    }
    func cell(_ r: TaskRow, chosen: Bool) -> some View {
        let kind = model.priority(r)
        let tone = paint.tint(kind)
        let badge = model.held(r) ? model.holds[r.id].map { "稍后 · " + clock($0.until) } ?? "稍后" : model.headline(r)
        return Button {
            filter.selection = r.id
            searching = false
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: paint.icon(kind)).font(.system(size: 12))
                    Text(badge).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 2)
                    if model.notes[r.id] != nil { Image(systemName: "note.text").foregroundColor(paint.soft) }
                    if model.isPinned(r.id) {
                        Image(systemName: "pin.fill").font(.caption2).foregroundColor(paint.soft)
                    }
                    Text(clock(r.updated)).font(.system(size: 11)).monospacedDigit().foregroundColor(paint.soft)
                }.foregroundColor(tone)
                Text(r.label).font(.system(size: 14, weight: .semibold)).foregroundColor(paint.ink).lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack {
                    Text(r.projectTitle).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if r.state == "运行中" && !r.steps.isEmpty {
                        let n = r.steps.filter { $0.1 == "completed" }.count
                        Capsule().fill(paint.soft.opacity(0.17)).frame(width: 50, height: 4)
                            .overlay(alignment: .leading) {
                                Capsule().fill(tone).frame(
                                    width: 50 * CGFloat(n) / CGFloat(r.steps.count), height: 4)
                            }
                        Text("\(n)/\(r.steps.count)").monospacedDigit()
                    }
                }.font(.system(size: 11.5)).foregroundColor(paint.soft)
            }.padding(.horizontal, 13).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 11).fill(
                        chosen ? paint.select : hovering == "item:" + r.id ? paint.wash : .clear)
                )
                .overlay(alignment: .leading) {
                    if chosen { Capsule().fill(paint.blue).frame(width: 3, height: 28) }
                }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(r.label).onHover { hovering = $0 ? "item:" + r.id : nil }
            .contextMenu {
                Button("进入对话") { open(r) }
                Button(model.isPinned(r.id) ? "取消固定" : "固定任务") { model.togglePin(r.id) }
                if model.holdable(r) {
                    if model.held(r) {
                        Button("现在处理") { model.dropHold(r) }
                    } else {
                        Button("一小时后提醒") { model.deferTask(r, to: Date().addingTimeInterval(3600)) }
                    }
                    Button(model.rawInterruption(r) ? "确认中断" : "标为已读") { model.finishReview(r) }
                }
            }
    }
    func queue(_ s: DeskSnapshot) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(filter.mode.title).font(.system(size: 18, weight: .bold))
                Text("\(s.list.count)").font(.system(size: 13, weight: .medium)).foregroundColor(paint.soft)
                Spacer()
                Button {
                    model.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }.buttonStyle(.plain).help("刷新 ⌘R").keyboardShortcut("r")
            }.frame(height: 55).padding(.horizontal, 18)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                TextField(privacy ? "搜索标题、项目" : "搜索任务、项目、计划或备忘", text: $filter.query).textFieldStyle(.plain).font(
                    .system(size: 12.5)
                ).focused($searching)
                if !filter.query.isEmpty {
                    Button {
                        filter.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 10).frame(height: 32).background(
                RoundedRectangle(cornerRadius: 9).fill(paint.wash)
            )
            .foregroundColor(paint.soft).padding(.horizontal, 12).padding(.bottom, 10)
            if !filter.project.isEmpty {
                HStack {
                    Image(systemName: "folder.fill")
                    Text(s.groups.first { $0.id == filter.project }?.name ?? "原项目已移除").lineLimit(1)
                    Spacer()
                    Button {
                        filter.project = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain).help("清除项目筛选")
                }.font(.caption).foregroundColor(paint.blue).padding(.horizontal, 18).padding(.bottom, 10)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(s.list) { r in cell(r, chosen: s.focus?.id == r.id).id(r.id) }
                        if model.hasMore && model.limit < 800 {
                            Button(model.refreshing ? "读取中…" : "再载入 80 条历史任务") {
                                model.limit += 80
                                model.refresh()
                            }.buttonStyle(.plain).foregroundColor(paint.blue).padding(.vertical, 11).disabled(
                                model.refreshing)
                        }
                    }.padding(.horizontal, 9).padding(.bottom, 12)
                }
                .onChange(of: s.focus?.id) { id in if let id = id { proxy.scrollTo(id) } }
                .onChange(of: filter.selection) { id in if let id = id { proxy.scrollTo(id) } }
                .onChange(of: s.list.map(\.id)) { _ in if let id = s.focus?.id { proxy.scrollTo(id) } }
            }
            paint.rule.frame(height: 1)
            HStack(spacing: 7) {
                Circle().fill(model.error != nil ? paint.amber : !model.hasSnapshot ? paint.soft : paint.green)
                    .frame(width: 6, height: 6)
                Text(model.error != nil ? "读取异常" : !model.hasSnapshot ? "正在读取会话…" : "更新于 " + clock(model.refreshed))
                Spacer()
                Text("本机 · \(model.rows.count) 条")
            }.foregroundColor(paint.soft).font(.caption).frame(height: 38).padding(.horizontal, 16)
        }.background(paint.paper)
    }
    func keyboard(_ s: DeskSnapshot) -> some View {
        HStack(spacing: 0) {
            Button("查找") { searching = true }.keyboardShortcut("f")
            Button("下一项") { filter.move(1, in: s.list) }.keyboardShortcut(.downArrow, modifiers: .command)
            Button("上一项") { filter.move(-1, in: s.list) }.keyboardShortcut(.upArrow, modifiers: .command)
        }.frame(width: 0, height: 0).clipped().opacity(0).accessibilityHidden(true)
    }
    var body: some View {
        let s = DeskSnapshot(model, filter, privateMode: privacy)
        VStack(spacing: 0) {
            if let e = model.error {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                    Text(e + (model.hasSnapshot ? " 下方为上次成功读取的任务。" : ""))
                    Spacer()
                    Button("重试") { model.refresh() }
                }.padding(10).background(paint.amber.opacity(0.13))
            }
            GeometryReader { box in
                HStack(spacing: 0) {
                    rail(s)
                    paint.rule.frame(width: 1)
                    queue(s).frame(width: max(260, min(345, box.size.width * 0.284)))
                    paint.rule.frame(width: 1)
                    VStack(spacing: 0) {
                        if let r = s.focus {
                            DeskDetail(model: model, row: r, privacy: $model.unifiedDeskPrivate, open: { open(r) }).id(r.id)
                        } else {
                            Spacer()
                            Image(systemName: model.error == nil ? "tray" : "externaldrive.badge.exclamationmark")
                                .font(.system(size: 32)).foregroundColor(paint.soft)
                            Text(
                                !model.hasSnapshot && model.error == nil
                                    ? "正在读取会话…"
                                    : !filter.query.isEmpty
                                        ? "没有匹配的任务" : filter.mode == .action ? "需要处理的任务已清空" : "这里暂时没有任务"
                            ).font(.headline).padding(12)
                            if filter != DeskFilter() {
                                Button("清除筛选，查看全部") { filter = DeskFilter() }
                            } else if model.hasSnapshot {
                                Button("新建任务") { AppDelegate.shared.showTaskChooser() }
                            }
                            Spacer()
                        }
                        if !failure.isEmpty { Text(failure).foregroundColor(paint.amber).padding() }
                        if let step = model.reversal {
                            HStack {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(paint.green)
                                Text(step.message)
                                Spacer()
                                Button("撤销") { model.undoTriage() }.foregroundColor(paint.blue).buttonStyle(.plain)
                            }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 22).padding(
                                .vertical, 10
                            ).background(paint.wash)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }.frame(minWidth: 900, minHeight: 526).background(paint.paper).foregroundColor(paint.ink)
            .background(keyboard(s))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: filter.mode)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.reversal?.id)
            .sheet(isPresented: $draftsOpen) {
                DraftShelf(model: model, privacy: privacy, close: { draftsOpen = false }) { draft in
                    draftsOpen = false
                    DispatchQueue.main.async { AppDelegate.shared.chatController.restore(draft) }
                }
            }
            .onAppear {
                if restoresUnifiedFilter,let saved=model.unifiedDeskFilter {filter=saved}
                locate()
                if filter.selection == nil { filter.align(s.list) }
            }
            .onChange(of: filter) { updated in if restoresUnifiedFilter {model.unifiedDeskFilter=updated} }
            .onChange(of: model.revealDesk) { _ in locate() }
            .onChange(of: s.list.map(\.id)) { _ in filter.align(s.list) }
            .onChange(of: s.focus?.id) { _ in failure = "" }
    }
}
extension AppDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWorkDesk()
        return true
    }
}
