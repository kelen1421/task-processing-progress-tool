import Cocoa
import SwiftUI
import QuartzCore

private final class LiquidSnapshotSurface:NSView {
    private let base=CAShapeLayer(),stroke=CAShapeLayer(),card=CALayer(),orb=CALayer(),maskShape=CAShapeLayer()
    var onReverse:(()->Void)?
    init(frame:NSRect,cardImage:CGImage,orbImage:CGImage,background:NSColor){
        super.init(frame:frame);wantsLayer=true
        base.fillColor=background.cgColor
        stroke.fillColor=NSColor.clear.cgColor;stroke.strokeColor=NSColor.white.withAlphaComponent(0.16).cgColor;stroke.lineWidth=1
        card.contents=cardImage;card.contentsGravity = .resize;orb.contents=orbImage;orb.contentsGravity = .resize
        layer?.addSublayer(base);layer?.addSublayer(card);layer?.addSublayer(orb);layer?.addSublayer(stroke);layer?.mask=maskShape
    }
    required init?(coder:NSCoder){fatalError()}
    override func mouseDown(with event:NSEvent){onReverse?()}
    func update(_ pose:LiquidPose,windowFrame:NSRect,cardSize:NSSize){
        let path=LiquidMotion.path(pose.points,origin:windowFrame.origin)
        CATransaction.begin();CATransaction.setDisableActions(true)
        for l in [base,stroke,maskShape]{l.frame=bounds;l.path=path}
        let c=NSPoint(x:pose.center.x-windowFrame.minX,y:pose.center.y-windowFrame.minY)
        card.frame=NSRect(x:c.x-cardSize.width/2,y:c.y-cardSize.height/2,width:cardSize.width,height:cardSize.height)
        orb.frame=NSRect(x:c.x-32,y:c.y-32,width:64,height:64)
        card.opacity=Float(pose.cardAlpha);orb.opacity=Float(pose.orbAlpha)
        CATransaction.commit()
    }
}
/// One actual NSPanel. Both source and destination snapshots share one contour;
/// the host is rebuilt once behind that surface at completion. No extra window.
final class UnifiedPanelAnimator {
    private weak var panel:NSPanel?
    weak var model:Model?
    private let completion:(Bool,NSRect)->Void
    private let cardPose:LiquidPose,orbPose:LiquidPose
    private var pose:LiquidPose
    private var motion:LiquidMotion?
    private var started=0.0,timer:Timer?
    private var surface:LiquidSnapshotSurface?
    private var completed=false
    private(set) var targetCompact:Bool
    private var phases=[String:Int]()
    private var phaseViolations=0
    private var didCaptureSnapshots=false
    var receipt:[String:Any] {["snapshot_path":didCaptureSnapshots,"phase_frame_counts":phases,"phase_violations":phaseViolations,
        "compact":targetCompact,"reduce_motion":NSWorkspace.shared.accessibilityDisplayShouldReduceMotion]}
    init(panel:NSPanel,model:Model,targetCompact:Bool,targetFrame:NSRect,completion:@escaping (Bool,NSRect)->Void){
        self.panel=panel;self.model=model;self.targetCompact=targetCompact;self.completion=completion
        let current=panel.frame
        cardPose=LiquidPose.canonical(targetCompact ? current:targetFrame,radius:14,expanded:true)
        orbPose=LiquidPose.canonical(targetCompact ? targetFrame:current,radius:32,expanded:false)
        pose=targetCompact ? cardPose:orbPose
    }
    private func snapshot(_ view:NSView)->CGImage?{
        view.layoutSubtreeIfNeeded()
        guard view.bounds.width>0,view.bounds.height>0,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds) else{return nil}
        view.cacheDisplay(in:view.bounds,to:rep)
        return rep.cgImage
    }
    func start()->Bool{
        guard let panel=panel,let model=model,let source=panel.contentView,
              let first=snapshot(source) else{return false}
        // Synchronously prepare target layout while opacity=0; the panel is not
        // replaced or shown at an intermediate frame across the display loop.
        panel.alphaValue=0
        panel.minSize=NSSize(width:1,height:1);panel.maxSize=NSSize(width:10000,height:10000)
        model.collapsed=targetCompact
        let target=targetCompact ? orbPose:cardPose
        panel.setFrame(target.rect,display:false)
        let targetHost=NSHostingView(rootView:UnifiedRoot(model:model));targetHost.sizingOptions=[]
        panel.contentView=targetHost;targetHost.frame=NSRect(origin:.zero,size:target.rect.size)
        guard let next=snapshot(targetHost) else {panel.alphaValue=1;return false}
        let effect=LiquidSnapshotSurface(frame:NSRect(origin:.zero,size:pose.rect.size),
            cardImage:targetCompact ? first:next,orbImage:targetCompact ? next:first,
            background:NSColor(model.settings.floatingBackground))
        didCaptureSnapshots=true
        surface=effect;effect.onReverse={[weak self] in guard let self=self else{return};self.reverse(to:!self.targetCompact)}
        panel.contentView=effect
        panel.setFrame(pose.rect,display:false)
        panel.alphaValue=1
        run()
        return true
    }
    private func run(){
        timer?.invalidate()
        let dest=targetCompact ? orbPose:cardPose
        motion=LiquidMotion(from:pose,to:dest,opening:!targetCompact,reduceMotion:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        started=CACurrentMediaTime();render(pose)
        if motion?.duration==0 {completeImmediately();return}
        timer=Timer(timeInterval:1.0/60,repeats:true){[weak self] _ in self?.tick()}
        if let timer=timer{RunLoop.main.add(timer,forMode:.common)}
    }
    private func tick(){
        guard let motion=motion else{return}
        let t=CACurrentMediaTime()-started
        pose=motion.sample(t)
        if t>=motion.duration {completeImmediately()}else{render(pose)}
    }
    private func render(_ p:LiquidPose){
        guard let panel=panel,let v=surface else{return}
        phases[p.phase,default:0]+=1
        if p.phase=="shape" && (p.cardAlpha != 0 || p.orbAlpha != 0){phaseViolations+=1}
        if let m=motion,p.phase=="hide" && p.rect != m.start.rect{phaseViolations+=1}
        if let m=motion,p.phase=="reveal" && p.rect != m.target.rect{phaseViolations+=1}
        let frame=LiquidMotion.path(p.points,origin:.zero).boundingBoxOfPath.insetBy(dx:-1,dy:-1)
        panel.setFrame(frame,display:false,animate:false)
        v.frame=NSRect(origin:.zero,size:frame.size);v.update(p,windowFrame:frame,cardSize:cardPose.rect.size)
        v.needsDisplay=true
    }
    func reverse(to compact:Bool){
        guard !completed,compact != targetCompact else{return}
        if let motion=motion {pose=motion.sample(CACurrentMediaTime()-started)}
        targetCompact=compact
        // UI state follows desired mode, but the real view remains behind overlay.
        model?.collapsed=compact
        run()
    }
    func completeImmediately(){
        guard !completed else{return};completed=true
        timer?.invalidate();timer=nil;motion=nil
        completion(targetCompact,targetCompact ? orbPose.rect:cardPose.rect)
    }
}
