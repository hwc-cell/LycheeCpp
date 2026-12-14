import Foundation

struct RunConfiguration {
    var arguments = ""
    var standardInput = ""
    var workingDirectory: URL?

    var argumentList: [String] {
        arguments.split(whereSeparator: \.isNewline).map(String.init)
    }

    func directory(defaultingTo fallback: URL) throws -> URL {
        guard let workingDirectory else { return fallback }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: workingDirectory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw CocoaError(.fileNoSuchFile, userInfo: [
                NSLocalizedDescriptionKey: "运行配置中的工作目录不存在：\(workingDirectory.path)"
            ])
        }
        return workingDirectory
    }
}
