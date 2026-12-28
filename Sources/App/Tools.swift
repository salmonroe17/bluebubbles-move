import CoreImage
import SwiftUI

func qrImage(_ text: String) -> NSImage? {
    guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
    f.setValue(Data(text.utf8), forKey: "inputMessage"); f.setValue("M", forKey: "inputCorrectionLevel")
    guard let o = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }
    return NSImage(cgImage: c, size: o.extent.size)
}

struct PhoneTool: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Connect a phone", text: "Use this for a new phone, or one that hasn't found this Mac by itself. The code holds your password, so don't share it or post a picture of it.") {
            if model.address.isEmpty {
                Text("This Mac has no address yet, so a phone can't connect. Go back and fix that first.").panel()
            } else {
                HStack(alignment: .top, spacing: 20) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(model.showsCode ? Color.white : Theme.panel)
                        if model.showsCode, let i = qrImage(model.phoneCode) {
                            Image(nsImage: i).interpolation(.none).resizable().scaledToFit().padding(12).accessibilityLabel("Code to scan with your phone")
                        } else {
                            Button { model.showsCode = true } label: { ButtonLabel("Show the code", .eye) }.buttonStyle(MainButton())
                        }
                    }.frame(width: 230, height: 230)
                    VStack(alignment: .leading, spacing: 14) {
                        words("1", "New phone?", "Open BlueBubbles, go through its setup and tap Scan QR Code.")
                        words("2", "Already set up?", "In its settings, open Server Management and tap Re-configure with BlueBubbles Server.")
                        words("3", "Point the phone at this code", "The QR icon at the top of Server Management is something else. It shows a code instead of scanning one.")
                    }
                }
                HStack(spacing: 10) {
                    Text("No camera? Hold your finger on Re-configure with BlueBubbles Server, then type your password and this address: \(model.address)").textSelection(.enabled).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    private func words(_ n: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n).fontWeight(.bold).foregroundColor(Theme.accent)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 14, weight: .semibold)); Text(text).foregroundColor(Theme.muted) }
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct AddressTool: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "How should your devices connect?", text: "This Mac needs an address your phone can reach from anywhere. The app sets up either one.") {
            Choice(.globe, "My own domain", "Your address never changes. Best if you already have a domain with Cloudflare.") { model.guide = .domain }
            Choice(.key, "ngrok", "Free, with 1 GB of data a month. You need an ngrok account.") { model.guide = .useNgrok }
        }
    }
}

struct DomainTool: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Use your own domain", text: "Type the address you want your devices to use. The app finds out where it leads, and connects it to this Mac if it doesn't already.") {
            PictureView(picture: .icons([.phone, .right, .globe, .right, .desktop]))
            TextField("messages.example.com", text: $model.address).entry().disabled(model.busy != nil)
            Text("Moved from another Mac? Use the same address as before, so your devices don't need changing.")
                .foregroundColor(Theme.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CloudflareTool: View {
    @ObservedObject var model: MoveModel
    private var zone: String { model.domainZone }
    var body: some View {
        Page(title: "The app can connect it", text: model.domainReason) {
            PictureView(picture: .window("Authorize Cloudflare Tunnel", [.init(zone, .globe, hot: true), .init("Authorize", .tick, hot: true)]))
            Text("Your browser opens Cloudflare. Sign in, click \(zone), then click Authorize. The app does the rest.")
                .font(.system(size: 14)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            Text("This downloads Cloudflare's own tool (cloudflared, 20 MB) from its GitHub page. \(model.addressHost) will lead to this Mac, and to nothing else.")
                .foregroundColor(Theme.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PasswordTool: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Change the server password", text: "This password opens all your messages, and BlueBubbles doesn't limit guesses. Use a long one that you don't use anywhere else.") {
            TextField("At least 12 characters", text: $model.newPassword)
                .font(.system(size: 16, design: .monospaced)).entry().disabled(model.busy != nil)
            HelpButton("Make one for me", icon: .key) { model.newPassword = Password.make() }
            Text("Save it in your password manager before you go on. Your devices stop connecting until they have the new one, and the app helps you with that next.")
                .foregroundColor(Theme.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PrivateAPITool: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        switch (model.sipOff, model.apiOn) {
        case (false, false):
            page("Set up Private API", "It adds reactions, typing indicators and read receipts. Normal texts and photos work without it.",
                 [.icons([.chat, .right, .shieldWarning])],
                 "It needs one of Apple's protections, SIP, turned off. The app prepares this Mac, restarts it and finishes the setup afterwards. Apple makes you type one line yourself in between, and the app shows you how.")
        case (true, false):
            page("SIP is off, so you're nearly done", "The app can turn Private API on in BlueBubbles now. It restarts BlueBubbles and checks that it works.", [.icons([.good])],
                 "Changed your mind? Turn SIP back on, because nothing is using it.")
        case (true, true):
            page("Private API is on", "On your phone, open BlueBubbles' settings and turn on Private API Features there too.",
                 [.phone("Private API Features", [.init("Enable Private API Features", mark: .on, hot: true)])],
                 "SIP is off while you use this, so be careful about what you install on this Mac. You can turn Private API off and SIP back on here.")
        case (false, true):
            page("Private API can't work yet", "It's on in BlueBubbles, but SIP is on too, and it needs SIP off.", [.icons([.shield])], "Turn SIP off to use it, or turn Private API off.")
        }
    }
    private func page(_ title: String, _ text: String, _ pictures: [Picture], _ more: String) -> some View {
        Page(title: title, text: text) {
            PictureView(picture: pictures[0])
            Text(more).foregroundColor(Theme.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}
