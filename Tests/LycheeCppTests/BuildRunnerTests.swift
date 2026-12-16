import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct BuildRunnerTests {
    @Test func runsFileWithSpacesAndUsesItsLaunchConfiguration() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LycheeCpp test \(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let header = folder.appendingPathComponent("message.h")
        try "#define PREFIX \"收到 \"".write(to: header, atomically: true, encoding: .utf8)
        let workingDirectory = folder.appendingPathComponent("custom run folder")
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: false)
        let source = folder.appendingPathComponent("hello world.cpp")
        try """
        #include <filesystem>
        #include <iostream>
        #include "message.h"
        int main(int argc, char** argv) {
            std::string name;
            std::cin >> name;
            if (argc != 2) { return 9; }
            std::cout << PREFIX << name << " | " << argv[1] << " | "
                      << std::filesystem::current_path().filename().string();
        }
        """.write(to: source, atomically: true, encoding: .utf8)

        let runner = BuildRunner()
        let configuration = RunConfiguration(
            arguments: "first argument with spaces", standardInput: "Lychee\n",
            workingDirectory: workingDirectory
        )
        runner.start(source: "", url: source, name: source.lastPathComponent,
                     standard: "c++20", configuration: configuration, run: true)
        await waitForEnd(runner)
        #expect(runner.phase == .success)
        #expect(runner.output.contains("收到 Lychee | first argument with spaces | custom run folder"))
    }

    @Test func reportsCompilerErrorsWithoutRunning() async {
        let runner = BuildRunner()
        runner.start(source: "int main() { invalid_name; }", url: nil, name: "broken.cpp",
                     standard: "c++17", configuration: RunConfiguration(), run: true)
        await waitForEnd(runner)
        #expect(runner.phase == .failed)
        #expect(runner.output.contains("invalid_name"))
        #expect(!runner.output.contains("› 运行"))
        #expect(runner.diagnostics.count == 1)
        #expect(runner.diagnostics.first?.severity == .error)
        #expect(runner.diagnostics.first?.location?.url.resolvingSymlinksInPath()
            == runner.compiledSourceURL?.resolvingSymlinksInPath())
        #expect(runner.diagnostics.first?.location?.position == EditorPosition(line: 1, column: 14, columnUnit: .utf8Byte))
    }

    @Test func reportsDiagnosticsInAnIncludedHeader() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LycheeCpp diagnostics \(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let header = folder.appendingPathComponent("bad: header.h")
        let source = folder.appendingPathComponent("main.cpp")
        try "inline int g() { return missing; }".write(to: header, atomically: true, encoding: .utf8)
        try "#include \"bad: header.h\"\nint main() { return g(); }"
            .write(to: source, atomically: true, encoding: .utf8)

        let runner = BuildRunner()
        runner.start(source: "", url: source, name: source.lastPathComponent,
                     standard: "c++20", configuration: RunConfiguration(), run: false)
        await waitForEnd(runner)

        let location = try #require(runner.diagnostics.first?.location)
        #expect(runner.phase == .failed)
        #expect(location.url.resolvingSymlinksInPath() == header.resolvingSymlinksInPath())
        #expect(location.position == EditorPosition(line: 1, column: 25, columnUnit: .utf8Byte))
    }

    @Test func stopsAProgramAndCanBuildAgain() async {
        let runner = BuildRunner()
        runner.start(source: "#include <unistd.h>\nint main() { for (;;) pause(); }", url: nil,
                     name: "wait.cpp", standard: "c++23", configuration: RunConfiguration(), run: true)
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
                     name: "build.cpp", standard: "c++20", configuration: RunConfiguration(), run: false)
        await waitForEnd(runner)
        #expect(runner.phase == .success)
        #expect(!runner.output.contains("› 运行"))
    }

    @Test func appliesWarningPolicyAndOptimization() async {
        let runner = BuildRunner()
        let options = BuildOptions(optimization: .speed, extraWarnings: true, warningsAsErrors: true)
        runner.start(source: "int main() { int unused; return 0; }", url: nil, name: "warnings.cpp",
                     standard: "c++20", configuration: RunConfiguration(), options: options, run: false)
        await waitForEnd(runner)
        #expect(runner.phase == .failed)
        #expect(runner.output.contains("-O2 -Wall -Wextra -Werror"))
        #expect(runner.diagnostics.contains { $0.severity == .error && $0.message.contains("unused") })
    }

    @Test func offersStreamFixOnlyForUnchangedSourceAtReportedLocations() async throws {
        let workspace = Workspace()
        let file = try #require(workspace.activeFile)
        file.text = """
        #include <iostream>
        int main() {
            int a;
            cin >> a; // cout
            cout << a;
            return 0;
        }
        """
        workspace.build(run: false)
        await waitForEnd(workspace.runner)
        let fix = try #require(workspace.streamFix)
        #expect(fix.names == "cin、cout")
        let fixed = (file.text as NSString).replacingCharacters(in: fix.range, with: fix.replacement)
        #expect(fixed.contains("std::cin >> a; // cout\n    std::cout << a;"))
        file.text = fixed
        #expect(workspace.streamFix == nil)
        workspace.build(run: false)
        await waitForEnd(workspace.runner)
        #expect(workspace.runner.phase == .success)
    }

    @Test func outputOnlyProgramNeverRevealsInput() async throws {
        let runner = BuildRunner()
        try await startInteractive(runner, source: """
            #include <cstdio>
            #include <unistd.h>
            int main() {
                puts("cin >> a");
                fflush(stdout);
                usleep(450000);
            }
            """)
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while runner.isBusy && ContinuousClock.now < deadline {
            #expect(!runner.showsInput)
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(runner.phase == .success)
        #expect(runner.output.contains("cin >> a"))
    }

    @Test func emptyPresetWaitsForCinAndEchoesEnteredNumber() async throws {
        let runner = BuildRunner()
        let source = """
        #include <iostream>
        using namespace std;
        int main() {
            int a;
            cin >> a;
            cout << a;
            return 0;
        }
        """
        try await startInteractive(runner, source: source)
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !runner.showsInput && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(runner.showsInput)
        runner.inputLine = "78521"
        runner.sendLine()
        await waitForEnd(runner)
        #expect(runner.phase == .success)
        #expect(runner.output.contains("\n78521\n"))
        #expect(!runner.acceptsInput)
    }

    @Test func interactiveInputHandlesMultipleLinesAndEndOfFile() async throws {
        let runner = BuildRunner()
        try await startInteractive(runner, source: """
            #include <iostream>
            #include <string>
            int main() {
                std::string line;
                while (std::getline(std::cin, line)) std::cout << "[" << line << "]";
            }
            """)
        for line in ["荔枝 123", "", "next"] {
            runner.inputLine = line
            runner.sendLine()
        }
        runner.endInput()
        await waitForEnd(runner)
        #expect(runner.output.contains("[荔枝 123][][next]"))
        #expect(runner.phase == .success)
    }

    @Test func stoppingBlockedInputDiscardsUnsentData() async throws {
        let runner = BuildRunner()
        try await startInteractive(runner, source: "#include <unistd.h>\nint main() { pause(); }")
        runner.inputLine = String(repeating: "x", count: 500_000)
        runner.sendLine()
        runner.stop()
        await waitForEnd(runner)
        #expect(runner.phase == .stopped)
        #expect(!runner.acceptsInput)
        #expect(!runner.sendingInput)
        #expect(runner.inputLine.isEmpty)
    }

    @Test func runsBundledTemplates() async {
        let runner = BuildRunner()
        for (template, input, expected) in [
            (SourceTemplate.basic, "", "Hello, world!"),
            (.contest, "2\n2 5\n4 7\n", "7\n11"),
            (.sort, "9 1 -5 3\n", "-5 1 3 9")
        ] {
            runner.start(source: template.code, url: nil, name: "example.cpp", standard: "c++17",
                         configuration: RunConfiguration(standardInput: input), run: true)
            await waitForEnd(runner)
            #expect(runner.phase == .success)
            #expect(runner.output.contains(expected))
        }
    }

    private func startInteractive(_ runner: BuildRunner, source: String) async throws {
        runner.start(source: source, url: nil, name: "main.cpp", standard: "c++20",
                     configuration: RunConfiguration(), run: true)
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(15))
        while runner.phase == .compiling && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(40))
        }
        try #require(runner.acceptsInput)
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
