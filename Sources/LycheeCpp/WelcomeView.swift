import SwiftUI

struct WelcomeView: View {
    enum Action { case sample, create, open }

    let workspace: Workspace
    let palette: EditorPalette
    let choose: (Action?) -> Void

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Image(nsImage: workspace.dockIcon.image ?? NSApp.applicationIconImage)
                    .resizable().scaledToFit().frame(width: 76, height: 76)
                    .accessibilityHidden(true)
                Text("欢迎使用 LycheeCpp").font(.system(size: 24, weight: .semibold))
                Text("先运行一段 C++，看看它会输出什么。")
                    .foregroundStyle(palette.muted)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("int main() {")
                HStack(spacing: 0) {
                    Text("    std::cout").foregroundStyle(Color(nsColor: palette.symbol))
                    Text(" << ")
                    Text("\"Hello, LycheeCpp!\"").foregroundStyle(Color(nsColor: palette.string))
                    Text(";")
                }
                Text("}")
            }
            .font(.system(size: 13, design: .monospaced))
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(palette.editor, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border) }

            VStack(spacing: 12) {
                Button { choose(.sample) } label: {
                    Label("运行示例", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(workspace.runner.isBusy)
                HStack(spacing: 16) {
                    Button("新建文件", systemImage: "square.and.pencil") { choose(.create) }
                    Button("打开文件…", systemImage: "folder") { choose(.open) }
                }
                .buttonStyle(.borderless)
            }
            Text("以后按 ⌘R 运行，按 ⌘J 打开 AI 对话。")
                .font(.callout).foregroundStyle(palette.muted)
        }
        .padding(.horizontal, 34).padding(.vertical, 24)
        .frame(width: 446)
        .foregroundStyle(palette.ink)
        .background(palette.panel)
        .overlay(alignment: .topTrailing) {
            ChromeIconButton("跳过欢迎页", icon: "xmark", palette: palette, size: 11) { choose(nil) }
                .keyboardShortcut(.cancelAction).padding(10)
        }
    }
}
