import AppKit
import SwiftUI

final class MoveModel: ObservableObject {
    enum Screen { case choose, old, code, connection, yours, result, wentBack }
    enum OldState { case waiting, copied, off, on }

    @Published var screen = Screen.choose
    @Published var busy: String?
    @Published var progress: Double?
    @Published var problem: String?

    @Published var guide: GuideID? {
        didSet {
            problem = nil; step = 0; showsCode = false; newPassword = ""
            if [.phone, .privateAPI].contains(guide) { readServer() }
            if guide == .domain && oldValue != .cloudflare { readServer(); if usesNgrok { address = "" } }
        }
    }
    @Published var step = 0

    // Tools
    @Published var showsCode = false
    @Published var phoneCode = ""
    @Published var domainReason = ""
    @Published var domainZone = ""
    @Published var canceller: Canceller?
    @Published var newPassword = ""
    @Published var sipOff = false
    @Published var apiOn = false
    @Published var askRecovery: Bool?
    @Published var newVersion: String?

    // Old Mac
    @Published var askUseOld = false
    @Published var oldState = OldState.waiting
    @Published var hostCode = ""
    private var host: Host?

    // New Mac
    @Published var typed = "" { didSet { let p = Code.pretty(typed); if p != typed { typed = p } } }
    @Published var service = ""
    @Published var hasToken = false
    @Published var useOwn = false
    @Published var token = ""
    @Published var address = ""
    @Published var didMessages = false
    @Published var didAccess = false
    @Published var hadPrivateAPI = false
    @Published var notes: [String] = []
    @Published var checks: [Check] = [] { didSet { readServer() } }
    @Published var ticked = Set<SetupStep>()
    @Published var security: [Check] = []
    @Published var askGoBack = false
    /// Opened again after the move, so there's no link to the old Mac.
    @Published var resumed = false
    private var moved: MovedFiles?

    let place: Place
    var checkWait = 90
    private var awake: NSObjectProtocol?

    init(place: Place = .current()) { self.place = place }

    // MARK: Checklist

    private static let ticks = "ticked"
    func loadTicks() { ticked = Set((UserDefaults.standard.stringArray(forKey: Self.ticks) ?? []).compactMap(SetupStep.init)) }
    func tick(_ step: SetupStep, _ on: Bool) {
        if on { ticked.insert(step) } else { ticked.remove(step) }
        UserDefaults.standard.set(ticked.map(\.rawValue).sorted(), forKey: Self.ticks)
    }
    var items: [SetupItem] { Checklist.items(checks, sipOff: sipOff, apiOn: apiOn, ticked: ticked) }
    /// The first thing left to do. Its button stands out.
    var next: SetupStep? { items.first { $0.state == .problem }?.step ?? items.first { $0.state == .todo }?.step }
    func open(_ item: SetupItem) {
        guard let g = item.guide else { return }
        help(g)
        if g == .afterwards { step = item.step == .test ? 1 : item.step == .restart ? 2 : 3 }
    }

    private var lastLook = Date.distantPast
    /// Runs whenever the app comes to the front, but asks GitHub once an hour at most.
    func lookForUpdate() {
        guard Date().timeIntervalSince(lastLook) > 3600 else { return }
        lastLook = Date()
        guard let mine = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return }
        Updates.check(current: mine) { v in DispatchQueue.main.async { self.newVersion = v } }
    }

    private func work(_ label: String, _ body: @escaping () throws -> Void, then: @escaping () -> Void) {
        guard busy == nil else { return }
        busy = label; problem = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var failure: String?
            do { try body() } catch { failure = error.localizedDescription }
            DispatchQueue.main.async {
                self.busy = nil; self.progress = nil; self.canceller = nil
                if let f = failure { self.problem = f } else { then() }
            }
        }
    }
    private func show(_ step: String, _ p: Double) { main { if self.busy != nil { self.busy = step; self.progress = p } } }
    private func main(_ body: @escaping () -> Void) { DispatchQueue.main.async(execute: body) }
    private func stayUp() {
        if awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Moving BlueBubbles") }
    }

    // MARK: Old Mac

    func beOld() {
        problem = nil
        guard place.hasServer else {
            problem = "There are no BlueBubbles settings here. Sign in as the user that runs BlueBubbles, or choose the other option."
            return
        }
        stayUp()
        let place = self.place
        let h = Host { [weak self] ask in
            let reply = answerAsOldMac(place, ask)
            if reply.error == nil {
                self?.main { self?.oldState = ask == .settings ? .copied : ask == .switchOff ? .off : .on }
            }
            return reply
        }
        h.failed = { [weak self] e in self?.main { self?.problem = "Couldn't open the connection for the other Mac. (\(e))" } }
        h.start()
        host = h; hostCode = h.code; oldState = place.wasSwitchedOff ? .off : .waiting; screen = .old
    }

    func useOldAgain() {
        let place = self.place
        work("Starting BlueBubbles", { try place.resumeServer() }, then: { self.oldState = .on })
    }

    // MARK: New Mac

    func beNew() { problem = nil; stayUp(); screen = .code }
    var codeIsComplete: Bool { Code.clean(typed).count == Code.length }
    private var caller: Caller { Caller(code: Code.clean(typed)) }

    func connect() {
        let caller = self.caller
        var got: MovedFiles?, service = "", token = false, privateAPI = false
        work("Copying the settings", {
            guard let m = try caller.ask(.settings).bundle else { throw Problem("The old Mac didn't send its settings.") }
            service = try m.setting("proxy_service")
            token = try !m.setting("ngrok_key").isEmpty
            privateAPI = try m.setting("enable_private_api") == "1" || m.setting("enable_ft_private_api") == "1"
            got = m
        }, then: {
            self.moved = got; self.service = service; self.hasToken = token; self.hadPrivateAPI = privateAPI
            self.screen = .connection
        })
    }

    var mustChange: Bool { Proxy.minimum(service) > place.macOS }
    var installed: Bool { FileManager.default.fileExists(atPath: place.app) }
    private var cleanAddress: String {
        var a = address.trimmingCharacters(in: .whitespaces)
        while a.hasSuffix("/") { a.removeLast() }
        if !a.isEmpty && !a.contains("://") { a = "https://" + a }
        return a
    }
    var addressIsReady: Bool {
        guard let u = URL(string: cleanAddress), let host = u.host else { return false }
        return !host.isEmpty && ["http", "https"].contains(u.scheme ?? "")
    }
    var canSetUp: Bool {
        if !mustChange { return true }
        if useOwn { return addressIsReady }
        return hasToken || !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func setUp() {
        guard let moved = moved else { return }
        let place = self.place
        let connection: Connection = !mustChange ? .keep
            : useOwn ? .own(address: cleanAddress) : .ngrok(token: token.trimmingCharacters(in: .whitespacesAndNewlines))
        var notes: [String] = []
        work(installed ? "Setting up" : "Downloading BlueBubbles", {
            try place.install { p in self.show("Downloading BlueBubbles, \(Int(p * 100))%", p) }
            self.main { self.progress = nil; self.busy = "Setting up" }
            try moved.restore(to: place, connection: connection)
            if !place.stayAwake() { notes.append("This Mac may still go to sleep. Turn that off in its Energy settings.") }
            if place.fileVaultIsOn { notes.append("FileVault is on, so after a restart BlueBubbles stays off until someone logs in.") }
        }, then: {
            self.didMessages = false; self.didAccess = false
            if self.hadPrivateAPI { notes.append("Private API was on. It's off here until you set it up on this Mac.") }
            self.notes = notes; self.screen = .yours
        })
    }

    func openMessages() { place.change("/usr/bin/open", ["-a", "Messages"]) }
    func openAccess() {
        place.change("/usr/bin/open", ["-R", place.app])
        place.change("/usr/bin/open", ["x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"])
    }

    func switchOver() {
        let place = self.place, caller = self.caller, wait = checkWait
        var checks: [Check] = [], security: [Check] = [], note: String?, stopped = false
        work("Stopping BlueBubbles on the old Mac", {
            note = try caller.ask(.switchOff).note
            stopped = true
            self.main { self.busy = "Starting BlueBubbles here" }
            do { try place.startServer() } catch { checks = [Check(.problem, error.localizedDescription, guide: .noAnswer)]; return }
            self.main { self.busy = "Checking that it works" }
            checks = place.check(wait: wait, step: self.show); security = place.securityChecks()
        }, then: {
            if let n = note { self.notes.append(n) }
            SetupStep.allCases.filter { $0.isTicked }.forEach { self.tick($0, false) }
            self.tick(.messages, true)
            if stopped { self.checks = checks; self.security = security; self.screen = .result }
        })
    }

    /// Private API is optional, so it doesn't count here.
    var allGood: Bool { !checks.isEmpty && checks.allSatisfy { $0.good || $0.step == .sip || $0.step == .privateAPI } }

    func checkAgain() {
        // macOS only applies Full Disk Access when an app starts.
        let place = self.place, restart = checks.contains { !$0.good && $0.guide == .access }
        check("Checking that it works") { if restart { _ = try place.stopServer() }; try place.startServer(); try place.resumeTunnel() }
    }

    func saveToken() {
        let place = self.place, token = self.token.trimmingCharacters(in: .whitespacesAndNewlines)
        service = "ngrok"
        check("Trying the new token") { try place.setNgrokToken(token) }
    }

    /// Opens the checks again on a Mac that has already moved.
    func resume() {
        stayUp(); resumed = true; notes = []
        service = (try? Settings(place.db, readOnly: true))?["proxy_service"] ?? ""
        check("Checking BlueBubbles") {}
    }

    private func check(_ label: String, then next: GuideID? = nil, _ first: @escaping () throws -> Void) {
        let place = self.place, wait = checkWait
        var checks: [Check] = [], security: [Check] = []
        work(label, { try first(); checks = place.check(wait: wait, step: self.show); security = place.securityChecks() }, then: {
            self.checks = checks; self.security = security; self.token = ""; self.screen = .result; self.guide = next
        })
    }

    // MARK: Tools

    private func readServer() {
        let s = try? Settings(place.db, readOnly: true)
        address = s?["server_address"] ?? ""
        phoneCode = phoneLink(password: s?["password"] ?? "", address: address, firebase: FileManager.default.contents(atPath: place.data + "/FCM/client.json"))
        sipOff = place.sipIsOff; apiOn = place.privateAPIIsOn
    }

    /// Opens a walkthrough, or the one that fits how this Mac connects.
    func help(_ id: GuideID) { guide = id == .noAddress && service(is: "dynamic-dns") ? .domain : id }
    var walkthrough: Guide? { guide.flatMap { Guide.of($0, macOS: place.macOS, appleChip: place.isAppleChip) } }
    var wantsToken: Bool { guide == .useNgrok && step == (walkthrough?.steps.count ?? 0) - 1 }
    var passwordIsReady: Bool { Password.isStrong(newPassword) }

    func saveAddress() {
        let place = self.place, a = cleanAddress, name = addressHost
        var why: String?, zone = "", checks: [Check] = [], security: [Check] = []
        let wait = checkWait
        work("Looking at your address", {
            switch try place.look(at: a) {
            case .needsTunnel(let reason): why = reason; zone = place.cloudflareZone(name) ?? name; return
            case .answers: break
            }
            self.main { self.busy = "Making sure it leads to this Mac" }
            do { try place.setOwnAddress(a) } catch let e as AnotherServer { why = e.errorDescription; zone = place.cloudflareZone(name) ?? name; return }
            checks = place.check(wait: wait, step: self.show); security = place.securityChecks()
        }, then: {
            if let w = why { self.domainReason = w; self.domainZone = zone; self.guide = .cloudflare; return }
            self.checks = checks; self.security = security; self.screen = .result; self.guide = nil
        })
    }
    func connectCloudflare() {
        let place = self.place, a = cleanAddress, c = Canceller()
        canceller = c
        check("Connecting your domain") {
            try place.setUpTunnel(a, cancel: c, step: self.show)
            self.main { self.canceller = nil; self.progress = nil; self.busy = "Saving your address" }
            try place.setOwnAddress(a)
        }
    }
    func cancel() { canceller?.cancel(); canceller = nil; busy = "Stopping" }
    var addressHost: String { URL(string: cleanAddress)?.host ?? "" }
    func savePassword() {
        let place = self.place, p = newPassword
        check("Changing the password", then: .phone) { try place.setPassword(p) }
    }
    func turnPrivateAPI(_ on: Bool, then next: GuideID? = nil) {
        let place = self.place
        check(on ? "Turning on Private API" : "Turning off Private API", then: next) { try place.setPrivateAPI(on) }
    }

    private static let waiting = "waitingForRecovery"
    func goToRecovery(turningOff: Bool) {
        let place = self.place
        UserDefaults.standard.set(true, forKey: Self.waiting)
        work("Preparing this Mac", { try place.goToRecovery(turningOff: turningOff) }, then: {})
    }
    /// Picks up where it left off after Recovery.
    func continueAfterRestart() {
        guard UserDefaults.standard.bool(forKey: Self.waiting), place.isServing else { return }
        UserDefaults.standard.removeObject(forKey: Self.waiting)
        resumed = true; guide = .privateAPI
    }

    var usesNgrok: Bool { service(is: "ngrok") }
    private func service(is name: String) -> Bool { (try? Settings(place.db, readOnly: true))?["proxy_service"] == name }

    func open(_ target: Guide.Target) {
        switch target {
        case .messages: openMessages()
        case .access: openAccess()
        case .server: place.change("/usr/bin/open", [place.app])
        case .guide(let id): guide = id
        case .recovery(let off): askRecovery = off
        case .web(let url): place.change("/usr/bin/open", [url])
        }
    }

    func goBack() {
        let place = self.place, caller = self.caller
        work("Going back to the old Mac", { _ = try place.stopServer(); _ = try caller.ask(.switchOn) }, then: { self.screen = .wentBack })
    }
}
