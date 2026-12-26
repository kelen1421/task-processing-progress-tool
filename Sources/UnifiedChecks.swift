import Foundation
import CoreGraphics
import SQLite3

func runUnifiedChecks() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("unified-candidate-fixture-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    let dbURL=root.appendingPathComponent("state_5.sqlite")
    var db:OpaquePointer?
    precondition(sqlite3_open(dbURL.path,&db)==SQLITE_OK)
    defer{sqlite3_close(db)}
    func sql(_ s:String){precondition(sqlite3_exec(db,s,nil,nil,nil)==SQLITE_OK,s)}
    sql("CREATE TABLE threads(id TEXT,title TEXT,cwd TEXT,rollout_path TEXT,archived INTEGER,updated_at INTEGER)")
    sql("CREATE TABLE thread_read_receipts(thread_id TEXT,first_unread_turn TEXT,last_published_turn TEXT,revision TEXT)")
    let log=root.appendingPathComponent("events.jsonl")
    let iso=ISO8601DateFormatter();let now=Date();let stamp=iso.string(from:now)
    func event(_ type:String,_ turn:String,_ timestamp:String)->String{
        "{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"\(type)\",\"turn_id\":\"\(turn)\"}}\n"
    }
    try (event("task_started","turn-A",stamp)+event("task_complete","turn-A",stamp)).write(to:log,atomically:true,encoding:.utf8)
    sql("INSERT INTO threads VALUES('fixture','fixture','/synthetic','\(log.path)',0,1)")
    sql("INSERT INTO thread_read_receipts VALUES('fixture',NULL,'turn-A','r1')")
    let rd=Reader(root:root.path)
    let suite="org.taskprogress.tests.synthetic."+UUID().uuidString
    let prefs=UserDefaults(suiteName:suite)!
    let model=Model(reader:rd,preferences:prefs,now:now.addingTimeInterval(-60))
    func row()->TaskRow{let s=rd.read();precondition(s.error==nil&&s.rows.count==1);return s.rows[0]}
    var a=row()
    precondition(a.completionTurnID=="turn-A" && a.nativeReadReceipt?.firstUnreadTurn==nil)
    precondition(model.hasViewedCompletion(a) && !model.isPendingCompletion(a))
    sql("UPDATE thread_read_receipts SET first_unread_turn='turn-A',revision='r2'")
    a=row();precondition(a.nativeReadReceipt?.revision=="r2" && model.isPendingCompletion(a),"receipt refresh even cached rollout")
    precondition(model.openTaskChat(a,verifiedViewed:false,using:{true}) && model.isPendingCompletion(a),"URL acceptance cannot consume unread")
    precondition(!model.openTaskChat(a,verifiedViewed:true,using:{false}) && model.isPendingCompletion(a))
    model.acknowledge(model.card(for:a));precondition(!model.isPendingCompletion(a),"explicit acknowledgment exact revision")
    let relaunched=Model(reader:rd,preferences:prefs,now:now)
    precondition(!relaunched.isPendingCompletion(a),"exact local revision persisted")
    sql("UPDATE thread_read_receipts SET first_unread_turn='turn-A',revision='r3'")
    a=row();precondition(relaunched.isPendingCompletion(a),"new native unread revision cannot be cleared by old local ack")
    sql("UPDATE thread_read_receipts SET first_unread_turn=NULL,revision='r4'")
    a=row();precondition(!relaunched.isPendingCompletion(a),"fresh native read same turn")
    relaunched.markUnread(a);precondition(relaunched.isPendingCompletion(a),"manual followup wins")
    relaunched.acknowledge(relaunched.card(for:a));precondition(!relaunched.isPendingCompletion(a))
    let next=iso.string(from:now.addingTimeInterval(10))
    let f=try FileHandle(forWritingTo:log);try f.seekToEnd();try f.write(contentsOf:Data((event("task_started","turn-B",next)+event("task_complete","turn-B",next)).utf8));try f.close()
    var b=row();precondition(b.completionTurnID=="turn-B" && relaunched.isPendingCompletion(b),"new turn cannot inherit old native receipt")
    sql("UPDATE thread_read_receipts SET first_unread_turn=NULL,last_published_turn='turn-B',revision='r5'")
    b=row();precondition(!relaunched.isPendingCompletion(b),"matching next native receipt")
    // 1.9.11 uniquely observed selfcheck: interrupted viewing exact; failure
    // preserves marker; a new aborted turn surfaces.
    var interrupted=TaskRow(id:"abort",title:"fixture",project:"fake",path:root.path,state:"已中断")
    interrupted.abortStamp="abort1";interrupted.abortTime=now.addingTimeInterval(3)
    precondition(relaunched.recentlyInterrupted(interrupted))
    precondition(!relaunched.openTaskChat(interrupted,using:{false}) && relaunched.recentlyInterrupted(interrupted))
    precondition(relaunched.openTaskChat(interrupted,verifiedViewed:false,using:{true}) && relaunched.recentlyInterrupted(interrupted))
    precondition(relaunched.openTaskChat(interrupted,verifiedViewed:true,using:{true}))
    let last=Model(reader:rd,preferences:prefs,now:now)
    precondition(!last.recentlyInterrupted(interrupted))
    interrupted.abortStamp="abort2";precondition(last.recentlyInterrupted(interrupted))
    last.togglePin(b.id);precondition(Model(reader:rd,preferences:prefs).isPinned(b.id))
    last.unifiedSurface = .inbox;precondition(Model(reader:rd,preferences:prefs).unifiedSurface == .inbox)
    // Single shared controller transition phases (no AppKit launch).
    let card=LiquidPose.canonical(CGRect(x:10,y:10,width:336,height:404),radius:14,expanded:true)
    let orb=LiquidPose.canonical(CGRect(x:282,y:350,width:64,height:64),radius:32,expanded:false)
    var count=0
    for (start,target,opening) in [(card,orb,false),(orb,card,true)]{
        let p=LiquidMotion(from:start,to:target,opening:opening,reduceMotion:false)
        precondition(abs(p.duration-0.330)<0.000001)
        for ms in 0...330 {
            let r=p.sample(Double(ms)/1000)
            if r.phase=="shape"{precondition(r.cardAlpha==0 && r.orbAlpha==0)}
            if r.phase=="hide"{precondition(r.rect==start.rect)}
            if r.phase=="reveal"{precondition(r.rect==target.rect)}
            precondition(r.points.count==96)
            count+=1
        }
    }
    let report:[String:Any]=["status":"pass","native_receipt":"same-turn/null/revision checks, cached-rollout refresh, URL acceptance conservative, manual read, new completion persists",
        "interruption":"viewed interruption persists, reopen failure preserves it, new interruption surfaces",
        "synthetic_transition_samples":count,"task_pins":"persisted","tab":"persisted","fixture_only":true,"fixture_path":root.path,"candidate_preferences_suite":suite,"gui_started":false]
    print(String(data:try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]),encoding:.utf8)!)
}
