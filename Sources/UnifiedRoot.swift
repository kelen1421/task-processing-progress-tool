import Cocoa
import SwiftUI

enum UnifiedSurface: String, CaseIterable { case workbench, inbox }

enum CompactQueue: String, CaseIterable { case attention, active, result, action, all, later, pinned, noted
    var title:String { switch self {
    case .attention:return "当前"
    case .active:return "进行中"
    case .result:return "待看"
    case .action:return "待处理"
    case .all:return "全部历史"
    case .later:return "稍后"
    case .pinned:return "已置顶"
    case .noted:return "有备忘"
    }}
}
extension Model {
    func compactRows(_ queue:CompactQueue,query:String="")->[TaskRow]{
        var seen=Set<String>()
        return rows.filter{r in
            guard seen.insert(r.id).inserted else{return false}
            guard selected=="全部项目" || r.projectKey==selected else{return false}
            if !query.isEmpty && !("\(r.label) \(r.projectTitle)".localizedCaseInsensitiveContains(query)){return false}
            switch queue {
            case .attention:return !held(r) && (reason(r) != nil || isPendingCompletion(r) || r.state=="运行中" || isPinned(r.id))
            case .active:return matches(r,.active)
            case .result:return matches(r,.result)
            case .action:return matches(r,.action)
            case .all:return true
            case .later:return held(r)
            case .pinned:return isPinned(r.id)
            case .noted:return notes[r.id] != nil
            }
        }.sorted(by:firstInQueue)
    }
}
struct UnifiedRoot: View {
    @ObservedObject var model:Model
    private var queue:CompactQueue {model.compactQueue}
    @State private var search=""
    @State private var searchOpen=false
    @State private var draftsOpen=false
    private var detailOpen:Binding<Bool>{Binding(get:{model.compactDetailID != nil},set:{if !$0 {model.compactDetailID=nil}})}
    @State private var failure=false
    private var list:[TaskRow]{model.compactRows(queue,query:search)}
    private func showDetail(_ id:String){
        model.compactDetailID=id
    }
    private func locate(){
        if let id=model.revealDesk{showDetail(id);model.revealDesk=nil}
    }
    private func choose(_ q:CompactQueue){model.compactQueue=q;search="";model.visiblePage=0}
    private func filter(_ q:CompactQueue)->some View {
        Button{choose(q)}label:{
            VStack(spacing:2){Text("\(model.compactRows(q).count)").font(.system(size:13,weight:.semibold)).monospacedDigit()
                Text(q.title).font(.system(size:9))}
            .frame(maxWidth:.infinity).padding(.vertical,4)
            .background(queue==q ? model.settings.progress.color.opacity(0.16):Color.clear)
            .clipShape(RoundedRectangle(cornerRadius:7))
        }.buttonStyle(.plain)
        .accessibilityLabel("\(q.title)，\(model.compactRows(q).count)")
    }
    private var controls:some View {
        HStack(spacing:8){
            HStack{Text("AI 工作台").font(.system(size:12,weight:.semibold));Spacer(minLength:0)}
                .frame(height:24).modifier(PanelMoveHandle())
            Button{AppDelegate.shared.showTaskChooser()}label:{Image(systemName:"plus").frame(width:18,height:22)}.buttonStyle(.plain).help("新建 / 进入任务")
            Menu{
                ForEach([CompactQueue.all,.later,.pinned,.noted],id:\.self){q in Button(q.title){choose(q)}}
                Button("未发送草稿"){draftsOpen=true}
                Button("搜索"){searchOpen.toggle();if !searchOpen{search=""}}
                Divider()
                Button("个性化设置"){AppDelegate.shared.showPersonalization()}
                Button("使用指引"){AppDelegate.shared.showGuide()}
            }label:{Image(systemName:"ellipsis.circle").frame(width:20,height:22)}
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("更多")
            CompactCollapseButton(enabled:!model.collapsed){AppDelegate.shared.setOrbMode(true)}
                .frame(width:CompactCollapseButton.width,height:CompactCollapseButton.height)
        }.frame(height:36)
    }
    private func task(_ r:TaskRow)->some View{
        HStack(spacing:4){
            ProjectCard(model:model,project:model.card(for:r),height:46,
                        onDoubleClick:{AppDelegate.shared.minimizeChatWindow(taskID:r.id)},compactList:true)
            Button{showDetail(r.id)}label:{Image(systemName:"ellipsis").font(.system(size:13,weight:.semibold))
                .frame(width:22,height:34).contentShape(Rectangle())}
                .buttonStyle(.plain).help("任务详情与操作").accessibilityLabel("\(r.label) 详情")
        }.id(r.id)
    }
    var body:some View{
        if model.collapsed{
            TaskOrb(model:model).preferredColorScheme(model.settings.scheme)
        }else{
            VStack(spacing:5){
                controls
                HStack(spacing:2){filter(.attention);filter(.active);filter(.result);filter(.action)}
                HStack(spacing:5){
                    Picker("项目",selection:$model.selected){
                        Text("全部项目").tag("全部项目")
                        ForEach(model.projects){p in Text(p.name).tag(p.id)}
                    }.labelsHidden().controlSize(.small)
                    if ![CompactQueue.attention,.active,.result,.action].contains(queue){
                        Button(queue.title+" ×"){choose(.attention)}.font(.system(size:10)).buttonStyle(.plain)
                    }
                    Spacer(minLength:0)
                }
                if searchOpen{TextField("搜索任务标题 / 项目",text:$search).textFieldStyle(.roundedBorder).font(.system(size:11))}
                if let error=model.error{Text(error).font(.caption2).foregroundColor(.orange).lineLimit(1)}
                ScrollView{
                    LazyVStack(spacing:4){
                        ForEach(list){r in task(r)}
                        if list.isEmpty{
                            VStack(spacing:5){Image(systemName:model.hasSnapshot ? "checkmark.circle":"tray").font(.system(size:19))
                                Text(model.hasSnapshot ? "没有匹配任务":"正在读取任务…").font(.system(size:11))}
                                .foregroundColor(.secondary).frame(maxWidth:.infinity,minHeight:70)
                        }
                        if model.hasMore && queue == .all {
                            Button("加载更多"){model.limit+=80;model.refresh()}.font(.caption)
                        }
                    }.padding(1)
                }
                HStack{
                    Text("本机 · Codex").font(.system(size:10)).foregroundColor(.secondary)
                    Spacer(minLength:1)
                    if let undo=model.reversal{Text(undo.message).font(.system(size:9)).lineLimit(1);Button("撤销"){model.undoTriage()}.font(.caption).buttonStyle(.plain)}
                    else {Button{model.refresh()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).help("刷新任务")}
                }.frame(height:20).padding(.horizontal,5)
            }.padding(10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                .background(model.settings.floatingBackground).preferredColorScheme(model.settings.scheme)
                .overlay(alignment:.bottom){HStack{PanelResizeHandle(leading:true);Spacer();PanelResizeHandle()}.padding(2)}
                .popover(isPresented:detailOpen,arrowEdge:.leading){
                    if let id=model.compactDetailID,let r=model.rows.first(where:{$0.id==id}){
                        VStack(spacing:0){
                        HStack {Spacer(); Button("关闭"){model.compactDetailID=nil}.buttonStyle(.plain)}.padding(8)
                        DeskDetail(model:model,row:r,privacy:$model.unifiedDeskPrivate,open:{
                            if let u=URL(string:"codex://threads/"+id),AppDelegate.shared.openTaskChatURL(u){model.compactDetailID=nil}else{failure=true}
                        })
                        }.frame(width:410,height:460).id(id)
                            .alert("无法进入任务",isPresented:$failure){Button("确定",role:.cancel){}}
                    }else{Text("任务已变化，请刷新后查看").padding()}
                }
                .popover(isPresented:$draftsOpen,arrowEdge:.leading){
                    DraftShelf(model:model,privacy:model.unifiedDeskPrivate,close:{draftsOpen=false}){draft in
                        draftsOpen=false;DispatchQueue.main.async{AppDelegate.shared.chatController.restore(draft)}
                    }
                }
                .onAppear{locate()}
                .onChange(of:model.revealDesk){_ in locate()}
                .onChange(of:model.unifiedSurface){s in
                    if s == .inbox{choose(.attention)}
                }
        }
    }
}
