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

private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let workspace = Workspace()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenu()
        let mainWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 690),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        mainWindow.title = "LycheeCpp"
        mainWindow.titleVisibility = .hidden
        mainWindow.titlebarAppearsTransparent = true
        mainWindow.appearance = NSAppearance(named: .darkAqua)
        mainWindow.isMovableByWindowBackground = true
        mainWindow.isReleasedWhenClosed = false
        mainWindow.contentMinSize = NSSize(width: 690, height: 455)
        mainWindow.contentView = NSHostingView(rootView: WorkspaceView(workspace: workspace))
        mainWindow.setFrameAutosaveName("LycheeCpp.Main")
        if !mainWindow.setFrameUsingName("LycheeCpp.Main") { mainWindow.center() }
        mainWindow.delegate = self
        window = mainWindow
        mainWindow.makeKeyAndOrderFront(nil)
        NSApp.activate()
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
        add("隐藏 LycheeCpp", action: #selector(NSApplication.hide(_:)), key: "h", to: app, target: NSApp)
        add("退出 LycheeCpp", action: #selector(NSApplication.terminate(_:)), key: "q", to: app, target: NSApp)
        let file = addMenu("文件", to: main)
        add("新建文件", action: #selector(newFile), key: "n", to: file, target: self)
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
        let find = add("查找…", action: #selector(NSTextView.performFindPanelAction(_:)), key: "f", to: edit)
        find.tag = Int(NSFindPanelAction.showFindPanel.rawValue)

        let view = addMenu("显示", to: main)
        add("放大编辑器字体", action: #selector(enlargeFont), key: "+", to: view, target: self)
        add("缩小编辑器字体", action: #selector(shrinkFont), key: "-", to: view, target: self)
        add("重置编辑器字体", action: #selector(resetFont), key: "0", to: view, target: self)
        view.addItem(.separator())
        let fullScreen = add("进入或退出全屏", action: #selector(NSWindow.toggleFullScreen(_:)), key: "f", to: view)
        fullScreen.keyEquivalentModifierMask = [.command, .control]

        let build = addMenu("运行", to: main)
        add("编译", action: #selector(buildFile), key: "b", to: build, target: self)
        add("编译并运行", action: #selector(runFile), key: "r", to: build, target: self)
        add("停止", action: #selector(stopRun), key: ".", to: build, target: self)

        let windows = addMenu("窗口", to: main)
        add("最小化", action: #selector(NSWindow.performMiniaturize(_:)), key: "m", to: windows)
        NSApp.windowsMenu = windows
    }

    private func addMenu(_ title: String, to container: NSMenu) -> NSMenu {
        let item = NSMenuItem()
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

    @objc private func newFile() { workspace.newFile() }
    @objc private func openFile() { workspace.openFiles() }
    @objc private func saveFile() { workspace.saveActive() }
    @objc private func saveFileAs() { workspace.saveActive(choosingLocation: true) }
    @objc private func closeFile() {
        if let file = workspace.activeFile { workspace.close(file) }
    }
    @objc private func enlargeFont() { workspace.fontSize = min(30, workspace.fontSize + 1) }
    @objc private func shrinkFont() { workspace.fontSize = max(9, workspace.fontSize - 1) }
    @objc private func resetFont() { workspace.fontSize = 15 }
    @objc private func buildFile() { workspace.build(run: false) }
    @objc private func runFile() { workspace.build(run: true) }
    @objc private func stopRun() { workspace.runner.stop() }
}
