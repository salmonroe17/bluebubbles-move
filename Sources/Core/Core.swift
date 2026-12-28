import Foundation
import SQLite3

struct Problem: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

let agentLabel = "com.bluebubbles.server"

/// Where things are on this Mac. The overrides let tests use a made-up Mac.
struct Place {
    var home: String
    var app: String
    var macOS: Int
    /// When set, commands that change the Mac are written here and not run.
    var pretendLog: String?
    var sipOverride: Bool? = nil
    /// A stand-in for Cloudflare's tool, for the tests.
    var tunnelOverride: String? = nil

    static func current() -> Place {
        let env = ProcessInfo.processInfo.environment
        return Place(home: env["BBM_HOME"] ?? NSHomeDirectory(),
                     app: env["BBM_APP"] ?? "/Applications/BlueBubbles.app",
                     macOS: env["BBM_MACOS"].flatMap(Int.init)
                        ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                     pretendLog: env["BBM_PRETEND"], sipOverride: env["BBM_SIP"].map { $0 == "off" })
    }

    var data: String { home + "/Library/Application Support/bluebubbles-server" }
    var db: String { data + "/config.db" }
    var agent: String { home + "/Library/LaunchAgents/\(agentLabel).plist" }
    var agentOff: String { data + "/\(agentLabel).plist.off" }
    var hasServer: Bool { FileManager.default.fileExists(atPath: db) }
}

@discardableResult
func run(_ tool: String, _ args: [String], input: String = "") -> (code: Int32, out: String) {
    let p = Process(), out = Pipe(), inp = Pipe()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    p.standardInput = inp
    do { try p.run() } catch { return (127, "") }
    inp.fileHandleForWriting.write(Data(input.utf8))
    try? inp.fileHandleForWriting.close()
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self))
}

extension Place {
    /// Runs a command that changes this Mac.
    @discardableResult
    func change(_ tool: String, _ args: [String]) -> Int32 {
        guard let log = pretendLog else { return run(tool, args).code }
        let line = ([tool] + args).joined(separator: " ") + "\n"
        if let h = FileHandle(forWritingAtPath: log) {
            h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
        } else { try? line.write(toFile: log, atomically: true, encoding: .utf8) }
        return 0
    }
}

// MARK: - BlueBubbles' settings file

final class Settings {
    private var db: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(_ path: String, readOnly: Bool = false) throws {
        let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK else {
            sqlite3_close(db); db = nil
            throw Problem("Couldn't open the BlueBubbles settings.")
        }
        sqlite3_busy_timeout(db, 5000)
    }
    deinit { sqlite3_close(db) }

    subscript(name: String) -> String {
        var s: OpaquePointer?
        defer { sqlite3_finalize(s) }
        guard sqlite3_prepare_v2(db, "SELECT value FROM config WHERE name=?", -1, &s, nil) == SQLITE_OK else { return "" }
        sqlite3_bind_text(s, 1, name, -1, transient)
        guard sqlite3_step(s) == SQLITE_ROW, let c = sqlite3_column_text(s, 0) else { return "" }
        return String(cString: c)
    }

    func set(_ name: String, _ value: String) throws {
        var s: OpaquePointer?
        defer { sqlite3_finalize(s) }
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO config(name,value) VALUES(?,?)", -1, &s, nil) == SQLITE_OK else {
            throw Problem("Couldn't read the BlueBubbles settings.")
        }
        sqlite3_bind_text(s, 1, name, -1, transient)
        sqlite3_bind_text(s, 2, value, -1, transient)
        guard sqlite3_step(s) == SQLITE_DONE else { throw Problem("Couldn't save a BlueBubbles setting.") }
    }

    var isSound: Bool {
        var s: OpaquePointer?
        defer { sqlite3_finalize(s) }
        guard sqlite3_prepare_v2(db, "PRAGMA integrity_check", -1, &s, nil) == SQLITE_OK,
              sqlite3_step(s) == SQLITE_ROW, let c = sqlite3_column_text(s, 0) else { return false }
        return String(cString: c) == "ok"
    }
}

/// Makes a private folder for one piece of work and removes it afterwards.
func withTemporaryFolder<T>(_ body: (String) throws -> T) throws -> T {
    let dir = NSTemporaryDirectory() + "bbmove-" + UUID().uuidString
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(atPath: dir) }
    return try body(dir)
}

// MARK: - Starting and stopping BlueBubbles

extension Place {
    private var pattern: String { app + "/Contents/MacOS/" }
    var isRunning: Bool { pretendLog == nil && run("/usr/bin/pgrep", ["-f", pattern]).code == 0 }

    private func waitUntilStopped(_ seconds: Int) -> Bool {
        for _ in 0..<seconds * 2 { if !isRunning { return true }; usleep(500_000) }
        return !isRunning
    }

    /// Stops BlueBubbles and its auto-start. Returns a note if something is left for the user.
    func stopServer() throws -> String? {
        let fm = FileManager.default
        // A normal quit lets it close its connections, and launchd doesn't restart after one.
        quitGently()
        _ = waitUntilStopped(15)
        if fm.fileExists(atPath: agent) {
            change("/bin/launchctl", ["bootout", "gui/\(getuid())/\(agentLabel)"])
            if fm.fileExists(atPath: agentOff) { try fm.removeItem(atPath: agentOff) }
            try fm.moveItem(atPath: agent, toPath: agentOff)
        }
        if !waitUntilStopped(5) {
            change("/usr/bin/pkill", ["-KILL", "-f", pattern])
            guard waitUntilStopped(5) else { throw Problem("BlueBubbles wouldn't stop. Quit it by hand, then try again.") }
        }
        if (try? Settings(db, readOnly: true))?["auto_start_method"] == "login-item",
           change("/usr/bin/osascript", ["-e", "tell application \"System Events\" to delete (every login item whose name is \"BlueBubbles\")"]) != 0 {
            return "BlueBubbles still opens at login on the old Mac. Remove it from Login Items there."
        }
        return nil
    }

    private func quitGently() {
        if pretendLog != nil { change("quit", [app]); return }
        RunningApps.quit(app)
    }

    func startServer() throws {
        let fm = FileManager.default
        let info = NSDictionary(contentsOfFile: app + "/Contents/Info.plist")
        guard let name = info?["CFBundleExecutable"] as? String else { throw Problem("The BlueBubbles app is missing or incomplete.") }
        if !fm.fileExists(atPath: agent) {
            // Matches the file BlueBubbles writes when you choose Launch Agent.
            let plist: [String: Any] = [
                "AssociatedBundleIdentifiers": ["com.BlueBubbles.BlueBubbles-Server"],
                "Label": agentLabel,
                "Program": app + "/Contents/MacOS/" + name,
                "RunAtLoad": true,
                "KeepAlive": ["SuccessfulExit": false, "Crashed": true],
            ]
            try fm.createDirectory(atPath: (agent as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                .write(to: URL(fileURLWithPath: agent))
            try Settings(db).set("auto_start_method", "launch-agent")
        }
        if isRunning { return }
        let me = "gui/\(getuid())"
        change("/bin/launchctl", ["enable", "\(me)/\(agentLabel)"])
        // While macOS is still closing the last one, it can say yes and start nothing. So look, and try again.
        for _ in 0..<10 {
            let ok = change("/bin/launchctl", ["bootstrap", me, agent]) == 0 || change("/bin/launchctl", ["kickstart", "\(me)/\(agentLabel)"]) == 0
            if pretendLog != nil && ok { return }
            sleep(2)
            if isRunning { return }
        }
        throw Problem("BlueBubbles didn't start. Open it from Applications and look at what it says, then check again.")
    }

    /// Puts the old Mac back to work.
    func resumeServer() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: agentOff) {
            if !fm.fileExists(atPath: agent) { try fm.moveItem(atPath: agentOff, toPath: agent) }
            try startServer()
        } else if change("/usr/bin/open", [app]) != 0 {
            throw Problem("Couldn't open BlueBubbles on the old Mac. Open it there by hand.")
        }
    }
}

// MARK: - What gets moved

struct MovedFiles: Codable {
    var macOS: Int
    var files: [String: Data]

    static func isAllowed(_ path: String) -> Bool {
        if path == "config.db" { return true }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return parts.count == 2 && ["FCM", "Certs"].contains(parts[0]) && !parts[1].isEmpty && !parts[1].hasPrefix(".")
    }

    var hasFirebase: Bool { files["FCM/client.json"] != nil && files["FCM/server.json"] != nil }

    static func read(from place: Place) throws -> MovedFiles {
        guard place.hasServer else { throw Problem("There are no BlueBubbles settings on the old Mac for this user.") }
        return try withTemporaryFolder { tmp in
            var files: [String: Data] = [:]
            // .backup is safe while BlueBubbles is using the file.
            let copy = tmp + "/config.db"
            guard run("/usr/bin/sqlite3", [place.db, ".backup '\(copy)'"]).code == 0,
                  try Settings(copy, readOnly: true).isSound else { throw Problem("Couldn't copy the BlueBubbles settings.") }
            files["config.db"] = try Data(contentsOf: URL(fileURLWithPath: copy))
            for dir in ["FCM", "Certs"] {
                for name in (try? FileManager.default.contentsOfDirectory(atPath: place.data + "/" + dir)) ?? [] {
                    let path = dir + "/" + name
                    if isAllowed(path), let d = FileManager.default.contents(atPath: place.data + "/" + path) { files[path] = d }
                }
            }
            return MovedFiles(macOS: place.macOS, files: files)
        }
    }
}

enum Proxy {
    /// The oldest macOS each service runs on, from the BlueBubbles 1.9.12 notes.
    static func minimum(_ name: String) -> Int { ["cloudflare": 15, "zrok": 14][name] ?? 11 }
    static func title(_ name: String) -> String {
        ["cloudflare": "Cloudflare", "zrok": "zrok", "ngrok": "ngrok", "dynamic-dns": "your own address",
         "lan-url": "your home network only"][name] ?? name
    }
}

enum Connection: Equatable {
    case keep
    case ngrok(token: String)
    case own(address: String)
}

extension MovedFiles {
    func setting(_ name: String) throws -> String {
        try withTemporaryFolder { tmp in
            try (files["config.db"] ?? Data()).write(to: URL(fileURLWithPath: tmp + "/c.db"))
            return try Settings(tmp + "/c.db")[name]
        }
    }

    /// Writes the settings to the new Mac. Anything already there is set aside.
    func restore(to place: Place, connection: Connection) throws {
        guard !place.isRunning else { throw Problem("BlueBubbles is open on this Mac. Quit it, then try again.") }
        guard files["config.db"] != nil, files.keys.allSatisfy(MovedFiles.isAllowed) else { throw Problem("The old Mac sent something unexpected.") }
        let fm = FileManager.default
        let private_: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        let staged = place.data + ".moving-" + UUID().uuidString
        do {
            for dir in ["", "/FCM", "/Certs"] {
                try fm.createDirectory(atPath: staged + dir, withIntermediateDirectories: true, attributes: private_)
            }
            for (path, d) in files {
                guard fm.createFile(atPath: staged + "/" + path, contents: d, attributes: [.posixPermissions: 0o600]) else {
                    throw Problem("Couldn't save the settings on this Mac.")
                }
            }
            let s = try Settings(staged + "/config.db")
            guard s.isSound else { throw Problem("The settings arrived damaged. Try again.") }
            switch connection {
            case .keep: if s["proxy_service"] != "dynamic-dns" { try s.set("server_address", "") }
            case .ngrok(let token):
                try s.set("proxy_service", "ngrok"); try s.set("server_address", "")
                if !token.isEmpty { try s.set("ngrok_key", token) }
            case .own(let address):
                try s.set("proxy_service", "dynamic-dns"); try s.set("server_address", address)
            }
            // These depend on the Mac itself, so they start off here.
            for name in ["enable_private_api", "enable_ft_private_api", "start_via_terminal", "auto_start"] { try s.set(name, "0") }
            try s.set("auto_start_method", "unset")
        } catch { try? fm.removeItem(atPath: staged); throw error }
        if fm.fileExists(atPath: place.data) {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmmss"
            try fm.moveItem(atPath: place.data, toPath: place.data + ".before-move-" + f.string(from: Date()) + "-" + UUID().uuidString.prefix(4))
        }
        try fm.moveItem(atPath: staged, toPath: place.data)
    }
}

// MARK: - Installing BlueBubbles

struct Release {
    var url: String, sha256: String, size: Int64
    static let version = "1.9.12"
    static var forThisMac: Release {
        let base = "https://github.com/BlueBubblesApp/bluebubbles-server/releases/download/v\(version)/BlueBubbles-\(version)"
        var arm: Int32 = 0, n = MemoryLayout<Int32>.size
        sysctlbyname("hw.optional.arm64", &arm, &n, nil, 0)
        return arm == 1
            ? Release(url: base + "-arm64.dmg", sha256: "923b562d2c945e7bb587576902f39af1456ec746b041090a397296e0786d5d43", size: 304909058)
            : Release(url: base + ".dmg", sha256: "6858a914e3d2e7fd40b1ecf5d24ea4789ea0e33af6b3ad2bf1a940e090abff57", size: 311244814)
    }
}

extension Place {
    func install(_ release: Release = .forThisMac, progress: @escaping (Double) -> Void) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: app) {
            guard run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app]).code == 0 || pretendLog != nil else {
                throw Problem("The BlueBubbles app already on this Mac looks damaged or changed. Move it to the Trash, then try again to get a fresh copy.")
            }
            return
        }
        try withTemporaryFolder { tmp in
            let dmg = tmp + "/bb.dmg", mount = tmp + "/mount", copy = app + ".installing"
            let finished = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                while finished.wait(timeout: .now() + 0.5) == .timedOut {
                    let got = ((try? fm.attributesOfItem(atPath: dmg))?[.size] as? Int64) ?? 0
                    progress(min(1, Double(got) / Double(release.size)))
                }
            }
            let r = run("/usr/bin/curl", ["-fsL", "--proto-redir", "=https", "--retry", "3", "-o", dmg, release.url])
            finished.signal()
            guard r.code == 0 else { throw Problem("The BlueBubbles download failed. Check the internet connection and try again.") }
            let sum = run("/usr/bin/shasum", ["-a", "256", dmg]).out.prefix(64)
            guard sum == release.sha256 else { throw Problem("The download doesn't match the published file, so it wasn't installed.") }
            try fm.createDirectory(atPath: mount, withIntermediateDirectories: true)
            guard run("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-mountpoint", mount, dmg]).code == 0 else {
                throw Problem("Couldn't open the BlueBubbles download.")
            }
            defer { run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount]) }
            try? fm.removeItem(atPath: copy)
            guard run("/usr/bin/ditto", [mount + "/BlueBubbles.app", copy]).code == 0 else {
                try? fm.removeItem(atPath: copy)
                throw Problem("Couldn't copy BlueBubbles to Applications. This needs an administrator account.")
            }
            guard run("/usr/bin/codesign", ["--verify", "--deep", "--strict", copy]).code == 0 else {
                try? fm.removeItem(atPath: copy)
                throw Problem("BlueBubbles failed its signature check, so it wasn't installed.")
            }
            try fm.moveItem(atPath: copy, toPath: app)
        }
    }

    /// Asks for the Mac password in macOS's own dialog. False if it was cancelled.
    func stayAwake() -> Bool {
        change("/usr/bin/osascript", ["-e", "do shell script \"pmset -a sleep 0; pmset -a autorestart 1 || true\" with administrator privileges"]) == 0
    }

    var fileVaultIsOn: Bool { run("/usr/bin/fdesetup", ["status"]).out.contains("FileVault is On") }
}

// MARK: - Checking the server

struct Check: Equatable, Identifiable {
    enum Level { case good, advice, problem }
    var level: Level, text: String, guide: GuideID?, step: SetupStep?
    var id: String { text }
    /// Advice is worth reading but doesn't mean something is broken.
    var good: Bool { level != .problem }
    init(_ level: Level, _ text: String, guide: GuideID? = nil, step: SetupStep? = nil) { self.level = level; self.text = text; self.guide = guide; self.step = step }
}

extension Place {
    /// A Mac can remember for half an hour that a new address doesn't exist. If this one can't be found,
    /// a public lookup shows whether other devices can already reach it.
    func http(_ url: String, password: String? = nil, body: Bool = false) -> String {
        let first = ask(url, password: password, body: body)
        guard first == "000", let u = URL(string: url), let host = u.host, host.contains("."), host.contains(where: { $0.isLetter }),
              let ip = run("/usr/bin/dig", ["+short", "+time=2", "+tries=1", "@1.1.1.1", host, "A"]).out.split(separator: "\n").last,
              ip.range(of: #"^\d+(\.\d+){3}$"#, options: .regularExpression) != nil else { return first }
        return ask(url, password: password, body: body, at: "\(host):\(u.port ?? (u.scheme == "http" ? 80 : 443)):\(ip)")
    }
    private func ask(_ url: String, password: String?, body: Bool, at place: String? = nil) -> String {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        var c = "url = \"\(esc(url))\"\nheader = \"ngrok-skip-browser-warning: 1\"\n"
        if let p = place { c += "resolve = \"\(esc(p))\"\n" }
        if let p = password { c += "get\ndata-urlencode = \"password=\(esc(p))\"\n" }
        // Through stdin, so the password isn't in the process list.
        return run("/usr/bin/curl", ["-sk", "-m", "10"] + (body ? [] : ["-o", "/dev/null", "-w", "%{http_code}"]) + ["-K", "-"], input: c).out
    }

    /// `step` hears what it's doing and how far it is, every second.
    func check(wait: Int = 90, closedAfter: Double = 8, step: @escaping (String, Double) -> Void = { _, _ in }) -> [Check] {
        let steps = CheckSteps(step)
        defer { steps.stop() }
        guard let s = try? Settings(db, readOnly: true) else { return [Check(.problem, "The settings are missing on this Mac.")] }
        let port = s["socket_port"].isEmpty ? "1234" : s["socket_port"]
        let base = (s["use_custom_certificate"] == "1" ? "https" : "http") + "://localhost:\(port)/api/v1"
        var list: [Check] = []
        func add(_ step: SetupStep, _ good: Bool, _ text: String, _ guide: GuideID? = nil) { list.append(Check(good ? .good : .problem, text, guide: good ? nil : guide, step: step)) }
        func info() -> [String: Any]? {
            let o = try? JSONSerialization.jsonObject(with: Data(http(base + "/server/info", password: s["password"], body: true).utf8)) as? [String: Any]
            return o?["data"] as? [String: Any]
        }
        func poll(_ seconds: Int, _ body: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(Double(seconds))
            repeat { if body() { return true }; sleep(1) } while Date() < end
            return false
        }
        var code = "000", closed = false
        let began = Date()
        steps.begin("Waiting for BlueBubbles to answer", 0, 0.4, wait)
        _ = poll(wait) {
            code = http(base + "/ping", password: s["password"])
            if code == "200" || code == "401" { return true }
            closed = Date().timeIntervalSince(began) > closedAfter && !isRunning
            return closed
        }
        switch code {
        case "200": add(.server, true, "The server is running and your password works")
        case "401": add(.server, false, "The server refused your password", .password)
        case _ where closed: add(.server, false, "BlueBubbles isn't open on this Mac. Click Check again to open it.", .noAnswer)
        default: add(.server, false, "The server isn't answering", .noAnswer)
        }
        if code == "200" {
            steps.begin("Checking that it can read your messages", 0.4, 0.5, 10)
            let reads = http(base + "/chat/count", password: s["password"]) == "200"
            add(.access, reads, reads ? "It can read your messages" : "It can't read your messages. It needs Full Disk Access.", .access)
            // Only said when BlueBubbles finds an account. Not finding one doesn't mean Messages is signed out.
            if reads, let who = info()?["detected_imessage"] as? String, !who.isEmpty { add(.messages, true, "Messages is signed in") }
            var address = ""
            // No password is sent here. A 401 means BlueBubbles itself replied.
            // A fixed address works at once or not at all, so it needs less time than a new ngrok one.
            let addressWait = s["proxy_service"] == "dynamic-dns" ? min(wait, 30) : wait
            steps.begin(s["server_address"].isEmpty ? "Waiting for an address" : "Trying \(s["server_address"])", 0.5, 0.8, addressWait)
            var refused = false
            let answered = poll(addressWait) {
                address = s["server_address"]
                // BlueBubbles erases a token that ngrok refuses, so there's nothing left to wait for.
                refused = s["proxy_service"] == "ngrok" && s["ngrok_key"].isEmpty
                return refused || !address.isEmpty && http(address + "/api/v1/ping") == "401"
            }
            let reached = answered && !refused
            if reached { add(.address, true, "Your devices can reach it at \(address)") }
            else if address.isEmpty { add(.address, false, s["proxy_service"] == "ngrok" && s["ngrok_key"].isEmpty
                ? "ngrok didn't accept your token, so your devices can't connect" : "It has no address yet, so your devices can't connect", .noAddress) }
            else { add(.address, false, "Couldn't reach \(address) from this Mac", .noAddress) }
        }
        if code == "200" && s["enable_private_api"] == "1" && !sipIsOff {
            add(.sip, false, "Private API is on, but it can't work until SIP is off", .privateAPI)
        } else if code == "200" && s["enable_private_api"] == "1" {
            steps.begin("Waiting for Private API to connect", 0.8, 0.95, wait)
            let connected = poll(wait) {
                info()?["helper_connected"] as? Bool == true
            }
            add(.privateAPI, connected, connected ? "Private API is connected to Messages" : "Private API is on, but it isn't connected to Messages. Make sure Messages is signed in, then check again.", .privateAPI)
        }
        steps.begin("Checking notifications and security", 0.95, 1, 5)
        let fm = FileManager.default
        let firebase = fm.fileExists(atPath: data + "/FCM/client.json") && fm.fileExists(atPath: data + "/FCM/server.json")
        add(.notifications, firebase, firebase ? "Notifications (Firebase) came across" : "Notifications aren't set up", .firebase)
        return list
    }
}

/// Reports the current step once a second, so a slow one never looks stuck.
final class CheckSteps {
    private let report: (String, Double) -> Void
    private let queue = DispatchQueue(label: "steps")
    private var timer: DispatchSourceTimer?
    private var text = "", from = 0.0, to = 0.0, seconds = 1.0, began = Date()

    init(_ report: @escaping (String, Double) -> Void) {
        self.report = report
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 1)
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume(); timer = t
    }
    func begin(_ text: String, _ from: Double, _ to: Double, _ seconds: Int) {
        queue.sync { self.text = text; self.from = from; self.to = to; self.seconds = Double(max(1, seconds)); began = Date(); tick() }
    }
    func stop() { queue.sync { timer?.cancel(); timer = nil } }
    private func tick() {
        guard timer != nil, !text.isEmpty else { return }
        let gone = Date().timeIntervalSince(began)
        report(text + (gone >= 3 ? ", \(Int(gone)) seconds" : ""), from + (to - from) * min(1, gone / seconds))
    }
}
