import SwiftUI

struct RootView: View {
    @ObservedObject var model: MoveModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                Group {
                if let g = model.walkthrough { GuideView(model: model, guide: g) }
                else if model.guide == .phone { PhoneTool(model: model) }
                else if model.guide == .password { PasswordTool(model: model) }
                else if model.guide == .domain { DomainTool(model: model) }
                else if model.guide == .cloudflare { CloudflareTool(model: model) }
                else if model.guide == .noAddress { AddressTool(model: model) }
                else if model.guide == .privateAPI { PrivateAPITool(model: model) }
                else {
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
                }.frame(maxWidth: .infinity, alignment: .topLeading).padding(.bottom, 4)
            }.id("\(model.screen) \(model.guide?.rawValue ?? "") \(model.step)")
            Color.clear.frame(height: 16)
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
        .frame(maxWidth: 760)
        .padding(32)
        .frame(minWidth: 600, maxWidth: .infinity, minHeight: 480, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if let v = model.newVersion { UpdateButton(version: v) { model.open(.web(Updates.page.absoluteString)) } }
        }
        .background(Theme.background)
        .preferredColorScheme(.dark)
        .alert("Go back to the old Mac?", isPresented: $model.askGoBack) {
            Button("Go back") { model.goBack() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This stops BlueBubbles here and starts it again on the old Mac.") }
        .alert(model.askRecovery == false ? "Turn SIP back on?" : "Turn off SIP?", isPresented: Binding(get: { model.askRecovery != nil }, set: { if !$0 { model.askRecovery = nil } })) {
            Button(model.place.isAppleChip ? "Prepare this Mac" : "Restart now") { model.goToRecovery(turningOff: model.askRecovery ?? true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(recoveryWarning)
        }
        .alert("Use this Mac again?", isPresented: $model.askUseOld) {
            Button("Use this Mac") { model.useOldAgain() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Quit BlueBubbles on the new Mac first. If both run at once, your devices won't know which one to use.") }
    }
}

struct UpdateButton: View {
    let version: String, action: () -> Void
    var body: some View {
        Button(action: action) {
            IconView(icon: .download, size: 20).foregroundColor(Theme.ink).frame(width: 34, height: 34)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
                .overlay(alignment: .topTrailing) { Circle().fill(Theme.alert).frame(width: 11, height: 11).offset(x: 4, y: -4) }
        }
        .buttonStyle(.plain).padding(16)
        .help("Version \(version) of this app is out. Click to download it, and use the same version on both Macs.")
        .accessibilityLabel("Download version \(version) of this app")
    }
}

extension RootView {
    var recoveryWarning: String {
        let risk = model.askRecovery == false ? "This also restores the check on what code apps can load."
            : "Without SIP, bad software can change macOS itself. This also relaxes a check on what code apps can load."
        return model.place.isAppleChip ? risk : risk + " This Mac restarts straight away, so save your work first."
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
                    Text(b).monospacedDigit().lineLimit(1).truncationMode(.middle).foregroundColor(Theme.muted)
                } else {
                    ProgressView().controlSize(.small)
                    Text(b).foregroundColor(Theme.muted)
                }
                Spacer()
                if model.canceller != nil { Button { model.cancel() } label: { ButtonLabel("Cancel", .left) }.buttonStyle(MainButton(prominent: false)).keyboardShortcut(.cancelAction) }
            } else {
                buttons
            }
        }.frame(height: 34)
    }

    @ViewBuilder private var buttons: some View {
        if let g = model.walkthrough {
            let last = model.step >= g.steps.count - 1, step = g.steps[min(model.step, g.steps.count - 1)]
            Button { if model.step > 0 { model.step -= 1 } else { model.guide = nil } } label: { ButtonLabel("Back", .left) }
                .buttonStyle(MainButton(prominent: false)).keyboardShortcut(.cancelAction)
            Spacer()
            if let b = step.button {
                Button { model.open(b.target) } label: { ButtonLabel(b.text, .out) }.buttonStyle(MainButton(prominent: last))
            }
            if model.wantsToken {
                Button { model.saveToken() } label: { ButtonLabel("Save and check", .right) }.buttonStyle(MainButton())
                    .disabled(model.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else if !last {
                Button { model.step += 1 } label: { ButtonLabel("Next", .right) }.buttonStyle(MainButton()).keyboardShortcut(.defaultAction)
            } else if step.button == nil {
                Button { model.guide = nil } label: { ButtonLabel("Done", .tick) }.buttonStyle(MainButton()).keyboardShortcut(.defaultAction)
            }
        } else if let tool = model.guide {
            Button { model.guide = tool == .cloudflare ? .domain : nil } label: { ButtonLabel("Back", .left) }.buttonStyle(MainButton(prominent: false)).keyboardShortcut(.cancelAction)
            Spacer()
            switch tool {
            case .cloudflare:
                Button { model.connectCloudflare() } label: { ButtonLabel("Connect it for me", .right) }.buttonStyle(MainButton())
            case .domain:
                Button { model.saveAddress() } label: { ButtonLabel("Connect", .right) }.buttonStyle(MainButton()).disabled(!model.addressIsReady)
            case .password:
                Button { model.savePassword() } label: { ButtonLabel("Save and check", .right) }.buttonStyle(MainButton()).disabled(!model.passwordIsReady)
            case .privateAPI:
                if model.apiOn {
                    Button { model.turnPrivateAPI(false, then: model.sipOff ? .recoveryOn : nil) } label: { ButtonLabel(model.sipOff ? "Turn off, then SIP back on" : "Turn Private API off", .undo) }.buttonStyle(MainButton(prominent: false))
                } else if model.sipOff {
                    Button { model.guide = .recoveryOn } label: { ButtonLabel("Turn SIP back on", .shield) }.buttonStyle(MainButton(prominent: false))
                    Button { model.turnPrivateAPI(true) } label: { ButtonLabel("Turn on Private API", .right) }.buttonStyle(MainButton())
                }
                if !model.sipOff { Button { model.guide = .recoveryOff } label: { ButtonLabel("Turn SIP off", .right) }.buttonStyle(MainButton()) }
            default: EmptyView()
            }
        } else {
        switch model.screen {
        case .choose, .wentBack: EmptyView()
        case .old:
            if model.oldState == .off {
                Button { model.askUseOld = true } label: { ButtonLabel("Use this Mac again", .undo) }.buttonStyle(MainButton(prominent: false))
            }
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
            if model.resumed { back(.choose) }
            else { Button { model.askGoBack = true } label: { ButtonLabel("Go back to the old Mac", .undo) }.buttonStyle(MainButton(prominent: false)) }
            Spacer()
            Button { model.checkAgain() } label: { ButtonLabel("Check again", .again) }.buttonStyle(MainButton(prominent: false))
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
                Choice(.tower, "The old Mac", "BlueBubbles runs here now. It keeps running until the new Mac is ready.") { model.beOld() }
                Choice(.desktop, "The new Mac", "BlueBubbles is moving here.") { model.beNew() }
                if model.place.isServing {
                    Choice(.good, "Setup checklist", "Already moved? See what's done, what's left and how to do each step.") { model.resume() }
                }
            }.disabled(model.busy != nil)
            HelpButton("How the move works") { model.guide = .overview }
        }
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
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("https://messages.example.com", text: $model.address).entry()
                        HelpButton("What this needs") { model.guide = .ownAddress }
                    }
                } else if model.hasToken {
                    Text("Your ngrok token came across from the old Mac.").foregroundColor(Theme.muted)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        SecureField("Paste your ngrok authtoken", text: $model.token).entry()
                        HelpButton("How to get your token") { model.guide = .ngrok }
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
                row($model.didMessages, .chat, "Sign in to Messages", "Use the same Apple Account as on the old Mac.", .messages)
                row($model.didAccess, .shield, "Turn on Full Disk Access", "This lets BlueBubbles read your messages.", .access)
                HStack(spacing: 12) {
                    Color.clear.frame(width: 24, height: 24)
                    IconView(icon: .phone, size: 24).foregroundColor(Theme.accent)
                    words("Turn on Text Message Forwarding", "For green bubbles, if you have an iPhone. Otherwise, skip it.")
                    Spacer(minLength: 8)
                    show(.forwarding)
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
    private func row(_ on: Binding<Bool>, _ icon: Icon, _ title: String, _ text: String, _ guide: GuideID) -> some View {
        HStack(spacing: 12) {
            Button { on.wrappedValue.toggle() } label: {
                IconView(icon: on.wrappedValue ? .boxOn : .boxOff, size: 24, filled: on.wrappedValue)
                    .foregroundColor(on.wrappedValue ? Theme.accent : Theme.muted).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(on.wrappedValue ? "Done" : "Not done")
            IconView(icon: icon, size: 24).foregroundColor(Theme.accent)
            words(title, text)
            Spacer(minLength: 8)
            show(guide)
        }.panel()
    }
    private func show(_ guide: GuideID) -> some View {
        Button("Show me how") { model.guide = guide }.buttonStyle(MainButton(prominent: false)).fixedSize()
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
        Page(title: title, text: text) {
            if model.checks.contains(where: { $0.step == .server }) {
                ForEach(SetupStep.groups, id: \.title) { g in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(g.title).font(.system(size: 15, weight: .semibold))
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(model.items.filter { g.steps.contains($0.step) }) { SetupRow(model: model, item: $0) }
                        }.panel()
                    }
                }
            } else { list(model.checks) }
            if !model.security.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Security").font(.system(size: 15, weight: .semibold))
                    list(model.security)
                }
            }
            if model.checks.first?.good == true { more }
            Notes(notes: model.notes)
        }.disabled(model.busy != nil)
    }
    private var title: String {
        model.allGood ? (model.resumed ? "BlueBubbles is working" : "BlueBubbles has moved") : (model.resumed ? "Something needs fixing" : "Almost there")
    }
    private var text: String {
        if model.allGood { return "Your devices can use this Mac now. The highlighted button is the next thing to do." }
        return "Start with the highlighted button, then click Check again." + (model.resumed ? "" : " BlueBubbles is off on the old Mac, and you can go back to it.")
    }
    private var more: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Change something").font(.system(size: 15, weight: .semibold))
            VStack(alignment: .leading, spacing: 14) {
                HelpButton("Use your own domain", icon: .globe) { model.guide = .domain }
                HelpButton("Change the server password", icon: .key) { model.guide = .password }
                if model.apiOn || model.sipOff { HelpButton("Turn off Private API or SIP", icon: .shield) { model.guide = .privateAPI } }
            }.panel()
        }
    }
    private func list(_ checks: [Check]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(checks) { c in CheckRow(check: c) { model.help($0) } }
        }.panel()
    }
}

struct SetupRow: View {
    @ObservedObject var model: MoveModel
    let item: SetupItem
    private var canTick: Bool { item.step.isTicked && item.state != .waiting || item.step == .messages && (item.state == .todo || model.ticked.contains(.messages)) }
    private var title: String {
        switch item.step {
        case .server: return "BlueBubbles is running"
        case .access: return "Turn on Full Disk Access"
        case .messages: return "Sign in to Messages"
        case .address: return "Give this Mac an address"
        case .notifications: return "Notifications"
        case .phone: return "Connect your phone"
        case .forwarding: return "Turn on Text Message Forwarding"
        case .test: return "Test it with Wi-Fi off"
        case .sip: return "Turn SIP off"
        case .privateAPI: return "Turn on Private API"
        case .phoneAPI: return "Turn it on in the phone app too"
        case .restart: return "Restart this Mac"
        case .clear: return "Clear the old Mac"
        }
    }
    private var status: String {
        switch item.state { case .done: return "Done"; case .todo: return "Not done"; case .problem: return "Needs fixing"; case .waiting: return "Not yet" }
    }
    private var mark: some View {
        let done = item.state == .done
        let icon: Icon = item.state == .problem ? .attention : canTick ? (done ? .boxOn : .boxOff) : done ? .good : .radioOff
        return IconView(icon: icon, size: 22, filled: done || item.state == .problem)
            .foregroundColor(done ? Theme.safe : item.state == .problem ? Theme.caution : Theme.muted)
    }
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if canTick {
                Button { model.tick(item.step, item.state != .done) } label: { mark.contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(status)
            } else { mark.accessibilityHidden(false).accessibilityLabel(status) }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                if item.text != "Done" { Text(item.text).foregroundColor(Theme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            }.opacity(item.state == .waiting ? 0.6 : 1)
            Spacer(minLength: 8)
            if item.guide != nil && item.state != .done && item.state != .waiting {
                Button(item.state == .problem ? "Fix this" : "Show me how") { model.open(item) }
                    .buttonStyle(MainButton(prominent: item.step == model.next)).fixedSize()
            }
        }
    }
}

struct CheckRow: View {
    let check: Check, help: (GuideID) -> Void
    private var icon: Icon {
        switch check.level { case .good: return .good; case .advice: return .shieldWarning; case .problem: return .attention }
    }
    private var meaning: String {
        switch check.level { case .good: return "Works"; case .advice: return "Worth improving"; case .problem: return "Needs attention" }
    }
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            IconView(icon: icon, size: 18, filled: true).foregroundColor(check.level == .good ? Theme.safe : Theme.caution)
                .accessibilityHidden(false).accessibilityLabel(meaning)
            Text(check.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let g = check.guide {
                if check.level == .advice { HelpButton("What to do") { help(g) }.fixedSize() }
                else { HelpButton("Fix this", icon: .wrench) { help(g) }.fixedSize() }
            }
        }
    }
}

struct Choice: View {
    let icon: Icon, title: String, text: String, action: () -> Void
    init(_ icon: Icon, _ title: String, _ text: String, _ action: @escaping () -> Void) { self.icon = icon; self.title = title; self.text = text; self.action = action }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                IconView(icon: icon, size: 32).foregroundColor(Theme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    Text(text).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                IconView(icon: .right).foregroundColor(Theme.muted)
            }.panel().contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
