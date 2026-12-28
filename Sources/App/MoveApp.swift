import SwiftUI

@main
struct MoveApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var model = MoveModel()
    var body: some Scene {
        WindowGroup("BlueBubbles Move") { RootView(model: model).onAppear { model.loadTicks(); model.continueAfterRestart(); model.lookForUpdate() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.lookForUpdate() } }
            .commands { CommandGroup(replacing: .newItem) {} }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        // The first time, start at the size every screen fits in. After that, macOS remembers the person's own size.
        guard !UserDefaults.standard.bool(forKey: "sized") else { return }
        UserDefaults.standard.set(true, forKey: "sized")
        for w in NSApp.windows where w.canBecomeMain { w.setContentSize(NSSize(width: 600, height: 640)); w.center() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
}
