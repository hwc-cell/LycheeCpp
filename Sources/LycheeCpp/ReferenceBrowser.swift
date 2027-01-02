import Observation
import WebKit

struct WebLink: Codable, Identifiable {
    let title: String
    let url: URL
    var id: URL { url }

    static func allowed(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") &&
            url.host?.isEmpty == false && url.user == nil && url.password == nil
    }

    static func resolve(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let host = text.prefix { !"/:?#".contains($0) }
        if text.contains("://") && !text.contains(" ") {
            guard let url = URL(string: text), allowed(url) else { return nil }
            return url
        }
        if !text.contains(where: \.isWhitespace), host.contains(".") || host == "localhost" {
            guard let url = URL(string: "https://" + text), allowed(url) else { return nil }
            return url
        }
        var search = URLComponents(string: "https://www.bing.com/search")!
        search.queryItems = [URLQueryItem(name: "q", value: text)]
        search.percentEncodedQuery = search.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return search.url
    }
}

@Observable
final class ReferenceBrowser {
    private let defaults: UserDefaults
    private static let key = "webBookmarks"
    private(set) var bookmarks: [WebLink]
    private(set) var history: [WebLink] = []
    private(set) var tabs: [WebTab]
    var current: WebTab
    var addressFocus = 0
    var notice: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let links = try? JSONDecoder().decode([WebLink].self, from: defaults.data(forKey: Self.key) ?? Data())
        bookmarks = links?.filter { WebLink.allowed($0.url) } ?? []
        let tab = WebTab()
        tabs = [tab]
        current = tab
        tab.browser = self
    }

    func newTab(_ url: URL? = nil) {
        guard tabs.count < 6 else {
            notice = "最多同时打开 6 个网页，请先关闭一个标签。"
            return
        }
        let tab = WebTab()
        tab.browser = self
        tabs.append(tab)
        current = tab
        if let url { tab.open(url) }
    }

    func close(_ tab: WebTab) {
        guard let i = tabs.firstIndex(where: { $0 === tab }) else { return }
        tab.web?.stopLoading()
        tabs.remove(at: i)
        if tabs.isEmpty { newTab() }
        else if current === tab { current = tabs[min(i, tabs.count - 1)] }
    }

    func visit(_ link: WebLink) {
        history.removeAll { $0.url == link.url }
        history.insert(link, at: 0)
        if history.count > 80 { history.removeLast() }
    }

    func clearHistory() { history.removeAll() }

    func toggleBookmark(_ link: WebLink) {
        guard WebLink.allowed(link.url) else { return }
        if bookmarks.contains(where: { $0.url == link.url }) {
            bookmarks.removeAll { $0.url == link.url }
        } else {
            bookmarks.insert(link, at: 0)
        }
        defaults.set(try? JSONEncoder().encode(bookmarks), forKey: Self.key)
    }
}

@Observable
final class WebTab: NSObject, WKNavigationDelegate, WKUIDelegate {
    weak var browser: ReferenceBrowser?
    private(set) var web: WKWebView?
    private(set) var url: URL?
    var title = "新标签页"
    var address = ""
    var finding = false
    var query = ""
    var noMatch = false
    var failure: String?
    var loading = false
    var back = false
    var forward = false
    var zoom: CGFloat = 1 { didSet { web?.pageZoom = zoom } }
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    var link: WebLink? { url.map { WebLink(title: title, url: $0) } }

    func open(_ target: URL) {
        guard WebLink.allowed(target) else { return }
        if web == nil {
            let view = WKWebView()
            view.navigationDelegate = self
            view.uiDelegate = self
            view.allowsBackForwardNavigationGestures = true
            view.pageZoom = zoom
            web = view
            observations = [
                observeWeb(view, \.url), observeWeb(view, \.title), observeWeb(view, \.canGoBack),
                observeWeb(view, \.canGoForward), observeWeb(view, \.isLoading)
            ]
        }
        failure = nil
        address = target.absoluteString
        web?.load(URLRequest(url: target))
    }

    private func observeWeb<T>(_ view: WKWebView, _ key: KeyPath<WKWebView, T>) -> NSKeyValueObservation {
        view.observe(key) { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func refresh() {
        guard let web else { return }
        if let location = web.url, WebLink.allowed(location), location != url {
            url = location
            address = location.absoluteString
        }
        title = web.title?.isEmpty == false ? web.title! : url?.host ?? "新标签页"
        loading = web.isLoading
        back = web.canGoBack
        forward = web.canGoForward
    }

    func find(backwards: Bool = false) {
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.wraps = true
        config.caseSensitive = false
        web?.find(query, configuration: config) { [weak self] result in
            self?.noMatch = !result.matchFound
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url, WebLink.allowed(target) else { return .cancel }
        return .allow
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.navigationType == .linkActivated, let target = action.request.url, WebLink.allowed(target) {
            browser?.newTab(target)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failure = nil
        noMatch = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refresh()
        if let link { browser?.visit(link) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failure = error.localizedDescription }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        failure = "网页进程已退出，请重新加载。"
    }
}
