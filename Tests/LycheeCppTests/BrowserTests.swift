import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct BrowserTests {
    @Test func addressAndSearch() throws {
        #expect(WebLink.resolve(" cses.fi/problemset/ ")?.absoluteString == "https://cses.fi/problemset/")
        #expect(WebLink.resolve("https://example.org:8080/a?q=2")?.port == 8080)
        #expect(WebLink.resolve("file:///etc/hosts") == nil)
        #expect(WebLink.resolve("https://user:password@example.org") == nil)
        #expect(WebLink.resolve("  ") == nil)
        let result = try #require(WebLink.resolve("C++ vector 中文 & sort"))
        #expect(result.absoluteString.contains("C%2B%2B"))
        #expect(URLComponents(url: result, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == "C++ vector 中文 & sort")
    }

    @Test func tabsAreLazyAndBounded() {
        let browser = ReferenceBrowser()
        let first = browser.current
        for _ in 0..<7 { browser.newTab() }
        #expect(browser.tabs.count == 6)
        #expect(browser.tabs.allSatisfy { $0.web == nil })
        browser.close(first)
        #expect(browser.tabs.count == 5)
        for page in browser.tabs { browser.close(page) }
        #expect(browser.tabs.count == 1)
        #expect(browser.current === browser.tabs.first)
    }

    @Test func onlyBookmarksPersist() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let browser = ReferenceBrowser(defaults: defaults)
        let item = WebLink(title: "CSES", url: try #require(WebLink.resolve("cses.fi")))
        browser.visit(item)
        browser.visit(item)
        #expect(browser.history.count == 1)
        browser.toggleBookmark(item)
        let next = ReferenceBrowser(defaults: defaults)
        #expect(next.history.isEmpty)
        #expect(next.bookmarks.first?.url == item.url)
        next.toggleBookmark(item)
        #expect(ReferenceBrowser(defaults: defaults).bookmarks.isEmpty)
    }
}
