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
                        words("1", "Open BlueBubbles on the phone", "New install? Go through its setup until it asks for your server.")
                        words("2", "Already set up?", "Look in Settings, under Server & Message Management, for the option to connect to the server again.")
                        words("3", "Tap Scan QR Code", "Point it at this screen.")
                    }
                }
                HStack(spacing: 10) {
                    Text("No camera? Type this address and your password: \(model.address)").textSelection(.enabled).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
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

struct DomainTool: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Use your own domain", text: "Your address stays the same for good, and you don't need ngrok. The domain has to lead to this Mac already, for example through a Cloudflare tunnel.") {
            PictureView(picture: .icons([.phone, .right, .globe, .right, .desktop]))
            TextField("messages.example.com", text: $model.address).entry().disabled(model.busy != nil)
            Text("The app stops BlueBubbles for a moment to make sure the address leads here. Then it saves the address, starts BlueBubbles and checks that it works.")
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
