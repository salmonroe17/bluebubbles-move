import SwiftUI

/// A walkthrough: one step at a time, each with a picture and sometimes a button that does it.
struct Guide {
    enum Target { case messages, access, server, web(String), guide(GuideID), recovery(turnOff: Bool) }
    struct Step {
        let title: String, text: String, picture: Picture
        var button: (text: String, target: Target)?
        init(_ title: String, _ text: String, _ picture: Picture, _ button: (String, Target)? = nil) {
            self.title = title; self.text = text; self.picture = picture; self.button = button.map { (text: $0.0, target: $0.1) }
        }
    }
    let title: String, steps: [Step]

    /// Nil for the tools, which have their own screens.
    static func of(_ id: GuideID, macOS: Int, appleChip: Bool = false, port: String = "1234") -> Guide? {
        let settings = macOS >= 13 ? "Settings" : "Preferences"
        let ngrok = [
            Step("Make a free ngrok account", "ngrok gives this Mac an address your phone can reach from anywhere. Sign up, or sign in if you have an account." + (id == .useNgrok ? " Have your own domain? You don't need ngrok. Go back and choose Use your own domain." : ""),
                 .icons([.desktop, .right, .globe, .right, .phone]), ("Open ngrok", .web("https://dashboard.ngrok.com/get-started/your-authtoken"))),
            Step("Click the link in ngrok's email", "It proves the address is yours. The token may not work until you've done this.", .icons([.envelope])),
            Step("Copy your authtoken", "On ngrok's site, open Your Authtoken in the menu on the left and click Copy. Don't use an API key: it looks similar, but it won't work.",
                 .field("Your Authtoken", "••••••••••••••••••••"), ("Open that page", .web("https://dashboard.ngrok.com/get-started/your-authtoken"))),
        ]
        switch id {
        case .phone, .password, .privateAPI, .domain: return nil
        case .overview:
            return Guide(title: "How the move works", steps: [
                Step("Open this app on both Macs", "Put them on the same Wi-Fi or network, and use the same version of this app on each.", .icons([.tower, .desktop])),
                Step("Type the old Mac's code on the new Mac", "The old Mac shows a code. Your settings and password copy across, encrypted.", .icons([.tower, .right, .key, .right, .desktop])),
                Step("The app installs BlueBubbles", "You may need a free ngrok account. The app shows you how to get one.", .icons([.download])),
                Step("Do the few things only you can", "Sign in to Messages and turn on Full Disk Access. Each one has its own walkthrough.", .icons([.chat, .shield])),
                Step("Switch over", "The app stops the old Mac, starts the new one and checks that it works. You can go back if it isn't right.", .icons([.good])),
            ])
        case .messages:
            return Guide(title: "Sign in to Messages", steps: [
                Step("Open Messages and sign in", "Use the same Apple Account as on the old Mac. BlueBubbles sends and reads texts through this app.", .icons([.chat]), ("Open Messages", .messages)),
                Step("Open Messages > \(settings)", "Click Messages in the menu bar at the top of the screen, then \(settings).",
                     .menu(["Messages", "File", "Edit", "View"], hot: 0, items: ["About Messages", "\(settings)…", "Hide Messages"], hotItem: 1), ("Open Messages", .messages)),
                Step("Tick Enable Messages in iCloud", "It's under iMessage. This brings your older chats here. It can take hours, but you don't have to wait for it.",
                     .window("iMessage", [.init("Enable Messages in iCloud", mark: .tick, hot: true), .init("You can be reached for messages at:")])),
                Step("Tick your number and emails", "They're on the same page, under You can be reached for messages at.",
                     .window("iMessage", [.init("You can be reached for messages at:"), .init("+1 (555) 010-0123", mark: .tick, hot: true), .init("you@example.com", mark: .tick, hot: true)])),
                Step("Send a test message", "Text a friend who uses iMessage. If it says Delivered, you're done here.", .icons([.send])),
            ])
        case .access:
            var steps = [Step("Open the two windows", "The button opens Finder with BlueBubbles in it, and the Full Disk Access list. macOS hides your messages from apps until you allow it here.",
                              .icons([.folder, .shield]), ("Open both windows", .access))]
            if macOS < 13 { steps.append(Step("Click the padlock", "It's at the bottom left of the settings window. Type this Mac's password.", .icons([.lock]))) }
            steps += [
                Step("Drag BlueBubbles into the list", "macOS may ask for this Mac's password. Make sure it's BlueBubbles, not BlueBubbles Move.", .drag, ("Open both windows", .access)),
                Step("Make sure it's switched on", "If macOS asks to quit and reopen BlueBubbles, either answer is fine.",
                     .window("Full Disk Access", [.init("BlueBubbles", .chat, mark: .on, hot: true)])),
            ]
            return Guide(title: "Turn on Full Disk Access", steps: steps)
        case .forwarding:
            return Guide(title: "Turn on Text Message Forwarding", steps: [
                Step("On your iPhone, open Settings > Apps > Messages", "This is for green bubbles, and only if you have an iPhone. On older iPhones, it's Settings > Messages.",
                     .phone("Apps", [.init("Maps", .globe), .init("Messages", .chat, hot: true), .init("Music", .bell)])),
                Step("Tap Text Message Forwarding", "If it's missing, turn iMessage off and on again on the same page.",
                     .phone("Messages", [.init("iMessage", mark: .on), .init("Text Message Forwarding", hot: true)])),
                Step("Turn on the new Mac", "If the iPhone asks for a code, it's showing on the Mac. If the Mac isn't listed, check that Messages is signed in there with the same Apple Account.",
                     .phone("Text Message Forwarding", [.init("Old Mac", .tower, mark: .off), .init("New Mac", .desktop, mark: .on, hot: true)])),
            ])
        case .ngrok:
            return Guide(title: "Get your ngrok token", steps: ngrok + [
                Step("Paste it on the last screen", "Close this and paste the token into the box. Treat it like a password and don't share it.", .icons([.key, .right, .desktop]))])
        case .useNgrok:
            return Guide(title: "Connect with ngrok", steps: ngrok + [
                Step("Paste it here", "The app saves it in BlueBubbles, restarts it and checks that your devices can connect.", .icons([.key, .right, .good]))])
        case .ownAddress:
            return Guide(title: "Use your own address", steps: [
                Step("Is this really for you?", "Choose this only if you already run a domain or know your way around your router. Otherwise, ngrok is much easier.", .icons([.globe])),
                Step("Send the traffic to this Mac", "In your router, forward the port to \(port) on this Mac. If it went to the old Mac, change it to this one.", .icons([.globe, .right, .desktop])),
                Step("Use https", "Put a reverse proxy with a certificate in front, such as Caddy. With plain http, your password travels unprotected.", .icons([.lock])),
                Step("Type the full address", "Start with https:// and add the port at the end if it needs one.", .field("Your address", "https://messages.example.com")),
            ])
        case .noAnswer:
            return Guide(title: "The server isn't answering", steps: [
                Step("Look at the BlueBubbles window", "It may be waiting for an answer. If macOS asks to let it control Messages or use the network, allow it.", .icons([.chat]), ("Open BlueBubbles", .server)),
                Step("Wait a minute, then check again", "The first start is the slowest. Close this and click Check again.", .icons([.again])),
                Step("Still nothing? Restart this Mac", "Then open this app and choose Check BlueBubbles on this Mac.", .icons([.power])),
            ])
        case .noAddress:
            return Guide(title: "Your address isn't answering", steps: [
                Step("Point it at this Mac", "Your router or domain may still lead to the old Mac. Change it to this one. If you use a Cloudflare tunnel, make sure it's running.", .icons([.globe, .right, .desktop])),
                Step("Try it on your phone", "Turn Wi-Fi off first. Some routers can't reach their own address from inside your home, so it may already work.", .icons([.phone])),
                Step("Or let ngrok do it", "It gives this Mac a new address, with nothing to set up in your router.", .icons([.globe]), ("Use ngrok instead", .guide(.useNgrok))),
            ])
        case .firebase:
            let page = "https://docs.bluebubbles.app/server/installation-guides/manual-setup"
            return Guide(title: "Set up notifications", steps: [
                Step("What this is", "BlueBubbles tells your phone about new texts through a free Google service called Firebase. The old Mac's setup didn't come across.", .icons([.desktop, .right, .bell, .right, .phone])),
                Step("Sign in with Google in BlueBubbles", "Open its notifications page and choose to sign in with Google. Use the same Google account as last time, and it sets the rest up.", .icons([.bell]), ("Open BlueBubbles", .server)),
                Step("If that fails, do it by hand", "This is the longest one. BlueBubbles' guide has every step, under Manual Setup.", .icons([.wrench]), ("Open the BlueBubbles guide", .web(page))),
            ])
        case .encryption:
            return Guide(title: "Encrypt the connection", steps: [
                Step("Why it matters", "Your address starts with http://, so anyone between your phone and this Mac could read your password and messages.", .icons([.shieldWarning])),
                Step("The easy way: ngrok", "It's encrypted without extra work. The app can switch you over now.", .icons([.lock]), ("Use ngrok instead", .guide(.useNgrok))),
                Step("Then change your password", "Someone may have seen the old one.", .icons([.key]), ("Change the password", .guide(.password))),
            ])
        case .oldMacOS:
            let sys = "System \(settings)"
            return Guide(title: "Your macOS version is old", steps: [
                Step("Update if you can", "Apple no longer fixes security problems in macOS \(macOS) regularly. Look in \(sys) for Software Update. Not every Mac can go further.",
                     .window("Software Update", [.init("Update available", .download, hot: true)])),
                Step("If not, keep this Mac for BlueBubbles", "Avoid browsing, email and new apps on it, and turn off any sharing you don't use.", .icons([.shield])),
                Step("Turn on the firewall", macOS >= 13 ? "It's in System Settings > Network > Firewall. If macOS asks about BlueBubbles, allow it." : "It's in System Preferences > Security & Privacy > Firewall. If macOS asks about BlueBubbles, allow it.",
                     .window("Firewall", [.init("Firewall", .shield, mark: .on, hot: true)])),
            ])
        case .updateServer:
            return Guide(title: "Update BlueBubbles", steps: [
                Step("Update from BlueBubbles", "When an update is ready, there's a download button in its bar.", .window("BlueBubbles", [.init("Update available", .download, hot: true)]), ("Open BlueBubbles", .server)),
                Step("No button? Download it", "Versions before 1.9.10 can't update themselves. Get the .dmg and replace BlueBubbles in Applications.", .icons([.download, .right, .folder]),
                     ("Open the BlueBubbles page", .web("https://github.com/BlueBubblesApp/bluebubbles-server/releases/latest"))),
                Step("Check again here", "If it can't read your messages afterwards, turn Full Disk Access off and on again.", .icons([.again])),
            ])
        case .afterwards:
            return Guide(title: "What to do next", steps: [
                Step("Connect your phone", "It should find the new Mac by itself in a few minutes. If not, the app makes a code to scan.", .icons([.phone, .right, .desktop]), ("Connect a phone", .guide(.phone))),
                Step("Test it with Wi-Fi off", "On your phone, turn Wi-Fi off, then send and receive a text and a photo.", .icons([.wifiOff, .send])),
                Step("Restart this Mac", "Log in, wait a minute and send another text. BlueBubbles should start by itself.", .icons([.power])),
                Step("After a few days, clear the old Mac", "It still has your password and messages. Move BlueBubbles to the Trash there. Before you sell it or give it away, erase it.", .icons([.trash])),
            ])
        case .recoveryOff, .recoveryOn:
            let off = id == .recoveryOff, line = off ? "csrutil disable" : "csrutil enable"
            var steps = off ? [
                Step("What you're turning off", "Private API adds reactions, typing indicators and read receipts. It needs Apple's SIP protection off, which makes it easier for bad software to change macOS itself. You can turn it back on later.", .icons([.shieldWarning])),
            ] : []
            steps += [
                Step("Get your phone and take a photo of this", "This app can't be open in Recovery. Once you're there, open the Utilities menu and choose Terminal.",
                     .menu(["Recovery", "File", "Edit", "Utilities", "Window"], hot: 3, items: ["Startup Security Utility", "Terminal"], hotItem: 1)),
                Step("Take a photo of this too", "Type it exactly, press Return and answer y if it asks. It may want this Mac's password.", .terminal(line)),
                Step("Then restart and come back here", "Choose Restart in the Apple menu, then open this app again. It finishes the rest for you.",
                     .menu(["Terminal", "Shell", "Edit"], hot: -1, items: ["Startup Disk…", "Restart", "Shut Down"], hotItem: 1)),
            ]
            steps.append(appleChip
                ? Step("Shut down, then hold the power button", "Click the button first, so the app can prepare this Mac. Then shut down, hold the power button until you see startup options, choose Options and Continue. Hold Left Shift while you click Continue.",
                       .icons([.power]), ("Prepare this Mac", .recovery(turnOff: off)))
                : Step("Ready? Save your work first", "The Mac restarts straight away and other apps close without asking. If it starts normally instead, restart and hold Command-R.",
                       .icons([.power]), ("Restart into Recovery", .recovery(turnOff: off))))
            return Guide(title: off ? "Turn SIP off" : "Turn SIP back on", steps: steps)
        }
    }
}

struct GuideView: View {
    @ObservedObject var model: MoveModel
    let guide: Guide
    var body: some View {
        let step = guide.steps[min(model.step, guide.steps.count - 1)]
        VStack(alignment: .leading, spacing: 18) {
            Text("\(guide.title): step \(model.step + 1) of \(guide.steps.count)").foregroundColor(Theme.muted)
            PictureView(picture: step.picture)
            VStack(alignment: .leading, spacing: 8) {
                Text(step.title).font(.system(size: 22, weight: .bold))
                Text(step.text).font(.system(size: 14)).foregroundColor(Theme.muted).lineSpacing(4)
            }.fixedSize(horizontal: false, vertical: true)
            if model.wantsToken { SecureField("Paste your ngrok authtoken", text: $model.token).entry().disabled(model.busy != nil) }
        }
    }
}
