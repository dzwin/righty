import SwiftUI

@main
struct RightyApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        // 点红叉只关窗口，进程留在菜单栏
        Window("小右键", id: "main") {
            ContentView()
                .environmentObject(model)
                .environment(\.colorScheme, .light)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1120, height: 740)
        .defaultPosition(.center)

        MenuBarExtra("小右键", systemImage: "cursorarrow.click.2") {
            MenuBarContent()
                .environmentObject(model)
        }
        .menuBarExtraStyle(.menu)
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("打开小右键") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Text("访达扩展：\(model.extensionState)")
        if model.extensionEnabled {
            Button("停用访达扩展") { model.disableExtension() }
        } else {
            Button("启用访达扩展") { model.enableExtension() }
        }
        Button("重启访达") { model.restartFinder() }
        Divider()
        Button("退出小右键") { NSApp.terminate(nil) }
    }
}
