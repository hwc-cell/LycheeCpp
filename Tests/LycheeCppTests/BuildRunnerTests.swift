import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct BuildRunnerTests {
    @Test func runsFileWithSpacesAndReadsStandardInput() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LycheeCpp test \(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let header = folder.appendingPathComponent("message.h")
        try "#define PREFIX \"收到 \"".write(to: header, atomically: true, encoding: .utf8)
        let source = folder.appendingPathComponent("hello world.cpp")
        try """
        #include <iostream>
        #include "message.h"
        int main() {
            std::string name;
            std::cin >> name;
            std::cout << PREFIX << name;
        }
        """.write(to: source, atomically: true, encoding: .utf8)

        let runner = BuildRunner()
        runner.start(source: "", url: source, name: source.lastPathComponent,
                     standard: "c++20", input: "Lychee\n", run: true)
        await waitForEnd(runner)
        #expect(runner.phase == .success)
        #expect(runner.output.contains("收到 Lychee"))
    }

    @Test func reportsCompilerErrorsWithoutRunning() async {
        let runner = BuildRunner()
        runner.start(source: "int main() { invalid_name; }", url: nil, name: "broken.cpp",
                     standard: "c++17", input: "", run: true)
        await waitForEnd(runner)
        #expect(runner.phase == .failed)
        #expect(runner.output.contains("invalid_name"))
        #expect(!runner.output.contains("› 运行"))
    }

    @Test func stopsAProgramAndCanBuildAgain() async {
        let runner = BuildRunner()
        runner.start(source: "#include <unistd.h>\nint main() { for (;;) pause(); }", url: nil,
                     name: "wait.cpp", standard: "c++23", input: "", run: true)
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(15))
        while runner.phase == .compiling && clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(40))
        }
        #expect(runner.phase == .running)
        runner.stop()
        await waitForEnd(runner)
        #expect(runner.phase == .stopped)

        runner.start(source: "int main() { return 0; }", url: nil,
                     name: "build.cpp", standard: "c++20", input: "", run: false)
        await waitForEnd(runner)
        #expect(runner.phase == .success)
        #expect(!runner.output.contains("› 运行"))
    }

    private func waitForEnd(_ runner: BuildRunner) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(15))
        while runner.isBusy && clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(40))
        }
        if runner.isBusy {
            runner.stop()
            Issue.record("Build or run timed out")
        }
    }
}
