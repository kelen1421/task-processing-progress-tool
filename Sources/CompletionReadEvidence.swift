import Foundation

/// Pure decision module: exact result-version identity and independent durable read evidence.
/// Never writes SQLite/preferences or sends RPC.
enum CompletionReadEvidence {
    struct Completion: Equatable {
        let threadID: String
        let token: String   // existing threadID:completionTimestamp result token
        let turnID: String? // exact task_complete payload.turn_id, never inferred
    }
    struct NativeReceipt: Equatable {
        let threadID: String
        /// nil means SQL NULL only for a confirmed row. Missing row => no receipt object.
        let firstUnreadTurn: String?
        let lastPublishedTurn: String
        let revision: String
        func matches(_ c:Completion)->Bool {
            guard let turn=c.turnID,!turn.isEmpty else{return false}
            return threadID==c.threadID && lastPublishedTurn==turn && !revision.isEmpty
        }
    }
    enum ViewKind: String {
        case acknowledgedExactResult
        case renderedExactResult
        case urlAccepted
        case selectedOnly
        case minimized
        case disconnected
    }
    struct LocalView: Equatable {
        let completion:Completion
        let kind:ViewKind
        /// If native receipt says unread, only a newly observed actual view against
        /// the very same receipt revision may resolve it locally; no server write.
        let seenNativeRevision:String?
        var verified:Bool {kind == .acknowledgedExactResult || kind == .renderedExactResult}
    }
    struct Result: Equatable {
        enum Reason:String {
            case manualFollowup, nativeExactRead, nativeExactUnread, verifiedLocalView,
                 legacyExactAcknowledgment, localNativeConflict, insufficientEvidence
        }
        let viewed:Bool
        let reason:Reason
    }
    static func resolve(_ c:Completion,native:NativeReceipt?,legacyDismissed:Set<String>,
                        manualFollowup:Set<String>,localView:LocalView?=nil)->Result {
        guard !c.threadID.isEmpty,!c.token.isEmpty else{return Result(viewed:false,reason:.insufficientEvidence)}
        if manualFollowup.contains(c.token){return Result(viewed:false,reason:.manualFollowup)}
        let exactLocal=localView.flatMap{$0.completion==c && $0.verified ? $0:nil}
        if let n=native,n.matches(c) {
            if n.firstUnreadTurn==nil{return Result(viewed:true,reason:.nativeExactRead)}
            if let v=exactLocal,v.seenNativeRevision==n.revision {return Result(viewed:true,reason:.verifiedLocalView)}
            if legacyDismissed.contains(c.token) || exactLocal != nil{return Result(viewed:false,reason:.localNativeConflict)}
            return Result(viewed:false,reason:.nativeExactUnread)
        }
        if exactLocal != nil{return Result(viewed:true,reason:.verifiedLocalView)}
        // Backward compatibility: preserve old exact token only, never promote
        // historical last-open timestamp or URL acceptance into verified viewing.
        if legacyDismissed.contains(c.token){return Result(viewed:true,reason:.legacyExactAcknowledgment)}
        return Result(viewed:false,reason:.insufficientEvidence)
    }
}
