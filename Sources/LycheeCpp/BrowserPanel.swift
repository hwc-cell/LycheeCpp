import SwiftUI
import WebKit

private struct WebSurface: NSViewRepresentable {
    let view: WKWebView
    func makeNSView(context: Context) -> WKWebView { view }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct BrowserPanel: View {
    let workspace: Workspace
    let browser: ReferenceBrowser
    let palette: EditorPalette
    let compact: Bool
    @FocusState private var typing: Bool
    @FocusState private var searching: Bool

    private var tab: WebTab { browser.current }
    private var saved: Bool { browser.bookmarks.contains { $0.url == tab.url } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                tabs
                icon("新建网页标签 ⌘T", "plus") { browser.newTab() }
                if !compact {
                    icon("切换宽度", workspace.browserExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                        workspace.browserExpanded.toggle()
                    }
                }
                icon("隐藏浏览器 ⌘Y", "xmark") { workspace.sidePanel = nil }
            }
            .padding(.horizontal, 7).frame(height: 38)
            navigation
            if tab.finding { findBar }
            Divider()
            if let message = tab.failure {
                VStack {
                    ContentUnavailableView("网页无法加载", systemImage: "wifi.exclamationmark", description: Text(message))
                    Button("重试") { navigate() }
                    Button("返回网页") { tab.failure = nil }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let web = tab.web {
                WebSurface(view: web).id(ObjectIdentifier(web))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onDisappear { web.pauseAllMediaPlayback(completionHandler: nil) }
            } else {
                home
            }
        }
        .background(palette.panel)
        .onAppear { typing = tab.web == nil || browser.addressFocus > 0 }
        .onChange(of: browser.addressFocus) { typing = true }
        .onChange(of: ObjectIdentifier(tab)) { typing = tab.web == nil }
        .alert("浏览器", isPresented: Binding(get: { browser.notice != nil }, set: { if !$0 { browser.notice = nil } })) {
            Button("好") { browser.notice = nil }
        } message: { Text(browser.notice ?? "") }
    }

    private func icon(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        ChromeIconButton(name, icon: symbol, palette: palette, size: 12, action: action)
    }

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(browser.tabs, id: \.self) { page in
                        HStack(spacing: 0) {
                            Button {
                                browser.current = page
                            } label: {
                                Label(page.title, systemImage: "globe")
                                    .font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    .frame(width: 120, alignment: .leading).padding(.leading, 8)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).help(page.title)
                            icon("关闭网页", "xmark") { browser.close(page) }
                        }
                        .background(page === tab ? palette.selected : Color.clear, in: .rect(cornerRadius: 7))
                        .id(page)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: tab, initial: true) { proxy.scrollTo(tab) }
        }
    }

    private var navigation: some View {
        @Bindable var page = tab
        return HStack(spacing: 1) {
            icon("后退", "chevron.left") { tab.web?.goBack() }.disabled(!tab.back)
            icon("前进", "chevron.right") { tab.web?.goForward() }.disabled(!tab.forward)
            icon(tab.loading ? "停止加载" : "刷新", tab.loading ? "xmark" : "arrow.clockwise") {
                if tab.loading { tab.web?.stopLoading() } else { tab.web?.reload() }
            }.disabled(tab.web == nil)
            TextField("搜索或输入网址", text: $page.address)
                .textFieldStyle(.plain).font(.system(size: 12)).focused($typing)
                .onSubmit(navigate)
                .padding(.horizontal, 9).frame(height: 28)
                .background(palette.editor, in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(typing ? palette.accent : palette.border) }
                .padding(.horizontal, 4)
            icon(saved ? "移除书签" : "添加书签", saved ? "star.fill" : "star") {
                if let link = tab.link { browser.toggleBookmark(link) }
            }.disabled(tab.url == nil)
            Menu {
                Button("在网页中查找 ⇧⌘F") { tab.finding = true }
                Menu("页面缩放 · \(Int((tab.zoom * 100).rounded()))%") {
                    Button("放大") { tab.zoom += 0.1 }.disabled(tab.zoom >= 2)
                    Button("缩小") { tab.zoom -= 0.1 }.disabled(tab.zoom <= 0.6)
                    Button("恢复原始大小") { tab.zoom = 1 }
                }
                Divider()
                Menu("书签") { links(browser.bookmarks) }
                Menu("最近访问") {
                    links(browser.history)
                    Divider()
                    Button("清空最近访问") { browser.clearHistory() }
                }
                Divider()
                Button("复制网址") {
                    if let url = tab.url {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url.absoluteString, forType: .string)
                    }
                }.disabled(tab.url == nil)
                Button("用默认浏览器打开") { if let url = tab.url { NSWorkspace.shared.open(url) } }
                    .disabled(tab.url == nil)
            } label: { Image(systemName: "ellipsis.circle").frame(width: 24) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("浏览器选项")
        }.padding(.horizontal, 7).padding(.bottom, 8)
    }

    @ViewBuilder private func links(_ items: [WebLink]) -> some View {
        if items.isEmpty { Text("暂无记录") }
        ForEach(items) { link in Button(String(link.title.prefix(45))) { tab.open(link.url) } }
    }

    private func navigate() {
        guard let url = WebLink.resolve(tab.address) else {
            browser.notice = "请输入搜索词或有效的 HTTP、HTTPS 网址。"
            return
        }
        typing = false
        tab.open(url)
    }

    private var findBar: some View {
        @Bindable var page = tab
        return HStack(spacing: 3) {
            TextField("查找网页内容", text: $page.query)
                .textFieldStyle(.roundedBorder).focused($searching)
                .onSubmit { tab.find() }.onAppear { searching = true }
                .onChange(of: tab.query) { tab.noMatch = false }
            if tab.noMatch { Text("未找到").font(.caption) }
            icon("上一处", "chevron.up") { tab.find(backwards: true) }
            icon("下一处", "chevron.down") { tab.find() }
            icon("结束查找", "xmark") {
                tab.finding = false
                tab.query = ""
                tab.find()
            }
        }.padding(.horizontal, 10).padding(.bottom, 7)
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("练习与参考").font(.title2.weight(.semibold))
                Text("在地址栏输入网址，或使用 Bing 搜索。").font(.callout).foregroundStyle(palette.muted)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 8) {
                    shortcut("洛谷", "mountain.2", "https://www.luogu.com.cn/problem/list")
                    shortcut("CSES", "square.grid.2x2", "https://cses.fi/problemset/")
                    shortcut("力扣", "chevron.left.forwardslash.chevron.right", "https://leetcode.cn/problemset/")
                    shortcut("cppreference", "book", "https://en.cppreference.com/w/cpp/")
                }.padding(.vertical, 10)
                if !browser.bookmarks.isEmpty {
                    Text("书签").font(.headline)
                    ForEach(browser.bookmarks) { item in
                        HStack {
                            Button { tab.open(item.url) } label: {
                                VStack(alignment: .leading) {
                                    Text(item.title).lineLimit(1)
                                    Text(item.url.host ?? "").font(.caption).foregroundStyle(palette.muted)
                                }
                            }.buttonStyle(.plain)
                            Spacer()
                            icon("移除书签", "star.fill") { browser.toggleBookmark(item) }
                        }
                    }
                }
            }.frame(maxWidth: 570, alignment: .leading).padding(22)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.editor)
    }

    private func shortcut(_ name: String, _ symbol: String, _ url: String) -> some View {
        Button { if let target = URL(string: url) { tab.open(target) } } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(palette.accent)
                Text(name).font(.system(size: 12, weight: .medium))
            }.frame(maxWidth: .infinity).frame(height: 46)
                .background(palette.panel, in: .rect(cornerRadius: 9))
                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(palette.border) }
        }.buttonStyle(.plain)
    }
}
