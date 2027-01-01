import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct WelcomeTests {
    @Test func firstLaunchOnlyCountsAfterPresentation() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = Workspace()
        first.presentFirstLaunchIfNeeded(defaults: defaults)
        #expect(first.showsWelcome)
        let next = Workspace()
        next.presentFirstLaunchIfNeeded(defaults: defaults)
        #expect(next.showsWelcome)
        next.welcomeAppeared(defaults: defaults)
        let later = Workspace()
        later.presentFirstLaunchIfNeeded(defaults: defaults)
        #expect(!later.showsWelcome)
    }

    @Test func openingDocumentTakesPriority() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let workspace = Workspace()
        workspace.presentFirstLaunchIfNeeded(defaults: defaults)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).cpp")
        try "int main() {}".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        workspace.open([url])
        #expect(!workspace.showsWelcome)
        workspace.presentFirstLaunchIfNeeded(defaults: defaults)
        #expect(!workspace.showsWelcome)
    }
}
