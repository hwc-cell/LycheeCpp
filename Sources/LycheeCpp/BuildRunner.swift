import Darwin
import Foundation
import Observation

@Observable
final class BuildRunner {
    enum Phase: Equatable {
        case ready, compiling, running, success, failed, stopped

        var title: String {
            switch self {
            case .ready: "就绪"
            case .compiling: "正在编译"
            case .running: "正在运行"
            case .success: "已完成"
            case .failed: "失败"
            case .stopped: "已停止"
            }
        }
    }

    private(set) var phase = Phase.ready
    private(set) var output = ""
    private(set) var diagnostics: [BuildDiagnostic] = []
    private(set) var compiledSourceURL: URL?
    private var diagnosticBuffer = BuildDiagnosticBuffer()
    var isBusy: Bool { phase == .compiling || phase == .running }

    private var process: Process?
    private var folder: URL?
    private var log: FileHandle?
    private var timer: Timer?
    private var inputWriter: FileHandle?
    private var pendingInput = Data()
    var inputLine = ""
    var acceptsInput: Bool { phase == .running && inputWriter != nil && !stopping }
    private var inputRequested = false
    var showsInput: Bool { acceptsInput && inputRequested }
    var sendingInput: Bool { !pendingInput.isEmpty }
    private var stopping = false
    private var outputTail = Data()
    private var outputWasTrimmed = false

    func clear() {
        output = ""
        outputTail = Data()
        outputWasTrimmed = false
    }

    func start(source: String, url: URL?, name: String, standard: String,
               configuration: RunConfiguration, options: BuildOptions = BuildOptions(), run: Bool) {
        guard !isBusy else { return }
        clear()
        diagnostics = []
        diagnosticBuffer = BuildDiagnosticBuffer()
        compiledSourceURL = nil
        stopping = false
        phase = .compiling
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("LycheeCpp-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            folder = scratch
            let sourceURL = url ?? scratch.appendingPathComponent(name)
            let executable = scratch.appendingPathComponent("program")
            if url == nil { try source.write(to: sourceURL, atomically: true, encoding: .utf8) }
            compiledSourceURL = sourceURL
            let directory = sourceURL.deletingLastPathComponent()

            let flags = ["-std=\(standard)"] + options.flags
            append("› clang++ \(flags.joined(separator: " ")) \(name)\n")
            try launch(
                URL(fileURLWithPath: "/usr/bin/xcrun"),
                arguments: ["clang++"] + flags + ["-fdiagnostics-color=never", "-fdiagnostics-absolute-paths",
                                                sourceURL.path, "-o", executable.path],
                directory: directory, stdin: .nullDevice
            ) { [weak self] code in
                guard let self else { return }
                if code != 0 {
                    append("\n编译失败（退出码 \(code)）。\n")
                    if output.contains("xcode-select: error:") || output.contains("unable to find utility") {
                        append("请在终端运行 xcode-select --install，安装 Apple 命令行工具。\n")
                    }
                    finish(.failed)
                } else if run {
                    runProgram(at: executable, sourceDirectory: directory, configuration: configuration, name: name)
                } else {
                    append("\n编译通过。\n")
                    finish(.success)
                }
            }
        } catch {
            append("\n\(error.localizedDescription)\n")
            finish(.failed)
        }
    }

    func stop() {
        guard let process, !stopping else { return }
        stopping = true
        guard process.isRunning else { return }
        process.terminate()
        Task { [weak self, weak process] in
            try? await Task.sleep(for: .seconds(1))
            guard let process, self?.process === process, process.isRunning else { return }
            kill(process.processIdentifier, SIGKILL)
        }
    }

    private func runProgram(at executable: URL, sourceDirectory: URL, configuration: RunConfiguration, name: String) {
        phase = .running
        append("\n› 运行 \(name)\n")
        do {
            let directory = try configuration.directory(defaultingTo: sourceDirectory)
            let reader = try prepareInput(configuration.standardInput, in: executable.deletingLastPathComponent())
            defer { try? reader.close() }
            try launch(executable, arguments: configuration.argumentList, directory: directory, stdin: reader) { [weak self] code in
                self?.append("\n程序已退出（退出码 \(code)）。\n")
                self?.finish(code == 0 ? .success : .failed)
            }
        } catch {
            append("\n\(error.localizedDescription)\n")
            finish(.failed)
        }
    }

    private func prepareInput(_ preset: String, in folder: URL) throws -> FileHandle {
        if !preset.isEmpty {
            let file = folder.appendingPathComponent("stdin.txt")
            try preset.write(to: file, atomically: true, encoding: .utf8)
            return try FileHandle(forReadingFrom: file)
        }

        let pipe = Pipe()
        let writer = pipe.fileHandleForWriting
        // A full pipe or an already-exited child must never stall or terminate the editor.
        guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) != -1,
              fcntl(writer.fileDescriptor, F_SETFL, O_NONBLOCK) != -1 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        inputWriter = writer
        return pipe.fileHandleForReading
    }

    func showInput() {
        if acceptsInput { inputRequested = true }
    }

    private func checkForInputRequest() {
        guard !inputRequested, acceptsInput, let process, process.isRunning else { return }
        // The read end reports PIPE_WANTR only when the program blocks on stdin.
        // Keep the field visible between reads so multi-line input retains focus.
        var info = pipe_fdinfo()
        let size = Int32(MemoryLayout<pipe_fdinfo>.stride)
        let count = proc_pidfdinfo(process.processIdentifier, STDIN_FILENO, PROC_PIDFDPIPEINFO, &info, size)
        if count == size && info.pipeinfo.pipe_status & PIPE_WANTR != 0 {
            inputRequested = true
        }
    }

    func sendLine() {
        guard acceptsInput, !sendingInput else { return }
        pendingInput = Data((inputLine + "\n").utf8)
        inputLine = ""
        flushInput()
    }

    private func flushInput() {
        guard let inputWriter, !pendingInput.isEmpty else { return }
        let count = pendingInput.withUnsafeBytes { buffer in
            Darwin.write(inputWriter.fileDescriptor, buffer.baseAddress, buffer.count)
        }
        if count > 0 {
            pendingInput.removeFirst(count)
        } else if count < 0 && errno != EAGAIN && errno != EINTR {
            endInput()
        }
    }

    func endInput() {
        try? inputWriter?.close()
        inputWriter = nil
        inputRequested = false
        pendingInput = Data()
        inputLine = ""
    }

    private func launch(
        _ executable: URL, arguments: [String], directory: URL, stdin: FileHandle,
        completion: @escaping @MainActor (Int32) -> Void
    ) throws {
        let pipe = Pipe()
        let reader = pipe.fileHandleForReading
        let descriptor = reader.fileDescriptor
        guard fcntl(descriptor, F_SETFL, O_NONBLOCK) != -1 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        log = reader

        let child = Process()
        child.executableURL = executable
        child.arguments = arguments
        child.currentDirectoryURL = directory
        child.standardOutput = pipe
        child.standardError = pipe
        child.standardInput = stdin
        child.terminationHandler = { [weak self] completed in
            let code = completed.terminationStatus
            Task { @MainActor [weak self] in
                guard let self else { return }
                readOutput()
                if phase == .compiling, let directory = compiledSourceURL?.deletingLastPathComponent() {
                    diagnostics += diagnosticBuffer.read(Data(), directory: directory, endOfStream: true)
                }
                stopReading()
                process = nil
                if stopping {
                    append("\n已停止。\n")
                    finish(.stopped)
                } else {
                    completion(code)
                }
            }
        }
        try child.run()
        process = child
        timer = Timer.scheduledTimer(withTimeInterval: 0.10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.readOutput()
                self?.flushInput()
                self?.checkForInputRequest()
            }
        }
    }

    private func readOutput() {
        guard let log else { return }
        // Bound each poll so a program that constantly writes cannot starve the editor.
        var bytes = [UInt8](repeating: 0, count: 16_384)
        var chunk = Data()
        for _ in 0..<8 {
            let count = bytes.withUnsafeMutableBytes { buffer in
                Darwin.read(log.fileDescriptor, buffer.baseAddress, buffer.count)
            }
            guard count > 0 else { break }
            chunk.append(contentsOf: bytes.prefix(count))
        }
        guard !chunk.isEmpty else { return }
        if phase == .compiling, let directory = compiledSourceURL?.deletingLastPathComponent() {
            diagnostics += diagnosticBuffer.read(chunk, directory: directory)
        }
        append(chunk)
    }

    private func append(_ message: String) {
        append(Data(message.utf8))
    }

    private func append(_ bytes: Data) {
        outputTail.append(bytes)
        if outputTail.count > 65_536 {
            outputTail.removeFirst(outputTail.count - 65_536)
            outputWasTrimmed = true
        }
        output = (outputWasTrimmed ? "[较早的输出已省略]\n" : "") + String(decoding: outputTail, as: UTF8.self)
    }

    private func stopReading() {
        timer?.invalidate()
        timer = nil
        try? log?.close()
        log = nil
    }

    private func finish(_ finalPhase: Phase) {
        endInput()
        stopReading()
        if let folder { try? FileManager.default.removeItem(at: folder) }
        folder = nil
        phase = finalPhase
    }
}
