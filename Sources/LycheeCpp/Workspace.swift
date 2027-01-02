import AppKit
import Observation
import UniformTypeIdentifiers

@Observable
final class SourceFile: Identifiable {
    let id = UUID()
    var url: URL?
    let untitledName: String
    var text: String
    var runConfiguration = RunConfiguration()
    @ObservationIgnored weak var editor: CodeTextView?
    private var savedText: String
    private var savedTarget: URL?
    private var hasBOM = false
    private static let bom = Data([0xEF, 0xBB, 0xBF])

    struct DiskConflict: LocalizedError {
        var errorDescription: String? {
            "文件已在其他位置被修改、移动或删除。请用「文件 → 另存为」保留编辑内容，或关闭后重新打开磁盘上的版本。"
        }
    }

    var name: String { url?.lastPathComponent ?? untitledName }
    var isEdited: Bool { !text.utf8.elementsEqual(savedText.utf8) }
    var isRunnable: Bool {
        ["cpp", "cc", "cxx", "c++"].contains((name as NSString).pathExtension.lowercased())
    }

    init(name: String, url: URL? = nil, text: String = "") {
        self.untitledName = name
        self.url = url
        self.text = text
        self.savedText = text
        self.savedTarget = url?.resolvingSymlinksInPath()
    }

    convenience init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        let hasBOM = data.starts(with: Self.bom)
        let bytes = data.dropFirst(hasBOM ? Self.bom.count : 0)
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        self.init(name: url.lastPathComponent, url: url, text: text)
        self.hasBOM = hasBOM
    }

    func checkDiskVersion() throws {
        guard let url, let savedTarget else { return }
        guard url.resolvingSymlinksInPath() == savedTarget,
              let data = try? Data(contentsOf: savedTarget),
              data.starts(with: Self.bom) == hasBOM,
              data.dropFirst(hasBOM ? Self.bom.count : 0).elementsEqual(savedText.utf8) else {
            throw DiskConflict()
        }
    }

    func save(to destination: URL) throws {
        let target = destination.resolvingSymlinksInPath()
        if destination == url || target == savedTarget { try checkDiskVersion() }
        var data = hasBOM ? Self.bom : Data()
        data.append(contentsOf: text.utf8)
        try data.write(to: target, options: .atomic)
        url = destination
        savedTarget = target
        savedText = text
    }
}

@Observable
final class Workspace {
    enum BottomPanel: String, CaseIterable {
        case output, problems, terminal
    }

    private static let sample = """
        #include <iostream>

        int main() {
            std::cout << "Hello, LycheeCpp!" << '\\n';
            return 0;
        }

        """
    private(set) var files = [SourceFile(name: "main.cpp", text: sample)]
    var showsWelcome = false
    private static let welcomeKey = "hasSeenWelcome"

    func presentFirstLaunchIfNeeded(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: Self.welcomeKey), activeFile?.url == nil else { return }
        showsWelcome = true
    }

    func welcomeAppeared(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: Self.welcomeKey)
    }

    func runWelcomeSample() {
        guard !runner.isBusy else { return }
        if let example = files.first(where: { $0.url == nil && $0.text == Self.sample }) {
            selection = example.id
        } else {
            let example = SourceFile(name: "hello.cpp", text: Self.sample)
            files.append(example)
            selection = example.id
        }
        build(run: true)
    }

    var selection: UUID?
    var line = 1
    var column = 1
    let preferences = Preferences()
    var settingsPage = SettingsPage.appearance
    enum SidePanel { case chat, browser }
    var sidePanel: SidePanel?
    var showsChat: Bool {
        get { sidePanel == .chat }
        set { sidePanel = newValue ? .chat : nil }
    }
    var browserExpanded = false
    @ObservationIgnored lazy var browser = ReferenceBrowser()
    var chatExpanded = false
    var editorCovered = false
    @ObservationIgnored lazy var chat = ChatStore()
    var showsConsole = false
    var showsSidebar = false
    var bottomPanel = BottomPanel.output
    var standard = UserDefaults.standard.string(forKey: "compilerStandard") ?? "c++20" {
        didSet { UserDefaults.standard.set(standard, forKey: "compilerStandard") }
    }
    var theme = UserDefaults.standard.string(forKey: "editorTheme").flatMap(AppTheme.init(rawValue:)) ?? .system {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: "editorTheme")
            NSApp.appearance = theme.appearance
        }
    }
    var dockIcon = UserDefaults.standard.string(forKey: "dockIcon").flatMap(DockIcon.init(rawValue:)) ?? .rainbow {
        didSet {
            UserDefaults.standard.set(dockIcon.rawValue, forKey: "dockIcon")
            dockIcon.apply()
        }
    }
    var showsGoToLine = false
    private(set) var navigation: EditorNavigation?
    let runner = BuildRunner()
    let terminal = TerminalSession()
    private var lastBuiltFileID: UUID?
    private var lastBuiltText = ""
    private var nextFileNumber = 1

    var activeFile: SourceFile? { files.first { $0.id == selection } }

    init() { selection = files.first?.id }

    func newFile(template: SourceTemplate? = nil) {
        if editorCovered { sidePanel = nil }
        let file = SourceFile(name: "untitled-\(nextFileNumber).cpp")
        nextFileNumber += 1
        if let template { file.text = template.code }
        files.append(file)
        selection = file.id
    }

    func openFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = ["cpp", "cc", "cxx", "c++", "hpp", "hh", "hxx", "h"]
            .compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK { open(panel.urls) }
    }

    func open(_ urls: [URL]) {
        showsWelcome = false
        if editorCovered { sidePanel = nil }
        for url in urls { openFile(url) }
    }

    @discardableResult
    private func openFile(_ url: URL) -> SourceFile? {
        let canonicalURL = url.resolvingSymlinksInPath()
        if let existing = files.first(where: { $0.url?.resolvingSymlinksInPath() == canonicalURL }) {
            selection = existing.id
            return existing
        }
        do {
            let file = try SourceFile(contentsOf: url)
            files.append(file)
            selection = file.id
            return file
        } catch {
            showError("无法打开 \(url.lastPathComponent)", error)
            return nil
        }
    }

    @discardableResult
    func save(_ file: SourceFile, choosingLocation: Bool = false) -> Bool {
        let destination: URL
        if let currentURL = file.url, !choosingLocation {
            destination = currentURL
        } else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = file.name
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return false }
            destination = url
        }
        if files.contains(where: { $0.id != file.id &&
            $0.url?.resolvingSymlinksInPath() == destination.resolvingSymlinksInPath() }) {
            let alert = NSAlert()
            alert.messageText = "该文件已在另一个标签中打开"
            alert.informativeText = "请选择其他保存位置。"
            alert.runModal()
            return false
        }
        do {
            try file.save(to: destination)
            return true
        } catch {
            showError("无法保存 \(file.name)", error)
            return false
        }
    }

    func saveActive(choosingLocation: Bool = false) {
        if let file = activeFile { save(file, choosingLocation: choosingLocation) }
    }

    func close(_ file: SourceFile) {
        guard let index = files.firstIndex(where: { $0.id == file.id }),
              confirmClosing(file) else { return }
        files.remove(at: index)
        if selection == file.id {
            selection = files.isEmpty ? nil : files[min(index, files.count - 1)].id
        }
    }

    func confirmClosingAll() -> Bool {
        files.allSatisfy { confirmClosing($0) }
    }

    func build(run: Bool) {
        guard let file = activeFile, file.isRunnable, !runner.isBusy else { return }
        if file.url != nil && file.isEdited {
            guard save(file) else { return }
        } else {
            do { try file.checkDiskVersion() }
            catch {
                showError("无法编译 \(file.name)", error)
                return
            }
        }
        if editorCovered { sidePanel = nil }
        showsConsole = true
        bottomPanel = .output
        lastBuiltFileID = file.id
        lastBuiltText = file.text
        runner.start(
            source: file.text, url: file.url, name: file.name,
            standard: standard, configuration: file.runConfiguration, options: preferences.buildOptions, run: run
        )
    }

    func attachSelection() {
        showsChat = true
        chat.showHistory = false
        guard let file = activeFile, let editor = file.editor, editor.selectedRange().length > 0 else {
            chat.alert = "请先在编辑器中选择一段代码。"
            return
        }
        let snippet = (editor.string as NSString).substring(with: editor.selectedRange())
        chat.attach(title: file.name + " · 选区", text: snippet)
    }

    func insertChatCode(_ code: String) {
        guard let editor = activeFile?.editor, !editor.hasMarkedText() else { return }
        if editorCovered { sidePanel = nil }
        chatExpanded = false
        editor.window?.makeFirstResponder(editor)
        editor.breakUndoCoalescing()
        editor.insertText(code, replacementRange: editor.selectedRange())
        editor.breakUndoCoalescing()
    }

    func toggleTerminal() {
        if editorCovered { sidePanel = nil }
        if !editorCovered && showsConsole && bottomPanel == .terminal {
            showsConsole = false
        } else {
            bottomPanel = .terminal
            showsConsole = true
        }
    }

    func startTerminal() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let sourceDirectory = activeFile?.url?.deletingLastPathComponent()
        let directory = preferences.terminalDirectory == .source ? sourceDirectory ?? home : home
        terminal.start(shell: preferences.shell, directory: directory)
    }

    var streamFix: StreamFix? {
        guard runner.phase == .failed, let file = activeFile, file.id == lastBuiltFileID,
              file.text.utf8.elementsEqual(lastBuiltText.utf8),
              let url = runner.compiledSourceURL else { return nil }
        return StreamFix(source: file.text, url: url, diagnostics: runner.diagnostics)
    }

    func applyStreamFix() {
        guard let fix = streamFix, let editor = activeFile?.editor,
              !editor.hasMarkedText(), editor.string.utf8.elementsEqual(lastBuiltText.utf8) else { return }
        editor.window?.makeFirstResponder(editor)
        editor.breakUndoCoalescing()
        editor.insertText(fix.replacement, replacementRange: fix.range)
        editor.breakUndoCoalescing()
    }

    func canJump(to diagnostic: BuildDiagnostic) -> Bool {
        guard let location = diagnostic.location else { return false }
        if buildsBuffer(at: location.url), files.contains(where: { $0.id == lastBuiltFileID }) {
            return true
        }
        return FileManager.default.fileExists(atPath: location.url.path)
    }

    func jump(to diagnostic: BuildDiagnostic) {
        guard let location = diagnostic.location else { return }
        if buildsBuffer(at: location.url), let file = files.first(where: { $0.id == lastBuiltFileID }) {
            jump(to: location.position, in: file)
        } else if let file = openFile(location.url) {
            jump(to: location.position, in: file)
        }
    }

    func jump(to position: EditorPosition, in file: SourceFile) {
        selection = file.id
        navigation = EditorNavigation(fileID: file.id, position: position)
    }

    private func buildsBuffer(at url: URL) -> Bool {
        runner.compiledSourceURL?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath()
    }

    private func confirmClosing(_ file: SourceFile) -> Bool {
        guard file.isEdited else { return true }
        let alert = NSAlert()
        alert.messageText = "保存对“\(file.name)”的修改？"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let discard = alert.addButton(withTitle: "不保存")
        discard.hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save(file)
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    private func showError(_ title: String, _ error: any Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }
}
