import AppKit
import Darwin
import Observation
import SwiftTerm
import SwiftUI

@Observable
final class TerminalSession: @preconcurrency TerminalViewDelegate, @preconcurrency LocalProcessDelegate {
    enum State: Equatable {
        case idle, running, ended(Int32?), failed

        var title: String {
            switch self {
            case .idle: "终端就绪"
            case .running: "终端运行中"
            case .ended(let code): code.map { "会话已结束（\($0)）" } ?? "会话已结束"
            case .failed: "终端启动失败"
            }
        }
    }

    private(set) var state = State.idle
    @ObservationIgnored private lazy var process = LocalProcess(delegate: self, dispatchQueue: .main)
    @ObservationIgnored private var stopping = false
    @ObservationIgnored private(set) lazy var view: TerminalView = {
        let view = TerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 170))
        view.terminalDelegate = self
        view.setAccessibilityLabel("交互式终端")
        view.changeScrollback(3_000)
        return view
    }()

    func start(shell: Preferences.Shell, directory: URL) {
        guard state != .running else { return }
        var environment = ProcessInfo.processInfo.environment
        let executable = shell.executable(environment: environment)
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        environment["TERM_PROGRAM"] = "LycheeCpp"
        environment["SHELL"] = executable
        environment["PWD"] = directory.path
        state = .running
        stopping = false
        process.startProcess(executable: executable, args: ["-l"], environment: environment.map { "\($0.key)=\($0.value)" },
                             currentDirectory: directory.path)
        if !process.running {
            state = .failed
            view.feed(text: "\r\n无法启动终端。\r\n")
        }
        focus()
    }

    func focus() {
        if let window = view.window { window.makeFirstResponder(view) }
    }

    func stop() {
        guard state == .running, process.running, !stopping, process.shellPid > 0 else { return }
        let pid = process.shellPid
        stopping = true
        kill(pid, SIGTERM)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, state == .running, stopping,
                  process.running, process.shellPid == pid else { return }
            kill(pid, SIGKILL)
        }
    }

    func close() {
        if state == .running { process.terminate() }
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        process.send(data: data)
    }

    func dataReceived(slice: ArraySlice<UInt8>) {
        view.feed(byteArray: slice)
    }

    func getWindowSize() -> winsize {
        let terminal = view.getTerminal()
        let scale = view.window?.backingScaleFactor ?? 1
        return winsize(ws_row: UInt16(clamping: terminal.rows), ws_col: UInt16(clamping: terminal.cols),
                       ws_xpixel: UInt16(clamping: Int(view.bounds.width * scale)),
                       ws_ypixel: UInt16(clamping: Int(view.bounds.height * scale)))
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        guard process.running, process.childfd >= 0 else { return }
        var size = getWindowSize()
        _ = PseudoTerminalHelpers.setWinSize(masterPtyDescriptor: process.childfd, windowSize: &size)
    }

    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        let normalized = exitCode.flatMap { ($0 & 0x7f) == 0 ? ($0 >> 8) & 0xff : nil }
        state = .ended(normalized)
        stopping = false
    }
}

struct TerminalPane: NSViewRepresentable {
    let session: TerminalSession
    let palette: EditorPalette
    let fontSize: Int

    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        let terminal = session.view
        terminal.removeFromSuperview()
        terminal.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(terminal)
        NSLayoutConstraint.activate([
            terminal.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            terminal.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            terminal.topAnchor.constraint(equalTo: host.topAnchor),
            terminal.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
        applyStyle()
        return host
    }

    func updateNSView(_ host: NSView, context: Context) { applyStyle() }

    private func applyStyle() {
        let terminal = session.view
        if terminal.font.pointSize != CGFloat(fontSize) {
            terminal.font = .monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
        }
        if terminal.nativeForegroundColor != palette.editorText {
            terminal.nativeForegroundColor = palette.editorText
        }
        if terminal.nativeBackgroundColor != palette.editorBackground {
            terminal.nativeBackgroundColor = palette.editorBackground
        }
        if terminal.caretColor != palette.accentText { terminal.caretColor = palette.accentText }
    }
}
