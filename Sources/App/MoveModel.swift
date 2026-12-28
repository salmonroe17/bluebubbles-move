import AppKit
import SwiftUI

final class MoveModel: ObservableObject {
    enum Screen { case choose, old, code, connection, yours, result, wentBack }
    enum OldState { case waiting, copied, off, on }

    @Published var screen = Screen.choose
    @Published var busy: String?
    @Published var progress: Double?
    @Published var problem: String?

    // Old Mac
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
    @Published var checks: [Check] = []
    @Published var askGoBack = false
    private var moved: MovedFiles?

    let place: Place
    var checkWait = 90
    private var awake: NSObjectProtocol?

    init(place: Place = .current()) { self.place = place }

    private func work(_ label: String, _ body: @escaping () throws -> Void, then: @escaping () -> Void) {
        guard busy == nil else { return }
        busy = label; problem = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var failure: String?
            do { try body() } catch { failure = error.localizedDescription }
            DispatchQueue.main.async {
                self.busy = nil; self.progress = nil
                if let f = failure { self.problem = f } else { then() }
            }
        }
    }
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
        host = h; hostCode = h.code; screen = .old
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
        return a
    }
    var canSetUp: Bool {
        if !mustChange { return true }
        if useOwn { return (URL(string: cleanAddress)?.host ?? "").isEmpty == false && ["http", "https"].contains(URL(string: cleanAddress)?.scheme ?? "") }
        return hasToken || !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func setUp() {
        guard let moved = moved else { return }
        let place = self.place
        let connection: Connection = !mustChange ? .keep
            : useOwn ? .own(address: cleanAddress) : .ngrok(token: token.trimmingCharacters(in: .whitespacesAndNewlines))
        var notes: [String] = []
        work(installed ? "Setting up" : "Downloading BlueBubbles", {
            try place.install { p in self.main { if self.busy != nil { self.progress = p } } }
            self.main { self.progress = nil; self.busy = "Setting up" }
            try moved.restore(to: place, connection: connection)
            if !place.stayAwake() { notes.append("This Mac may still go to sleep. Turn that off in its Energy settings.") }
            if place.fileVaultIsOn { notes.append("FileVault is on, so after a restart BlueBubbles stays off until someone logs in.") }
        }, then: {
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
        var checks: [Check] = [], note: String?, stopped = false
        work("Stopping BlueBubbles on the old Mac", {
            note = try caller.ask(.switchOff).note
            stopped = true
            self.main { self.busy = "Starting BlueBubbles here" }
            do { try place.startServer() } catch { checks = [Check(good: false, text: error.localizedDescription)]; return }
            self.main { self.busy = "Checking that it works" }
            checks = place.check(wait: wait)
        }, then: {
            if let n = note { self.notes.append(n) }
            if stopped { self.checks = checks; self.screen = .result }
        })
    }

    var allGood: Bool { !checks.isEmpty && checks.allSatisfy { $0.good } }

    func checkAgain() {
        let place = self.place, wait = checkWait
        // macOS only applies Full Disk Access when an app starts.
        let restart = self.checks.contains { !$0.good && $0.text.contains("Full Disk Access") }
        var checks: [Check] = []
        work("Checking that it works", { if restart { _ = try place.stopServer() }; try place.startServer(); checks = place.check(wait: wait) }, then: { self.checks = checks })
    }

    func goBack() {
        let place = self.place, caller = self.caller
        work("Going back to the old Mac", { _ = try place.stopServer(); _ = try caller.ask(.switchOn) }, then: { self.screen = .wentBack })
    }
}
