import Foundation

enum AppInstallation {
    static var identifier:String { Bundle.main.bundleIdentifier ?? "local.codex.progress" }
    static func run(_ executable: String, _ arguments: [String]) -> Bool {
        let process = Process(); process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        do { try process.run(); process.waitUntilExit(); return process.terminationStatus == 0 } catch { return false }
    }
}
