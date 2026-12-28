import SwiftUI

struct RootView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                switch model.screen {
                case .choose: ChooseView(model: model)
                case .old: OldView(model: model)
                case .code: CodeView(model: model)
                case .connection: ConnectionView(model: model)
                case .yours: YoursView(model: model)
                case .result: ResultView(model: model)
                case .wentBack: Page(title: "You're back on the old Mac",
                                     text: "BlueBubbles is stopped here and running there again. The copied settings are still on this Mac, so you can try again whenever you like.") { EmptyView() }
                }
            }
            Spacer(minLength: 16)
            if let p = model.problem {
                HStack(alignment: .top, spacing: 8) {
                    IconView(icon: .attention, size: 18, filled: true).foregroundColor(Theme.caution)
                    Text(p).fixedSize(horizontal: false, vertical: true)
                }.padding(.bottom, 16)
            }
            Footer(model: model)
        }
        .font(.system(size: 13))
        .foregroundColor(Theme.ink)
        .padding(32)
        .frame(width: 600, height: 560, alignment: .topLeading)
        .background(Theme.background)
        .preferredColorScheme(.dark)
        .alert("Go back to the old Mac?", isPresented: $model.askGoBack) {
            Button("Go back") { model.goBack() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This stops BlueBubbles here and starts it again on the old Mac.") }
    }
}

struct Page<Content: View>: View {
    let title: String, text: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 24, weight: .bold))
                Text(text).foregroundColor(Theme.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            content
        }
    }
}

struct Footer: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        HStack(spacing: 10) {
            if let b = model.busy {
                if let p = model.progress {
                    ProgressView(value: p).frame(width: 160)
                    Text("\(b), \(Int(p * 100))%").foregroundColor(Theme.muted)
                } else {
                    ProgressView().controlSize(.small)
                    Text(b).foregroundColor(Theme.muted)
                }
                Spacer()
            } else {
                buttons
            }
        }.frame(height: 34)
    }

    @ViewBuilder private var buttons: some View {
        switch model.screen {
        case .choose, .old, .wentBack: EmptyView()
        case .code:
            back(.choose); Spacer()
            Button { model.connect() } label: { ButtonLabel("Connect", .right) }
                .buttonStyle(MainButton()).keyboardShortcut(.defaultAction).disabled(!model.codeIsComplete)
        case .connection:
            back(.code); Spacer()
            Button { model.setUp() } label: { ButtonLabel("Set up this Mac", .right) }
                .buttonStyle(MainButton()).keyboardShortcut(.defaultAction).disabled(!model.canSetUp)
        case .yours:
            Spacer()
            Button { model.switchOver() } label: { ButtonLabel("Switch to this Mac", .right) }
                .buttonStyle(MainButton()).disabled(!(model.didMessages && model.didAccess))
        case .result:
            Button { model.askGoBack = true } label: { ButtonLabel("Go back to the old Mac", .undo) }.buttonStyle(MainButton(prominent: false))
            Spacer()
            if !model.allGood {
                Button { model.checkAgain() } label: { ButtonLabel("Check again", .again) }.buttonStyle(MainButton())
            }
        }
    }

    private func back(_ to: MoveModel.Screen) -> some View {
        Button { model.problem = nil; model.screen = to } label: { ButtonLabel("Back", .left) }.buttonStyle(MainButton(prominent: false))
    }
}

struct ChooseView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Which Mac is this?", text: "Open this app on both Macs, on the same network. Start with the old one.") {
            VStack(spacing: 12) {
                choice(.tower, "The old Mac", "BlueBubbles runs here now. It keeps running until the new Mac is ready.") { model.beOld() }
                choice(.desktop, "The new Mac", "BlueBubbles is moving here.") { model.beNew() }
            }
        }
    }
    private func choice(_ icon: Icon, _ title: String, _ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                IconView(icon: icon, size: 32).foregroundColor(Theme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    Text(text).foregroundColor(Theme.muted)
                }
                Spacer()
                IconView(icon: .right).foregroundColor(Theme.muted)
            }.panel().contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct OldView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        switch model.oldState {
        case .waiting, .copied:
            Page(title: "Type this code on the new Mac",
                 text: "Open BlueBubbles Move there and choose The new Mac. Keep this app open until the move is finished.") {
                Text(Code.pretty(model.hostCode))
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity).padding(.vertical, 20).panel()
                Text(model.oldState == .waiting ? "Waiting for the new Mac. BlueBubbles is still running here."
                     : "Settings copied. BlueBubbles is still running here until you switch over on the new Mac.")
                    .foregroundColor(Theme.muted)
            }
        case .off:
            Page(title: "BlueBubbles is off on this Mac",
                 text: "The new Mac has taken over. Nothing was deleted here. Keep this app open until you've tested the new Mac, so you can still go back.") { EmptyView() }
        case .on:
            Page(title: "BlueBubbles is running here again", text: "You went back to this Mac. The code still works if you want to try again.") {
                Text(Code.pretty(model.hostCode)).font(.system(size: 24, weight: .semibold, design: .monospaced)).textSelection(.enabled)
            }
        }
    }
}

struct CodeView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Type the code from the old Mac", text: "Choose The old Mac in this app over there to see it. The code also locks the connection, so only this Mac can read your settings.") {
            TextField("ABCD-EFGH-JKMN", text: $model.typed)
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
                .textFieldStyle(.plain).padding(.horizontal, 14).frame(height: 52)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
                .disabled(model.busy != nil)
        }
    }
}

struct ConnectionView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: model.mustChange ? "Choose how your devices connect" : "Ready to set up", text: intro) {
            if model.mustChange {
                VStack(spacing: 12) {
                    option(!model.useOwn, "ngrok", "The easier choice. It needs a free account, which includes 1 GB a month.") { model.useOwn = false }
                    option(model.useOwn, "Your own address", "If you already have a domain or port forwarding for this Mac.") { model.useOwn = true }
                }
                if model.useOwn {
                    TextField("https://messages.example.com", text: $model.address).entry()
                } else if model.hasToken {
                    Text("Your ngrok token came across from the old Mac.").foregroundColor(Theme.muted)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        SecureField("Paste your ngrok authtoken", text: $model.token).entry()
                        Link(destination: URL(string: "https://dashboard.ngrok.com/get-started/your-authtoken")!) {
                            Text("Get your token from ngrok").foregroundColor(Theme.accent)
                        }
                    }
                }
            }
            Text((model.installed ? "BlueBubbles is already installed here. " : "This downloads BlueBubbles \(Release.version) (about 300 MB) from its GitHub page. ")
                 + "macOS will ask for your password, to stop this Mac sleeping and restart it after a power cut.")
                .foregroundColor(Theme.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }.disabled(model.busy != nil)
    }
    private var intro: String {
        model.mustChange
            ? "Your settings are here. The old Mac used \(Proxy.title(model.service)), which needs macOS \(Proxy.minimum(model.service)) or later. This Mac has macOS \(model.place.macOS), so pick another way."
            : "Your settings are here. Your devices will keep connecting through \(Proxy.title(model.service)), like before."
    }
    private func option(_ on: Bool, _ title: String, _ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconView(icon: on ? .radioOn : .radioOff, size: 22, filled: on).foregroundColor(on ? Theme.accent : Theme.muted)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(text).foregroundColor(Theme.muted)
                }
            }.panel().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct YoursView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: "Three things only you can do", text: "Tick the first two when they're done. Switching takes a minute or two, and your devices are offline while it happens. Don't open BlueBubbles yourself yet.") {
            VStack(spacing: 10) {
                row($model.didMessages, .chat, "Sign in to Messages", "Use the same Apple Account, turn on Messages in iCloud and send a test message.", "Open") { model.openMessages() }
                row($model.didAccess, .shield, "Turn on Full Disk Access", "Drag BlueBubbles from the Finder window into the list.", "Open") { model.openAccess() }
                HStack(spacing: 12) {
                    Color.clear.frame(width: 24, height: 24)
                    IconView(icon: .phone, size: 24).foregroundColor(Theme.accent)
                    words("Turn on Text Message Forwarding", "On your iPhone, for green bubbles. Skip it if you only use iMessage.")
                }.panel()
            }
            Notes(notes: model.notes)
        }.disabled(model.busy != nil)
    }
    private func words(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(text).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func row(_ on: Binding<Bool>, _ icon: Icon, _ title: String, _ text: String, _ button: String, _ action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Button { on.wrappedValue.toggle() } label: {
                IconView(icon: on.wrappedValue ? .boxOn : .boxOff, size: 24, filled: on.wrappedValue)
                    .foregroundColor(on.wrappedValue ? Theme.accent : Theme.muted).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(on.wrappedValue ? "Done" : "Not done")
            IconView(icon: icon, size: 24).foregroundColor(Theme.accent)
            words(title, text)
            Spacer(minLength: 8)
            Button(button, action: action).buttonStyle(MainButton(prominent: false))
        }.panel()
    }
}

struct Notes: View {
    let notes: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(notes, id: \.self) { Text($0).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct ResultView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        Page(title: model.allGood ? "BlueBubbles has moved" : "Almost there",
             text: model.allGood
                ? "Last test: turn Wi-Fi off on your phone, then send and receive a text and a photo. Restart this Mac and try once more. Keep the old Mac as it is for a few days."
                : "BlueBubbles is off on the old Mac. Fix what's marked below and check again, or go back.") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(model.checks) { c in
                    HStack(alignment: .top, spacing: 10) {
                        IconView(icon: c.good ? .good : .attention, size: 18, filled: true).foregroundColor(c.good ? Theme.safe : Theme.caution)
                            .accessibilityHidden(false).accessibilityLabel(c.good ? "Works" : "Needs attention")
                        Text(c.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.panel()
            Notes(notes: model.notes)
        }
    }
}
