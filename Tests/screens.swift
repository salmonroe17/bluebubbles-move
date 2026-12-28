// Draws every screen to a folder, using a made-up Mac: build/screens <folder>
import AppKit
import SwiftUI

@main
enum Screens {
    static func main() {
        let out = CommandLine.arguments[1]
        _ = NSApplication.shared
        for f in ["Phosphor", "Phosphor-Fill"] { CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "Resources/\(f).ttf") as CFURL, .process, nil) }
        func shot(_ name: String, place: Place? = nil, size: NSSize = NSSize(width: 600, height: 640), _ set: (MoveModel) -> Void) {
            let m = MoveModel(place: place ?? Place(home: "/nowhere", app: "/nowhere/BlueBubbles.app", macOS: 13, pretendLog: "/dev/null", sipOverride: false))
            set(m)
            let v = NSHostingView(rootView: RootView(model: m))
            v.frame = NSRect(origin: .zero, size: size)
            let w = NSWindow(contentRect: v.frame, styleMask: [.titled], backing: .buffered, defer: false)
            w.appearance = NSAppearance(named: .darkAqua); w.contentView = v
            RunLoop.main.run(until: Date().addingTimeInterval(0.08)); v.layoutSubtreeIfNeeded()
            let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            r.size = v.bounds.size
            v.cacheDisplay(in: v.bounds, to: r)
            try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
        }
        let good = [Check(.good, "The server is running and your password works", step: .server), Check(.good, "It can read your messages", step: .access), Check(.good, "Messages is signed in", step: .messages),
                    Check(.good, "Your devices can reach it at https://messages.example.com", step: .address), Check(.good, "Notifications (Firebase) came across", step: .notifications)]
        let safe = [Check(.good, "Your server password is long"), Check(.good, "The connection to your devices is encrypted"),
                    Check(.advice, "macOS 13 no longer gets regular security updates from Apple", guide: .oldMacOS)]
        let notes = ["This Mac may still go to sleep. Turn that off in its Energy settings.",
                     "FileVault is on, so after a restart BlueBubbles stays off until someone logs in.",
                     "Private API was on. It's off here until you set it up on this Mac."]
        shot("choose") { _ in }
        let tall = NSSize(width: 600, height: 1500)
        shot("list-new", size: tall) { $0.resumed = true; $0.screen = .result; $0.checks = good.filter { $0.step != .messages }; $0.security = safe }
        shot("list-problem", size: tall) { $0.resumed = true; $0.screen = .result; $0.checks = [good[0], good[1], good[2], Check(.problem, "It has no address yet, so your devices can't connect", guide: .noAddress, step: .address), good[4]]; $0.security = safe }
        shot("list-half", place: Place(home: "/nowhere", app: "/nowhere/BlueBubbles.app", macOS: 13, pretendLog: "/dev/null", sipOverride: true), size: tall) { $0.resumed = true; $0.screen = .result; $0.checks = good; $0.security = safe; $0.ticked = [.phone, .forwarding, .test] }
        shot("list-closed", size: tall) { $0.resumed = true; $0.screen = .result; $0.checks = [Check(.problem, "BlueBubbles isn't open on this Mac. Click Check again to open it.", guide: .noAnswer, step: .server), good[4]]; $0.security = safe }
        for (n, size) in [("small", NSSize(width: 600, height: 480)), ("large", NSSize(width: 1300, height: 850))] {
            shot(n + "-choose", size: size) { $0.newVersion = "9.9.9" }
            shot(n + "-done", size: size) { $0.screen = .result; $0.checks = good; $0.security = safe; $0.newVersion = "9.9.9" }
            shot(n + "-guide", size: size) { $0.guide = .access; $0.step = 1; $0.newVersion = "9.9.9" }
            shot(n + "-api", size: size) { $0.guide = .privateAPI }
        }
        shot("choose-problem") { $0.beOld() }
        shot("code-old") { $0.screen = .old; $0.hostCode = "K7QMWX4PR9TB" }
        shot("old-off") { $0.screen = .old; $0.oldState = .off }
        shot("code-new") { $0.screen = .code; $0.typed = "K7QMWX4PR9TB" }
        shot("code-wrong") { $0.screen = .code; $0.typed = "K7QMWX4PR9TA"; $0.problem = "That code didn't work. Check it against the old Mac and try again." }
        shot("connection") { $0.screen = .connection; $0.service = "cloudflare" }
        shot("connection-own") { $0.screen = .connection; $0.service = "zrok"; $0.useOwn = true; $0.address = "https://messages.example.com" }
        shot("connection-same") { $0.screen = .connection; $0.service = "ngrok" }
        shot("downloading") { $0.screen = .connection; $0.service = "cloudflare"; $0.token = "x"; $0.busy = "Downloading BlueBubbles, 42%"; $0.progress = 0.42 }
        shot("yours") { $0.screen = .yours; $0.didMessages = true }
        shot("yours-notes") { $0.screen = .yours; $0.didMessages = true; $0.didAccess = true; $0.notes = notes }
        shot("done") { $0.screen = .result; $0.checks = good; $0.security = safe }
        shot("attention") { m in m.screen = .result; m.notes = [notes[2]]
            m.checks = [good[0], good[1], Check(.problem, "ngrok didn't accept your token, so your devices can't connect", guide: .noAddress, step: .address), good[4]]
            m.security = [Check(.advice, "Your server password is short. BlueBubbles doesn't limit guesses, so make it longer.", guide: .password), safe[2]] }
        // A Mac that has already moved, using ngrok.
        let home = NSTemporaryDirectory() + "bbmove-screens"
        let moved = Place(home: home, app: home + "/BlueBubbles.app", macOS: 13, pretendLog: "/dev/null", sipOverride: false)
        for d in [moved.data, moved.app, home + "/Library/LaunchAgents"] { try! FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true) }
        FileManager.default.createFile(atPath: moved.agent, contents: Data())
        run("/usr/bin/sqlite3", [moved.db], input: "CREATE TABLE config(name TEXT PRIMARY KEY, value TEXT); INSERT INTO config VALUES('proxy_service','ngrok');")
        shot("choose-moved", place: moved) { $0.newVersion = "1.2.0" }
        shot("fix-token", place: moved) { $0.screen = .result; $0.guide = .useNgrok; $0.step = 3; $0.token = "example" }
        shot("checking", place: moved) { $0.busy = "Waiting for BlueBubbles to answer, 12 seconds"; $0.progress = 0.06 }
        shot("checking-address", place: moved) { $0.guide = .domain; $0.address = "messages.example.com"; $0.busy = "Trying https://messages.example.com, 4 seconds"; $0.progress = 0.55 }
        shot("closed", place: moved) { $0.screen = .result; $0.resumed = true; $0.checks = [Check(.problem, "BlueBubbles isn't open on this Mac. Click Check again to open it.", guide: .noAnswer, step: .server), good[4]]; $0.security = safe }
        shot("address", place: moved) { $0.guide = .noAddress }
        shot("cloudflare", place: moved) { $0.address = "messages.example.com"; $0.domainZone = "example.com"; $0.domainReason = "Cloudflare answers at your address, but its connection doesn't lead to BlueBubbles on this Mac."; $0.guide = .cloudflare }
        shot("cloudflare-wait", place: moved) { $0.address = "messages.example.com"; $0.domainZone = "example.com"; $0.domainReason = "Cloudflare answers at your address, but no Mac is connected to it."; $0.guide = .cloudflare; $0.busy = "Waiting for your browser, 14 seconds"; $0.progress = 0.32; $0.canceller = Canceller() }
        shot("small-cloudflare", place: moved, size: NSSize(width: 600, height: 480)) { $0.address = "messages.example.com"; $0.domainZone = "example.com"; $0.domainReason = "Cloudflare answers at your address, but no Mac is connected to it."; $0.guide = .cloudflare }
        shot("tool-domain", place: moved) { $0.guide = .domain; $0.address = "messages.example.com" }
        shot("tool-domain-empty", place: moved) { $0.guide = .domain }
        shot("tool-domain-refused", place: moved) { $0.guide = .domain; $0.address = "messages.example.com"; $0.problem = "Another BlueBubbles server answers at https://messages.example.com. Turn it off, or point the address at this Mac. Nothing was changed." }
        shot("tool-password", place: moved) { $0.guide = .password; $0.newPassword = "example-password-1234" }
        run("/usr/bin/sqlite3", [moved.db], input: "INSERT INTO config VALUES('password','made-up-example'),('server_address','https://made-up.example.com');")
        shot("tool-phone", place: moved) { $0.guide = .phone; $0.showsCode = true
            // As long as a real one, to see that it still scans.
            let google = #"{"project_info":{"project_id":"example-project-ab12c","storage_bucket":"example-project-ab12c.appspot.com","firebase_url":"https://example-project-ab12c.firebaseio.com"},"client":[{"client_info":{"mobilesdk_app_id":"1:123456789012:android:0123456789abcdef012345"},"oauth_client":[{"client_id":"123456789012-abc"}],"api_key":[{"current_key":"example-example-example-example-example"}]}]}"#
            $0.phoneCode = phoneLink(password: "example-password-1234", address: "https://messages.example.com", firebase: Data(google.utf8)) }
        shot("tool-phone-hidden", place: moved) { $0.guide = .phone }
        for (n, sip, on) in [("start", false, false), ("ready", true, false), ("on", true, true)] {
            shot("tool-api-" + n, place: moved) { $0.guide = .privateAPI; $0.sipOff = sip; $0.apiOn = on }
        }
        shot("resumed", place: moved) { $0.resumed = true; $0.screen = .result; $0.checks = good; $0.security = safe }
        try? FileManager.default.removeItem(atPath: home)
        for g in GuideID.allCases {
            for i in 0..<(Guide.of(g, macOS: 13)?.steps.count ?? 0) { shot("guide-\(g.rawValue)-\(i + 1)") { $0.guide = g; $0.step = i } }
        }
        shot("went-back") { $0.screen = .wentBack }
    }
}
