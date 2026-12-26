import Cocoa
import SwiftUI
import Foundation

/// A normal LaunchServices entry mode for a fresh synthetic fixture. It never
/// attaches to real task sources, opens external tasks or operates Dot.
final class UnifiedGUIHealth {
    static var retained:UnifiedGUIHealth?
    let fixture:URL,report:URL
    private var checks=[String:Bool]()
    private var motionReceipts=[[String:Any]]()
    private var initialSize=NSSize.zero
    private var hitDiagnostics=[String:Any]()
    private func capture(_ panel:NSWindow,_ name:String)->Bool{
        guard let view=panel.contentView,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds) else{return false}
        view.cacheDisplay(in:view.bounds,to:rep)
        guard let data=rep.representation(using:.png,properties:[:]) else{return false}
        return FileManager.default.createFile(atPath:fixture.appendingPathComponent(name).path,contents:data)
    }

    private func control(_ root:NSView)->CompactCollapseControl?{
        if let c=root as? CompactCollapseControl{return c}
        for sub in root.subviews {if let c=control(sub){return c}}
        return nil
    }
    private func point(_ c:NSView,_ p:NSPoint)->NSPoint { c.convert(p,to:nil) }
    private func nativeHit(_ panel:NSWindow,_ c:NSView,_ p:NSPoint)->Bool {
        guard let view=panel.contentView else{return false}
        let local=view.convert(point(c,p),from:nil)
        let hit=view.hitTest(local)
        let native=c.hitTest(c.convert(p,to:c.superview)) === c
        // HostingView intercepts dispatch and forwards to embedded NSView; the
        // native hit plus actual captured mouse dispatch are the proof.
        hitDiagnostics["outer_hit_type"]=hit.map{String(describing:type(of:$0))} ?? "nil"
        return native
    }
    /// Local AppKit dispatch, scoped solely to the test NSWindow; no global
    /// input injection or UI scripting permission. The actual native control
    /// tracks mouseDown until the window-local mouseUp, sends its real action.
    private func click(_ panel:NSWindow,_ location:NSPoint){
        let timestamp=ProcessInfo.processInfo.systemUptime
        guard let down=NSEvent.mouseEvent(with:.leftMouseDown,location:location,modifierFlags:[],timestamp:timestamp,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1),
              let up=NSEvent.mouseEvent(with:.leftMouseUp,location:location,modifierFlags:[],timestamp:timestamp+0.01,windowNumber:panel.windowNumber,context:nil,eventNumber:2,clickCount:1,pressure:0) else{return}
        NSApp.postEvent(up,atStart:true)
        panel.sendEvent(down)
    }
    private func validateTarget(_ app:AppDelegate,_ panel:NSPanel,completion:@escaping()->Void){
        guard let view=panel.contentView,let c=control(view) else{checks["native_target_found"]=false;completion();return}
        checks["native_target_found"]=true
        let b=c.bounds
        hitDiagnostics["actual_width"]=b.width;hitDiagnostics["actual_height"]=b.height
        checks["target_40x36"]=b.width>=40 && b.height>=36
        let old=panel.frame
        panel.setFrame(NSRect(origin:old.origin,size:NSSize(width:240,height:268)),display:true)
        view.layoutSubtreeIfNeeded()
        if let m=control(view){
            let q=m.bounds
            hitDiagnostics["minimum_target_width"]=q.width;hitDiagnostics["minimum_target_height"]=q.height;hitDiagnostics["minimum_panel_width"]=panel.frame.width;hitDiagnostics["minimum_panel_height"]=panel.frame.height
            checks["minimum_window_geometry"]=panel.frame.size==NSSize(width:240,height:268) && q.width>=40 && q.height>=36 && nativeHit(panel,m,NSPoint(x:q.midX,y:q.midY)) && !nativeHit(panel,m,NSPoint(x:-3,y:q.midY))
        }else{checks["minimum_window_geometry"]=false}
        panel.setFrame(old,display:true)
        view.layoutSubtreeIfNeeded()
        let pts=[NSPoint(x:b.midX,y:b.midY),NSPoint(x:2,y:2),NSPoint(x:b.maxX-2,y:b.maxY-2),NSPoint(x:2,y:b.midY),NSPoint(x:b.maxX-2,y:b.midY)]
        checks["target_center_and_edges"]=pts.allSatisfy{nativeHit(panel,c,$0)}
        checks["target_outside_never_hits"] = !nativeHit(panel,c,NSPoint(x:-3,y:b.midY)) && !nativeHit(panel,c,NSPoint(x:b.midX,y:b.maxY+3))
        checks["first_mouse_and_no_drag"]=c.acceptsFirstMouse(for:nil) && !c.mouseDownCanMoveWindow
        c.isEnabled=false
        checks["disabled_no_hit"] = !nativeHit(panel,c,pts[0])
        c.isEnabled=true
        click(panel,point(c,pts[0]))
        DispatchQueue.main.asyncAfter(deadline:.now()+0.52){[self] in
            checks["center_click_collapses"]=app.model.collapsed && panel.frame.size==NSSize(width:64,height:64)
            // Orb receives a real local click before second testing round.
            click(panel,NSPoint(x:32,y:32))
            DispatchQueue.main.asyncAfter(deadline:.now()+0.52){[self] in
                checks["orb_click_expands"] = !app.model.collapsed && panel.frame.size==initialSize
                guard let target=panel.contentView.flatMap(control) else{checks["edge_click_collapses"]=false;completion();return}
                click(panel,point(target,NSPoint(x:2,y:2)))
                DispatchQueue.main.asyncAfter(deadline:.now()+0.52){[self] in
                    checks["edge_click_collapses"]=app.model.collapsed && panel.frame.size==NSSize(width:64,height:64)
                    click(panel,NSPoint(x:32,y:32))
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.52){[self] in
                        checks["orb_second_click_expands"] = !app.model.collapsed && panel.frame.size==initialSize
                        completion()
                    }
                }
            }
        }
    }
    init(fixture:URL, report:URL){self.fixture=fixture;self.report=report}
    func run(_ app:AppDelegate) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45){[self] in
            guard let panel=app.panel else{finish();return}
            initialSize=panel.frame.size
            checks["one_panel_created"]=panel.isVisible && initialSize.width==310 && initialSize.height==310
            checks["fixture_reader_loaded"]=app.model.hasSnapshot && Set(app.model.rows.map(\.id))==Set(["fixture","running","done","abort"])
            app.showWorkDesk()
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45){[self] in
                checks["inbox_same_panel"]=app.panel===panel && app.model.unifiedSurface == .inbox && panel.contentView is NSHostingView<UnifiedRoot>
                checks["same_compact_size"]=panel.isVisible && panel.frame.size==initialSize
                checks["queue_unique"]=Set(app.model.compactRows(.attention).map(\.id)).count==3 && app.model.compactRows(.attention).count==3 && app.model.compactRows(.active).count==1 && app.model.compactRows(.result).count==1 && app.model.compactRows(.action).count==1
                checks["compact_screenshot"]=capture(panel,"compact-panel.png")
                let baseline=Set(NSApp.windows.map{ObjectIdentifier($0)})
                // Same model route used by actual detail control and context menu.
                app.model.revealDesk="done"
                DispatchQueue.main.asyncAfter(deadline:.now()+0.60){[self] in
                    let detail=NSApp.windows.first{w in w.isVisible && !baseline.contains(ObjectIdentifier(w)) && w !== panel}
                    checks["result_detail_visible"]=detail != nil && app.model.compactDetailID=="done" && panel.frame.size==initialSize
                    checks["result_detail_screenshot"]=detail.map{capture($0,"result-detail.png")} ?? false
                    app.model.compactDetailID=nil
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[self] in
                        checks["result_detail_closed"]=app.model.compactDetailID==nil && detail?.isVisible != true && panel.frame.size==initialSize
                        app.model.revealDesk="abort"
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.60){[self] in
                            let panel2=NSApp.windows.first{w in w.isVisible && !baseline.contains(ObjectIdentifier(w)) && w !== panel}
                                ?? detail.flatMap{$0.isVisible ? $0:nil}
                            checks["action_detail_visible"]=panel2 != nil && app.model.compactDetailID=="abort" && panel.frame.size==initialSize
                            checks["action_detail_screenshot"]=panel2.map{capture($0,"action-detail.png")} ?? false
                            app.model.compactDetailID=nil
                            DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[self] in
                                checks["action_detail_closed"]=app.model.compactDetailID==nil && panel2?.isVisible != true && panel.frame.size==initialSize
                                validateTarget(app,panel){[self] in
                                    checks["orb_same_panel"]=app.panel===panel && !app.model.collapsed
                                    checks["expanded_same_panel"]=app.panel===panel && !app.model.collapsed && panel.frame.size==initialSize
                                    app.showProgressWorkbench()
                                    checks["workbench_same_panel"]=app.panel===panel && app.model.unifiedSurface == .workbench && panel.isVisible
                                    checks["single_orb_screenshot"]=capture(panel,"compact-expanded-after.png")
                                    checks["workspace_window_count"]=NSApp.windows.filter{$0===panel && $0.isVisible}.count==1
                                    motionReceipts=app.unifiedMotionReceipts
                                    checks["real_motion_phases"]=motionReceipts.count==4 && motionReceipts.allSatisfy{r in
                                        guard r["snapshot_path"] as? Bool==true,r["phase_violations"] as? Int==0,let c=r["phase_frame_counts"] as? [String:Int] else{return false}
                                        return (c["hide"] ?? 0)>0 && (c["shape"] ?? 0)>0 && (c["reveal"] ?? 0)>0
                                    }
                                    finish()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    private func finish(){
        let passed = !checks.isEmpty && checks.count==29 && checks.values.allSatisfy{$0}
        let result:[String:Any]=["status":passed ? "pass":"blocked","checks":checks,"fixture_only":true,
            "external_task_opened":false,"permission_prompt_requested":false,"formal_apps_touched":false,"actual_motion_receipts":motionReceipts,"hit_diagnostics":hitDiagnostics]
        if let d=try? JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]){
            // Report path must be new inside the synthetic fixture directory.
            if FileManager.default.createFile(atPath:report.path,contents:d,attributes:[.posixPermissions:0o600]) == false {
                fputs("GUI health receipt write failed\n",stderr)
            }
        }
        NSApp.terminate(nil)
    }
}
