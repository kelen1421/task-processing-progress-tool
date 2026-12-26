import Cocoa
import SwiftUI

/// Native boundary for the one historically missed control. A nonactivating
/// floating window must accept the first click and not turn it into a drag.
final class CompactCollapseControl:NSButton {
    override var mouseDownCanMoveWindow:Bool {false}
    override var intrinsicContentSize:NSSize {NSSize(width:40,height:36)}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func hitTest(_ point:NSPoint)->NSView?{
        guard isEnabled,!isHidden else{return nil}
        return bounds.contains(convert(point,from:superview)) ? self:nil
    }
}
final class CompactCollapseHost:NSView{
    let button=CompactCollapseControl(frame:.zero)
    override var intrinsicContentSize:NSSize{NSSize(width:40,height:36)}
    override var mouseDownCanMoveWindow:Bool{false}
    override init(frame:NSRect){super.init(frame:frame);addSubview(button);button.frame=bounds;button.autoresizingMask=[.width,.height]}
    required init?(coder:NSCoder){fatalError()}
    override func layout(){super.layout();button.frame=bounds}
}
struct CompactCollapseButton:NSViewRepresentable {
    static let width:CGFloat=40
    static let height:CGFloat=36
    var enabled:Bool
    var collapse:()->Void
    final class Coordinator:NSObject{
        var action:()->Void
        init(_ a:@escaping()->Void){action=a}
        @objc func invoke(_ sender:NSButton){guard sender.isEnabled else{return};action()}
    }
    func makeCoordinator()->Coordinator{Coordinator(collapse)}
    func makeNSView(context:Context)->CompactCollapseHost{
        let host=CompactCollapseHost(frame:NSRect(x:0,y:0,width:Self.width,height:Self.height))
        let b=host.button
        b.identifier=NSUserInterfaceItemIdentifier("compact-collapse-hit-target")
        b.title="";b.image=NSImage(systemSymbolName:"minus",accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:12,weight:.semibold))
        b.imagePosition = .imageOnly;b.isBordered=false;b.bezelStyle = .regularSquare
        b.setContentHuggingPriority(.defaultLow,for:.horizontal);b.setContentHuggingPriority(.defaultLow,for:.vertical)
        b.setContentCompressionResistancePriority(.required,for:.horizontal);b.setContentCompressionResistancePriority(.required,for:.vertical)
        b.setButtonType(.momentaryChange);b.target=context.coordinator;b.action=#selector(Coordinator.invoke(_:))
        b.toolTip="收起到圆球";b.setAccessibilityLabel("最小化为进度圆球")
        b.setAccessibilityRole(.button);b.isEnabled=enabled
        return host
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: CompactCollapseHost, context:Context)->CGSize?{CGSize(width:Self.width,height:Self.height)}
    func updateNSView(_ host:CompactCollapseHost,context:Context){context.coordinator.action=collapse;host.button.isEnabled=enabled}
}
