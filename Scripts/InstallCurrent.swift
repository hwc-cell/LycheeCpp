import Darwin
import Foundation

// Both locations are on the same volume. Swap the signed bundle as a unit so
// launching during an update always opens a complete application.
let manager = FileManager.default
let archive = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let releases = archive.deletingLastPathComponent().deletingLastPathComponent()
let current = releases.deletingLastPathComponent().appendingPathComponent("LycheeCpp.app")
let staging = releases.appendingPathComponent(".install-\(UUID().uuidString)")
let candidate = staging.appendingPathComponent("LycheeCpp.app")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func version(of app: URL) -> String {
    guard let bundle = Bundle(url: app), bundle.bundleIdentifier == "local.lycheecpp.editor",
          let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
          version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil else {
        fail("无法确认 LycheeCpp 的版本，已保留原有应用。")
    }
    return version
}

let nextVersion = version(of: archive)
let exists = manager.fileExists(atPath: current.path)
if exists {
    let previous = version(of: current)
    guard previous.compare(nextVersion, options: .numeric) != .orderedDescending else {
        print("保留较新的 LycheeCpp \(previous)")
        exit(0)
    }
    let backup = releases.appendingPathComponent(previous).appendingPathComponent("LycheeCpp.app")
    guard try current.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
          manager.contentsEqual(atPath: current.path, andPath: backup.path) else {
        fail("现有应用与归档版本不同，已保留原有应用。")
    }
    if previous == nextVersion { exit(0) }
}

try manager.createDirectory(at: staging, withIntermediateDirectories: false)
defer { try? manager.removeItem(at: staging) }
try manager.copyItem(at: archive, to: candidate)
guard renamex_np(candidate.path, current.path, UInt32(exists ? RENAME_SWAP : RENAME_EXCL)) == 0 else {
    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
}
