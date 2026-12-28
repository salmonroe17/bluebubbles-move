// Draws every screen to a folder, using a made-up Mac: build/screens <folder>
import AppKit
import SwiftUI

@main
enum Screens {
    static func main() {
        let out = CommandLine.arguments[1]
        _ = NSApplication.shared
        for f in ["Phosphor", "Phosphor-Fill"] { CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "Resources/\(f).ttf") as CFURL, .process, nil) }
        func shot(_ name: String, macOS: Int = 13, _ set: (MoveModel) -> Void) {
            let m = MoveModel(place: Place(home: "/nowhere", app: "/nowhere/BlueBubbles.app", macOS: macOS, pretendLog: "/dev/null"))
            set(m)
            let v = NSHostingView(rootView: RootView(model: m))
            v.frame = NSRect(x: 0, y: 0, width: 600, height: 560)
            let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
            w.appearance = NSAppearance(named: .darkAqua); w.contentView = v
            RunLoop.main.run(until: Date().addingTimeInterval(0.3)); v.layoutSubtreeIfNeeded()
            let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 1120, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            r.size = v.bounds.size
            v.cacheDisplay(in: v.bounds, to: r)
            try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
        }
        let good = [Check(good: true, text: "The server is running and your password works"), Check(good: true, text: "It can read your messages"),
                    Check(good: true, text: "Your devices can reach it at https://messages.example.com"), Check(good: true, text: "Notifications (Firebase) came across")]
        let notes = ["This Mac may still go to sleep. Turn that off in its Energy settings.",
                     "FileVault is on, so after a restart BlueBubbles stays off until someone logs in.",
                     "Private API was on. It's off here until you set it up on this Mac."]
        shot("choose") { _ in }
        shot("choose-problem") { $0.beOld() }
        shot("code-old") { $0.screen = .old; $0.hostCode = "K7QMWX4PR9TB" }
        shot("old-off") { $0.screen = .old; $0.oldState = .off }
        shot("code-new") { $0.screen = .code; $0.typed = "K7QMWX4PR9TB" }
        shot("code-wrong") { $0.screen = .code; $0.typed = "K7QMWX4PR9TA"; $0.problem = "That code didn't work. Check it against the old Mac and try again." }
        shot("connection") { $0.screen = .connection; $0.service = "cloudflare" }
        shot("connection-own") { $0.screen = .connection; $0.service = "zrok"; $0.useOwn = true; $0.address = "https://messages.example.com" }
        shot("connection-same") { $0.screen = .connection; $0.service = "ngrok" }
        shot("downloading") { $0.screen = .connection; $0.service = "cloudflare"; $0.token = "x"; $0.busy = "Downloading BlueBubbles"; $0.progress = 0.42 }
        shot("yours") { $0.screen = .yours; $0.didMessages = true }
        shot("yours-notes") { $0.screen = .yours; $0.didMessages = true; $0.didAccess = true; $0.notes = notes }
        shot("done") { $0.screen = .result; $0.checks = good }
        shot("attention") { m in m.screen = .result; m.notes = notes
            m.checks = [good[0], Check(good: false, text: "It can't read your messages. Turn on Full Disk Access for BlueBubbles."), good[2], good[3]] }
        shot("went-back") { $0.screen = .wentBack }
    }
}
