import AppKit
import SwiftUI

@main
enum LycheeCpp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation {
    private let filesID = NSToolbarItem.Identifier("LycheeCpp.Files")
    private let browserID = NSToolbarItem.Identifier("LycheeCpp.Browser")
    private let chatID = NSToolbarItem.Identifier("LycheeCpp.Chat")
    private let controlsID = NSToolbarItem.Identifier("LycheeCpp.Controls")
    private let workspace = Workspace()
    private var window: NSWindow?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = workspace.theme.appearance
        workspace.dockIcon.apply()
        installMenu()
        workspace.presentFirstLaunchIfNeeded()
        let mainWindow = WorkspaceWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 690),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        mainWindow.title = "LycheeCpp"
        let toolbar = NSToolbar(identifier: "LycheeCpp.Toolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        mainWindow.toolbar = toolbar
        mainWindow.toolbarStyle = .unified
        mainWindow.titlebarSeparatorStyle = .none
        mainWindow.isReleasedWhenClosed = false
        mainWindow.contentMinSize = NSSize(width: 690, height: 455)
        mainWindow.contentView = NSHostingView(rootView: WorkspaceView(
            workspace: workspace,
            openSettings: { [weak self] in self?.showPreferences() },
            updateTitle: { [weak mainWindow] title in mainWindow?.title = title }
        ))
        mainWindow.setFrameAutosaveName("LycheeCpp.Main")
        if !mainWindow.setFrameUsingName("LycheeCpp.Main") { mainWindow.center() }
        mainWindow.delegate = self
        window = mainWindow
        mainWindow.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [filesID, .flexibleSpace, browserID, chatID, controlsID]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        switch id {
        case filesID:
            item.isNavigational = true
            item.label = "文件"
            item.view = NSHostingView(rootView: FileControls(workspace: workspace))
        case browserID:
            item.label = "浏览器"
            item.toolTip = "浏览器 ⌘Y"
            item.image = NSImage(systemSymbolName: "globe", accessibilityDescription: "浏览器")
            item.target = self
            item.action = #selector(toggleBrowser)
            item.visibilityPriority = .low
        case chatID:
            item.label = "AI 对话"
            item.toolTip = "AI 对话 ⌘J"
            item.image = NSImage(systemSymbolName: "bubble.left.and.text.bubble.right", accessibilityDescription: "AI 对话")
            item.target = self
            item.action = #selector(toggleChat)
            item.visibilityPriority = .low
        case controlsID:
            item.visibilityPriority = .high
            item.label = "显示与编译"
            item.view = NSHostingView(rootView: WorkspaceToolbar(workspace: workspace))
        default:
            return nil
        }
        return item
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        workspace.open(urls)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard workspace.confirmClosingAll() else { return .terminateCancel }
        workspace.chat.close()
        workspace.terminal.close()
        guard workspace.runner.isBusy else { return .terminateNow }
        workspace.runner.stop()
        Task {
            while workspace.runner.isBusy { try? await Task.sleep(for: .milliseconds(50)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    private func installMenu() {
        let main = NSMenu()
        NSApp.mainMenu = main
        let app = addMenu("LycheeCpp", to: main)
        add("关于 LycheeCpp", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), to: app, target: NSApp)
        app.addItem(.separator())
        add("设置…", action: #selector(showPreferences), key: ",", to: app, target: self)
        app.addItem(.separator())
        add("隐藏 LycheeCpp", action: #selector(NSApplication.hide(_:)), key: "h", to: app, target: NSApp)
        add("退出 LycheeCpp", action: #selector(NSApplication.terminate(_:)), key: "q", to: app, target: NSApp)
        let file = addMenu("文件", to: main)
        add("新建文件", action: #selector(newFile), key: "n", to: file, target: self)
        let templates = addMenu("从模板新建", to: file)
        for template in SourceTemplate.allCases {
            add(template.rawValue, action: #selector(newFromTemplate(_:)), to: templates, target: self)
                .representedObject = template.rawValue
        }
        add("打开…", action: #selector(openFile), key: "o", to: file, target: self)
        file.addItem(.separator())
        add("保存", action: #selector(saveFile), key: "s", to: file, target: self)
        add("另存为…", action: #selector(saveFileAs), key: "S", to: file, target: self)
        file.addItem(.separator())
        add("关闭标签", action: #selector(closeFile), key: "w", to: file, target: self)

        let edit = addMenu("编辑", to: main)
        add("撤销", action: Selector(("undo:")), key: "z", to: edit)
        add("重做", action: Selector(("redo:")), key: "Z", to: edit)
        edit.addItem(.separator())
        add("剪切", action: #selector(NSText.cut(_:)), key: "x", to: edit)
        add("复制", action: #selector(NSText.copy(_:)), key: "c", to: edit)
        add("粘贴", action: #selector(NSText.paste(_:)), key: "v", to: edit)
        add("全选", action: #selector(NSText.selectAll(_:)), key: "a", to: edit)
        edit.addItem(.separator())
        add("切换行注释", action: #selector(CodeTextView.toggleComment(_:)), key: "/", to: edit)
        add("向下复制行", action: #selector(CodeTextView.duplicateLines(_:)), key: "d", to: edit)
        add("增加缩进", action: #selector(CodeTextView.shiftRight(_:)), key: "]", to: edit)
        add("减少缩进", action: #selector(CodeTextView.shiftLeft(_:)), key: "[", to: edit)
        add("上移行", action: #selector(CodeTextView.moveLinesUp(_:)), key: "\u{f700}", to: edit)
            .keyEquivalentModifierMask = [.option, .command]
        add("下移行", action: #selector(CodeTextView.moveLinesDown(_:)), key: "\u{f701}", to: edit)
            .keyEquivalentModifierMask = [.option, .command]
        edit.addItem(.separator())
        let find = add("查找…", action: #selector(NSTextView.performFindPanelAction(_:)), key: "f", to: edit)
        find.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        add("转到行…", action: #selector(goToLine), key: "l", to: edit, target: self)
        let complete = add("显示代码补全", action: #selector(NSTextView.complete(_:)), key: "\u{1b}", to: edit)
        complete.keyEquivalentModifierMask = [.option]

        let view = addMenu("显示", to: main)
        let appearance = addMenu("主题", to: view)
        for theme in AppTheme.allCases {
            let item = add(theme.title, action: #selector(setTheme(_:)), to: appearance, target: self)
            item.representedObject = theme.rawValue
        }
        view.addItem(.separator())
        add("放大编辑器字体", action: #selector(enlargeFont), key: "+", to: view, target: self)
        add("缩小编辑器字体", action: #selector(shrinkFont), key: "-", to: view, target: self)
        add("重置编辑器字体", action: #selector(resetFont), key: "0", to: view, target: self)
        view.addItem(.separator())
        let terminal = add("显示或隐藏终端", action: #selector(toggleTerminal), key: "`", to: view, target: self)
        terminal.keyEquivalentModifierMask = [.control]
        let fullScreen = add("进入或退出全屏", action: #selector(NSWindow.toggleFullScreen(_:)), key: "f", to: view)
        fullScreen.keyEquivalentModifierMask = [.command, .control]

        let browser = addMenu("浏览器", to: main)
        add("显示或隐藏浏览器", action: #selector(toggleBrowser), key: "y", to: browser, target: self)
        add("新建网页标签", action: #selector(newWebTab), key: "t", to: browser, target: self)
        add("聚焦地址栏", action: #selector(focusAddress), key: "L", to: browser, target: self)
        add("在网页中查找", action: #selector(findInPage), key: "F", to: browser, target: self)
        let chat = addMenu("AI 对话", to: main)
        add("显示或隐藏对话", action: #selector(toggleChat), key: "j", to: chat, target: self)
        add("将选区附到对话", action: #selector(attachCode), key: "J", to: chat, target: self)
        add("新建对话", action: #selector(newChat), key: "N", to: chat, target: self)

        let build = addMenu("运行", to: main)
        add("编译", action: #selector(buildFile), key: "b", to: build, target: self)
        add("编译并运行", action: #selector(runFile), key: "r", to: build, target: self)
        add("显示程序输入", action: #selector(showProgramInput), to: build, target: self)
        add("停止", action: #selector(stopRun), key: ".", to: build, target: self)

        let windows = addMenu("窗口", to: main)
        add("最小化", action: #selector(NSWindow.performMiniaturize(_:)), key: "m", to: windows)
        NSApp.windowsMenu = windows
        let help = addMenu("帮助", to: main)
        add("欢迎使用 LycheeCpp", action: #selector(showWelcome), to: help, target: self)
    }

    private func addMenu(_ title: String, to container: NSMenu) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        item.submenu = menu
        container.addItem(item)
        return menu
    }

    @discardableResult
    private func add(_ title: String, action: Selector, key: String = "", to menu: NSMenu,
                     target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target
        menu.addItem(item)
        return item
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(setTheme(_:)):
            item.state = (item.representedObject as? String) == workspace.theme.rawValue ? .on : .off
            return true
        case #selector(closeFile):
            let closingWeb = shouldCloseWebTab
            item.title = closingWeb ? "关闭网页标签" : "关闭标签"
            return closingWeb || settingsWindow?.isKeyWindow == true || workspace.activeFile != nil
        case #selector(goToLine), #selector(saveFile), #selector(saveFileAs):
            return workspace.activeFile != nil && settingsWindow?.isKeyWindow != true
        case #selector(runFile), #selector(buildFile):
            return workspace.activeFile?.isRunnable == true && !workspace.runner.isBusy && settingsWindow?.isKeyWindow != true
        case #selector(showProgramInput):
            return workspace.runner.acceptsInput
        case #selector(stopRun):
            return workspace.runner.isBusy
        default:
            return true
        }
    }

    @objc private func setTheme(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String, let theme = AppTheme(rawValue: name) {
            workspace.theme = theme
        }
    }
    @objc private func showPreferences() {
        if settingsWindow == nil {
            let preferences = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 550, height: 458),
                styleMask: [.titled, .closable], backing: .buffered, defer: false
            )
            preferences.title = "LycheeCpp 设置"
            preferences.isReleasedWhenClosed = false
            preferences.contentView = NSHostingView(rootView: PreferencesView(workspace: workspace))
            preferences.center()
            settingsWindow = preferences
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    @objc private func showWelcome() {
        window?.makeKeyAndOrderFront(nil)
        workspace.showsWelcome = true
    }

    @objc private func toggleBrowser() {
        workspace.sidePanel = workspace.sidePanel == .browser ? nil : .browser
    }

    @objc private func newWebTab() {
        if workspace.sidePanel == .browser || workspace.browser.current.url != nil {
            workspace.browser.newTab()
        }
        focusAddress()
    }

    @objc private func focusAddress() {
        workspace.sidePanel = .browser
        workspace.browser.addressFocus += 1
    }

    @objc private func findInPage() {
        workspace.sidePanel = .browser
        workspace.browser.current.finding = true
    }

    @objc private func toggleChat() {
        window?.makeKeyAndOrderFront(nil)
        workspace.showsChat.toggle()
    }
    @objc private func attachCode() { workspace.attachSelection() }
    @objc private func newChat() {
        workspace.showsChat = true
        workspace.chat.newChat()
    }

    @objc private func toggleTerminal() { workspace.toggleTerminal() }
    @objc private func goToLine() { workspace.showsGoToLine = true }
    @objc private func newFromTemplate(_ item: NSMenuItem) {
        guard let name = item.representedObject as? String, let template = SourceTemplate(rawValue: name) else { return }
        workspace.newFile(template: template)
    }

    @objc private func newFile() { workspace.newFile() }
    @objc private func openFile() { workspace.openFiles() }
    @objc private func saveFile() { workspace.saveActive() }
    @objc private func saveFileAs() { workspace.saveActive(choosingLocation: true) }
    private var shouldCloseWebTab: Bool {
        guard workspace.sidePanel == .browser, settingsWindow?.isKeyWindow != true else { return false }
        // During focus transitions, protect the source tab unless its editor clearly owns focus.
        if workspace.editorCovered || window?.isKeyWindow != true { return true }
        guard let editor = workspace.activeFile?.editor else { return true }
        return window?.firstResponder !== editor
    }

    @objc private func closeFile() {
        if shouldCloseWebTab {
            workspace.browser.close(workspace.browser.current)
            return
        }
        if let settingsWindow, settingsWindow.isKeyWindow {
            settingsWindow.performClose(nil)
            return
        }
        if let file = workspace.activeFile { workspace.close(file) }
    }
    @objc private func enlargeFont() { workspace.preferences.fontSize = min(30, workspace.preferences.fontSize + 1) }
    @objc private func shrinkFont() { workspace.preferences.fontSize = max(9, workspace.preferences.fontSize - 1) }
    @objc private func resetFont() { workspace.preferences.fontSize = 15 }
    @objc private func buildFile() { workspace.build(run: false) }
    @objc private func runFile() { workspace.build(run: true) }
    @objc private func showProgramInput() {
        workspace.showsConsole = true
        workspace.bottomPanel = .output
        workspace.runner.showInput()
    }
    @objc private func stopRun() { workspace.runner.stop() }
}
