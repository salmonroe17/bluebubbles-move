import Foundation

/// Connects the person's own domain to this Mac through a Cloudflare tunnel, using Cloudflare's own tool.
struct TunnelTool {
    var version: String, url: String, sha256: String, size: Int64

    /// 2025.6.0 is the last one that runs before macOS 15.
    static func forMac(macOS: Int, appleChip: Bool) -> TunnelTool {
        let new = macOS >= 15, version = new ? "2026.12.2" : "2025.6.0", chip = appleChip ? "arm64" : "amd64"
        let known: [String: (String, Int64)] = [
            "2026.12.2-amd64": ("f64432dc7b116f78f70853900cc2bb2fd8bc2d9b38acd704b23dcdce2cacfa97", 22082726),
            "2026.12.2-arm64": ("9a01239dc2fbdb1af4b7ea7230db612069ae2e6a2ca4466ee70e18b04b7156e3", 20120113),
            "2025.6.0-amd64": ("1d5a5c4485cdef39faad7a8c9352602d06015674442ba1b53703340c5624760c", 19799343),
            "2025.6.0-arm64": ("4e8549e446beacf5494cc8b78f5b1f8f0fc910fd87edb419e865b066e775e6a6", 18578040),
        ]
        let (sum, size) = known["\(version)-\(chip)"]!
        return TunnelTool(version: version, url: "https://github.com/cloudflare/cloudflared/releases/download/\(version)/cloudflared-darwin-\(chip).tgz", sha256: sum, size: size)
    }
}

/// Lets the window stop a step that waits for the person.
final class Canceller {
    private let lock = NSLock()
    private var process: Process?
    private(set) var isCancelled = false
    func cancel() { lock.lock(); isCancelled = true; process?.terminate(); lock.unlock() }
    fileprivate func start(_ p: Process) throws {
        lock.lock(); defer { lock.unlock() }
        if isCancelled { throw Problem("Stopped. Your domain wasn't changed.") }
        try p.run(); process = p
    }
}

/// BlueBubbles answers at the address, but not from this Mac.
struct AnotherServer: LocalizedError { var errorDescription: String? { "Another BlueBubbles server answers there, probably on the old Mac." } }

enum DomainFinding: Equatable { case answers, needsTunnel(String) }

private let tunnelLabel = "ca.dezc.bluebubblesmove.tunnel"

extension Place {
    var tunnelFolder: String { home + "/Library/Application Support/BlueBubbles Move/Cloudflare" }
    var tunnelAgent: String { home + "/Library/LaunchAgents/\(tunnelLabel).plist" }
    private var tunnelConfig: String { tunnelFolder + "/config.yml" }
    private var tunnelBinary: String { tunnelOverride ?? tunnelFolder + "/cloudflared" }

    private func host(_ address: String) -> String { URL(string: address)?.host?.lowercased() ?? "" }

    /// Where BlueBubbles listens on this Mac.
    private var localServer: (secure: Bool, port: String) {
        let s = try? Settings(db, readOnly: true), p = s?["socket_port"] ?? ""
        return (s?["use_custom_certificate"] == "1", p.isEmpty ? "1234" : p)
    }

    private func answers(_ address: String) -> Bool { http(address + "/api/v1/ping") == "401" }

    /// The part of the address that Cloudflare looks after, or nil if it isn't with Cloudflare.
    func cloudflareZone(_ host: String) -> String? {
        var parts = host.split(separator: ".")
        while parts.count >= 2 {
            let name = parts.joined(separator: ".")
            let ns = run("/usr/bin/dig", ["+short", "+time=3", "+tries=2", "NS", name]).out.lowercased()
            if !ns.isEmpty { return ns.contains(".ns.cloudflare.com") ? name : nil }
            parts.removeFirst()
        }
        return nil
    }

    /// Finds out whether the address works, and if not, what's wrong with it.
    func look(at address: String, wait: Int = 25) throws -> DomainFinding {
        if answers(address) { return .answers }
        let name = host(address)
        if let c = try? String(contentsOfFile: tunnelConfig, encoding: .utf8), c.contains("\"\(name)\""), let id = tunnelID {
            // Set up here before. BlueBubbles' port may have changed, or the connection may have stopped.
            try writeTunnelConfig(id: id.id, credentials: id.file, host: name)
            try startTunnel()
            let end = Date().addingTimeInterval(Double(wait))
            repeat { if answers(address) { return .answers }; sleep(1) } while Date() < end
        }
        guard cloudflareZone(name) != nil else {
            throw Problem("\(name) isn't answering, and it isn't with Cloudflare, so the app can't connect it for you. Check the spelling, or use ngrok.")
        }
        switch http(address + "/api/v1/ping") {
        case "502", "503", "504": return .needsTunnel("Cloudflare answers at your address, but its connection doesn't lead to BlueBubbles on this Mac.")
        case "530": return .needsTunnel("Cloudflare answers at your address, but no Mac is connected to it.")
        case "000": return .needsTunnel("Your domain is with Cloudflare, but this address doesn't lead anywhere yet.")
        default: return .needsTunnel("Something else answers at your address, not BlueBubbles.")
        }
    }

    private var tunnelID: (id: String, file: String)? {
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: tunnelFolder)) ?? []).filter { $0.hasSuffix(".json") }
        for f in files.map({ tunnelFolder + "/" + $0 }) { if let id = readID(f) { return (id, f) } }
        return nil
    }
    private func readID(_ file: String) -> String? {
        guard let d = FileManager.default.contents(atPath: file) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["TunnelID"] as? String
    }

    /// Everything after the person has agreed: get the tool, sign in, make a tunnel, point the address at it and keep it running.
    func setUpTunnel(_ address: String, wait: Int = 90, cancel: Canceller, step: @escaping (String, Double) -> Void) throws {
        let fm = FileManager.default, name = host(address), mine = localServer
        guard ["200", "401"].contains(http("\(mine.secure ? "https" : "http")://localhost:\(mine.port)/api/v1/ping")) else {
            throw Problem("BlueBubbles isn't answering on this Mac. Open it, then try again.")
        }
        let steps = CheckSteps(step)
        defer { steps.stop() }
        try fm.createDirectory(atPath: tunnelFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        steps.begin("Downloading Cloudflare's tool", 0, 0.3, 40)
        try fetchTunnelTool()

        try withTemporaryFolder { tmp in
            // Its own home folder, so an earlier Cloudflare setup on this Mac isn't touched. The sign-in is deleted with it.
            steps.begin("Waiting for your browser", 0.3, 0.5, 180)
            let cert = tmp + "/.cloudflared/cert.pem"
            _ = try tool(["tunnel", "login"], home: tmp, cancel: cancel)
            if cancel.isCancelled { throw Problem("Stopped. Your domain wasn't changed.") }
            guard fm.fileExists(atPath: cert) else { throw Problem("Cloudflare didn't confirm the sign-in. Nothing was changed. Try again, then pick your domain and click Authorize.") }

            steps.begin("Connecting \(name) to this Mac", 0.5, 0.7, 20)
            let label = "bluebubbles-" + String((0..<6).map { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement()! }), file = tunnelFolder + "/\(label).json"
            let made = try tool(["tunnel", "--origincert", cert, "create", "--credentials-file", file, label], home: tmp, cancel: cancel)
            guard made.code == 0, let id = readID(file) else {
                try? fm.removeItem(atPath: file)
                throw Problem("Cloudflare wouldn't make the connection. Your domain wasn't changed. Try again in a few minutes.")
            }
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
            func undo() {
                _ = try? tool(["tunnel", "--origincert", cert, "delete", "-f", id], home: tmp, cancel: Canceller())
                try? fm.removeItem(atPath: file)
            }
            let routed = try? tool(["tunnel", "--origincert", cert, "route", "dns", "--overwrite-dns", id, name], home: tmp, cancel: cancel)
            guard let r = routed, r.code == 0 else {
                undo(); throw Problem("Cloudflare wouldn't point \(name) at this Mac. Try again, and pick the domain it belongs to.")
            }
            // Signed in for another domain, Cloudflare adds that domain's name to the end.
            if r.out.lowercased().contains(name + ".") {
                undo(); throw Problem("You authorized a different domain. Try again and pick the one that \(name) belongs to.")
            }
            for f in (try? fm.contentsOfDirectory(atPath: tunnelFolder)) ?? [] where f.hasSuffix(".json") && f != "\(label).json" {
                try? fm.removeItem(atPath: tunnelFolder + "/" + f)
            }
            try writeTunnelConfig(id: id, credentials: file, host: name)
        }
        try startTunnel()
        steps.begin("Waiting for \(name) to answer", 0.7, 1, wait)
        let end = Date().addingTimeInterval(Double(wait))
        repeat { if answers(address) { return }; sleep(1) } while Date() < end
        throw Problem("Cloudflare is set up, but \(name) isn't answering yet. New addresses can take a few minutes. Wait, then go back and click Connect.")
    }

    private func fetchTunnelTool() throws {
        if tunnelOverride != nil { return }
        let fm = FileManager.default, t = TunnelTool.forMac(macOS: macOS, appleChip: isAppleChip), mark = tunnelFolder + "/version.txt"
        if fm.isExecutableFile(atPath: tunnelBinary), (try? String(contentsOfFile: mark, encoding: .utf8)) == t.version { return }
        try withTemporaryFolder { tmp in
            guard run("/usr/bin/curl", ["-fsL", "--proto-redir", "=https", "--retry", "3", "-o", tmp + "/t.tgz", t.url]).code == 0 else {
                throw Problem("The download from Cloudflare failed. Check the internet connection and try again.")
            }
            guard run("/usr/bin/shasum", ["-a", "256", tmp + "/t.tgz"]).out.prefix(64) == t.sha256 else {
                throw Problem("The download doesn't match Cloudflare's file, so it wasn't used.")
            }
            guard run("/usr/bin/tar", ["-xzf", tmp + "/t.tgz", "-C", tmp, "cloudflared"]).code == 0 else { throw Problem("Couldn't open the download from Cloudflare.") }
            try? fm.removeItem(atPath: tunnelBinary)
            try fm.moveItem(atPath: tmp + "/cloudflared", toPath: tunnelBinary)
            try t.version.write(toFile: mark, atomically: true, encoding: .utf8)
        }
    }

    /// Runs Cloudflare's tool. What it prints is read here and never saved, because it can hold a sign-in link.
    private func tool(_ args: [String], home: String, cancel: Canceller) throws -> (code: Int32, out: String) {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: tunnelBinary)
        p.arguments = args
        p.currentDirectoryURL = URL(fileURLWithPath: home)
        p.environment = ProcessInfo.processInfo.environment.merging(["HOME": home, "NO_AUTOUPDATE": "true"]) { $1 }
        p.standardOutput = out; p.standardError = out; p.standardInput = FileHandle.nullDevice
        do { try cancel.start(p) } catch let e as Problem { throw e } catch { throw Problem("Cloudflare's tool wouldn't open on this Mac.") }
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: d, as: UTF8.self))
    }

    private func writeTunnelConfig(id: String, credentials: String, host: String) throws {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let mine = localServer
        var y = "tunnel: \(q(id))\ncredentials-file: \(q(credentials))\ningress:\n  - hostname: \(q(host))\n    service: \(q("\(mine.secure ? "https" : "http")://127.0.0.1:\(mine.port)"))\n"
        if mine.secure { y += "    originRequest:\n      noTLSVerify: true\n" }
        try (y + "  - service: \"http_status:404\"\n").write(toFile: tunnelConfig, atomically: true, encoding: .utf8)
    }

    /// Keeps the connection running, also after a restart.
    private func startTunnel() throws {
        let plist: [String: Any] = [
            "Label": tunnelLabel, "RunAtLoad": true, "KeepAlive": true,
            "ProgramArguments": [tunnelBinary, "tunnel", "--no-autoupdate", "--loglevel", "warn", "--config", tunnelConfig, "run"],
        ]
        try FileManager.default.createDirectory(atPath: (tunnelAgent as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: URL(fileURLWithPath: tunnelAgent))
        let me = "gui/\(getuid())"
        change("/bin/launchctl", ["bootout", "\(me)/\(tunnelLabel)"])
        change("/bin/launchctl", ["enable", "\(me)/\(tunnelLabel)"])
        for _ in 0..<10 {
            // It refuses while the last one is still closing.
            if change("/bin/launchctl", ["bootstrap", me, tunnelAgent]) == 0 { return }
            sleep(1)
        }
        throw Problem("macOS wouldn't start the Cloudflare connection. Restart this Mac, then try again.")
    }

    /// Starts it again if it was set up here and has stopped.
    func resumeTunnel() throws {
        guard pretendLog == nil, FileManager.default.fileExists(atPath: tunnelAgent),
              run("/bin/launchctl", ["print", "gui/\(getuid())/\(tunnelLabel)"]).code != 0 else { return }
        try startTunnel()
    }
}
