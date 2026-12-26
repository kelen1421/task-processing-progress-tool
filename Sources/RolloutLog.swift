import Foundation

enum RolloutLog {
    private static let blockSize = 512 * 1024
    private static let headerLength = 192
    private static let newline = Data([10])
    private static let startMarker = Data("\"task_started\"".utf8)
    private static let header = try! NSRegularExpression(
        pattern: #"^\{"timestamp":"[0-9T:.Z+\-]+"(?:,"ordinal":[0-9]+)?,"type":"([a-z_]+)","payload":(?:\{"type":"([a-z_]+)"|\{)"#
    )
    private static let lifecycleEvents: Set<String> = [
        "task_started", "task_complete", "turn_aborted", "task_aborted", "agent_message"
    ]
    private static let progressItems: Set<String> = ["message", "function_call", "custom_tool_call"]

    static func latestTurnOffset(in file: FileHandle, size: UInt64) throws -> UInt64 {
        var end = size
        while end > 0 {
            let begin = end > UInt64(blockSize) ? end - UInt64(blockSize) : 0
            let offset = try autoreleasepool { () throws -> UInt64? in
                try file.seek(toOffset: begin)
                let block = try file.read(upToCount: Int(end - begin)) ?? Data()
                // Search bytes first. Tool outputs can be much larger than the lifecycle events.
                var searchEnd = block.endIndex
                while let marker = block.range(of: startMarker, options: .backwards, in: block.startIndex..<searchEnd) {
                    searchEnd = marker.lowerBound
                    guard let lineEnd = block.range(of: newline, in: marker.upperBound..<block.endIndex)?.lowerBound else { continue }
                    let previousNewline = block.range(of: newline, options: .backwards, in: block.startIndex..<marker.lowerBound)
                    guard previousNewline != nil || begin == 0 else { continue }
                    let lineStart = previousNewline?.upperBound ?? block.startIndex
                    guard let event = record(block[lineStart..<lineEnd]),
                          event["type"] as? String == "event_msg",
                          (event["payload"] as? [String: Any])?["type"] as? String == "task_started" else { continue }
                    return begin + UInt64(lineStart - block.startIndex)
                }
                return nil
            }
            if let offset { return offset }
            if begin == 0 { break }
            // Keep small lifecycle records intact across block boundaries.
            end = begin + 64 * 1024
        }
        return 0
    }

    static func readRecords(
        in file: FileHandle,
        from offset: UInt64,
        upTo size: UInt64,
        consume: (Data) -> Void
    ) throws -> UInt64 {
        try file.seek(toOffset: offset)
        var readOffset = offset
        var completeOffset = offset
        var pending = Data()
        var skippingRecord = false
        while readOffset < size {
            let count = try autoreleasepool {
                guard let block = try file.read(upToCount: Int(min(UInt64(blockSize), size - readOffset))),
                      !block.isEmpty else { return 0 }
                var lineStart = block.startIndex
                while let lineEnd = block.range(of: newline, in: lineStart..<block.endIndex) {
                    let part = block[lineStart..<lineEnd.lowerBound]
                    if !skippingRecord {
                        if pending.isEmpty {
                            consume(part)
                        } else {
                            pending.append(part)
                            consume(pending)
                            pending.removeAll()
                        }
                    }
                    skippingRecord = false
                    lineStart = lineEnd.upperBound
                    completeOffset = readOffset + UInt64(lineStart - block.startIndex)
                }
                if !skippingRecord {
                    pending.append(block[lineStart...])
                    if pending.count >= headerLength && !isRelevant(pending) {
                        pending.removeAll()
                        skippingRecord = true
                    }
                }
                return block.count
            }
            if count == 0 { break }
            readOffset += UInt64(count)
        }
        // A partial record may still be in flight. Resume from its first byte on the next refresh.
        return completeOffset
    }

    static func record(_ line: Data) -> [String: Any]? {
        guard isRelevant(line) else { return nil }
        return (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
    }

    private static func isRelevant(_ line: Data) -> Bool {
        // Codex writes compact JSONL with envelope fields first. Filter from the header without
        // decoding large output payloads. Older layouts and other key orders go through the parser.
        let prefix = String(decoding: line.prefix(headerLength), as: UTF8.self)
        if let match = header.firstMatch(in: prefix, range: NSRange(prefix.startIndex..., in: prefix)),
           let envelope = Range(match.range(at: 1), in: prefix) {
            switch prefix[envelope] {
            case "event_msg", "response_item":
                if let payload = Range(match.range(at: 2), in: prefix) {
                    let relevant = prefix[envelope] == "event_msg" ? lifecycleEvents : progressItems
                    return relevant.contains(String(prefix[payload]))
                }
            default: return false
            }
        }
        return true
    }
}
