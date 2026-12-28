import SwiftUI

@main
struct MoveApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var model = MoveModel()
    var body: some Scene {
        WindowGroup("BlueBubbles Move") { RootView(model: model).onAppear { model.continueAfterRestart(); model.lookForUpdate() } }
            .commands { CommandGroup(replacing: .newItem) {} }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        for w in NSApp.windows { w.styleMask.remove(.resizable) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
}
