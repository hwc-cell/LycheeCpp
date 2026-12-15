import Foundation
import Observation

struct BuildOptions {
    enum Optimization: String, CaseIterable, Identifiable {
        case debug, speed, size

        var id: Self { self }
        var title: String {
            switch self {
            case .debug: "调试（-O0）"
            case .speed: "速度（-O2）"
            case .size: "体积（-Os）"
            }
        }

        var flags: [String] {
            switch self {
            case .debug: ["-O0", "-g"]
            case .speed: ["-O2"]
            case .size: ["-Os"]
            }
        }
    }

    var optimization = Optimization.debug
    var extraWarnings = true
    var warningsAsErrors = false

    var flags: [String] {
        optimization.flags
            + (extraWarnings ? ["-Wall", "-Wextra"] : [])
            + (warningsAsErrors ? ["-Werror"] : [])
    }
}

@Observable
final class Preferences {
    enum Shell: String, CaseIterable, Identifiable {
        case system, zsh, bash

        var id: Self { self }
        var title: String {
            switch self {
            case .system: "登录 Shell"
            case .zsh: "zsh"
            case .bash: "bash"
            }
        }

        func executable(environment: [String: String]) -> String {
            switch self {
            case .zsh: "/bin/zsh"
            case .bash: "/bin/bash"
            case .system:
                if let path = environment["SHELL"], path.hasPrefix("/"),
                   FileManager.default.isExecutableFile(atPath: path) { path } else { "/bin/zsh" }
            }
        }
    }

    enum TerminalDirectory: String, CaseIterable, Identifiable {
        case source, home

        var id: Self { self }
        var title: String {
            switch self {
            case .source: "当前文件所在目录"
            case .home: "个人主目录"
            }
        }
    }

    var fontSize = UserDefaults.standard.object(forKey: "editorFontSize") as? Int ?? 15 {
        didSet { UserDefaults.standard.set(fontSize, forKey: "editorFontSize") }
    }
    var indentWidth = UserDefaults.standard.object(forKey: "editorIndentWidth") as? Int ?? 4 {
        didSet { UserDefaults.standard.set(indentWidth, forKey: "editorIndentWidth") }
    }
    var lineNumbers = UserDefaults.standard.object(forKey: "editorLineNumbers") as? Bool ?? true {
        didSet { UserDefaults.standard.set(lineNumbers, forKey: "editorLineNumbers") }
    }
    var automaticCompletion = UserDefaults.standard.object(forKey: "editorAutomaticCompletion") as? Bool ?? true {
        didSet { UserDefaults.standard.set(automaticCompletion, forKey: "editorAutomaticCompletion") }
    }
    var optimization = UserDefaults.standard.string(forKey: "compilerOptimization")
        .flatMap(BuildOptions.Optimization.init(rawValue:)) ?? .debug {
        didSet { UserDefaults.standard.set(optimization.rawValue, forKey: "compilerOptimization") }
    }
    var extraWarnings = UserDefaults.standard.object(forKey: "compilerExtraWarnings") as? Bool ?? true {
        didSet { UserDefaults.standard.set(extraWarnings, forKey: "compilerExtraWarnings") }
    }
    var warningsAsErrors = UserDefaults.standard.bool(forKey: "compilerWarningsAsErrors") {
        didSet { UserDefaults.standard.set(warningsAsErrors, forKey: "compilerWarningsAsErrors") }
    }
    var shell = UserDefaults.standard.string(forKey: "terminalShell").flatMap(Shell.init(rawValue:)) ?? .system {
        didSet { UserDefaults.standard.set(shell.rawValue, forKey: "terminalShell") }
    }
    var terminalDirectory = UserDefaults.standard.string(forKey: "terminalDirectory")
        .flatMap(TerminalDirectory.init(rawValue:)) ?? .source {
        didSet { UserDefaults.standard.set(terminalDirectory.rawValue, forKey: "terminalDirectory") }
    }
    var terminalFontSize = UserDefaults.standard.object(forKey: "terminalFontSize") as? Int ?? 13 {
        didSet { UserDefaults.standard.set(terminalFontSize, forKey: "terminalFontSize") }
    }

    var buildOptions: BuildOptions {
        BuildOptions(optimization: optimization, extraWarnings: extraWarnings, warningsAsErrors: warningsAsErrors)
    }
}
