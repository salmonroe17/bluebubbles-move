import Foundation

/// Private API adds reactions and typing indicators. It needs System Integrity Protection (SIP) off,
/// and Apple only lets that be changed by hand in Recovery. This does everything around that.
extension Place {
    var sipIsOff: Bool { sipOverride ?? run("/usr/bin/csrutil", ["status"]).out.lowercased().contains("status: disabled") }

    var isAppleChip: Bool {
        var arm: Int32 = 0, n = MemoryLayout<Int32>.size
        sysctlbyname("hw.optional.arm64", &arm, &n, nil, 0)
        return arm == 1
    }

    var privateAPIIsOn: Bool { (try? Settings(db, readOnly: true))?["enable_private_api"] == "1" }

    /// Gets the Mac ready and, on Intel, restarts it into Recovery. macOS asks for the Mac password first.
    func goToRecovery(turningOff: Bool) throws {
        let file = "/Library/Preferences/com.apple.security.libraryvalidation.plist"
        var steps = [turningOff ? "/usr/bin/defaults write \(file) DisableLibraryValidation -bool true"
                                : "{ /usr/bin/defaults delete \(file) DisableLibraryValidation 2>/dev/null || true; }"]
        // Used once: the restart after that is a normal one.
        if !isAppleChip { steps += ["/usr/sbin/nvram internet-recovery-mode=RecoveryModeDisk", "/sbin/reboot recovery"] }
        guard change("/usr/bin/osascript", ["-e", "do shell script \"\(steps.joined(separator: " && "))\" with administrator privileges"]) == 0 else {
            throw Problem("Nothing was changed. macOS needs this Mac's password to go on.")
        }
    }

    func setPrivateAPI(_ on: Bool) throws {
        if on && !sipIsOff { throw Problem("SIP is still on, so Private API can't work yet.") }
        try changeSettings {
            try $0.set("enable_private_api", on ? "1" : "0")
            if on { try $0.set("private_api_mode", "process-dylib") } else { try $0.set("enable_ft_private_api", "0") }
        }
    }

    /// BlueBubbles keeps its settings in memory, so it has to be stopped before they're changed.
    func changeSettings(_ body: (Settings) throws -> Void) throws {
        _ = try stopServer()
        do { try body(Settings(db)) } catch { try? startServer(); throw error }
        try startServer()
    }

    func setNgrokToken(_ token: String) throws {
        try changeSettings {
            try $0.set("proxy_service", "ngrok")
            try $0.set("ngrok_key", token)
            try $0.set("server_address", "")
        }
    }

    /// Uses the person's own domain. While BlueBubbles is stopped, the address has to go quiet too.
    /// If BlueBubbles still replies there, it leads to another Mac.
    func setOwnAddress(_ address: String) throws {
        try changeSettings {
            if http(address + "/api/v1/ping") == "401" {
                throw AnotherServer()
            }
            try $0.set("proxy_service", "dynamic-dns")
            try $0.set("server_address", address)
        }
    }

    func setPassword(_ password: String) throws {
        guard Password.isStrong(password) else { throw Problem("Use at least 12 characters, with a letter in there somewhere.") }
        try changeSettings { try $0.set("password", password) }
    }
}

enum Password {
    static func make() -> String { String((0..<20).map { _ in "abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789".randomElement()! }) }
    /// BlueBubbles reads an all-number value as a number, so it needs a letter.
    static func isStrong(_ s: String) -> Bool { s.count >= 12 && s.contains { $0.isLetter } && s == s.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// The code a phone scans: the password, the address and the six Firebase values for notifications.
/// A phone that's already set up ignores a code with fewer than eight.
func phoneLink(password: String, address: String, firebase: Data? = nil) -> String {
    let o = firebase.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    let project = o?["project_info"] as? [String: Any], client = (o?["client"] as? [[String: Any]])?.first
    let id = ((client?["oauth_client"] as? [[String: Any]])?.first?["client_id"] as? String)?.components(separatedBy: "-").first
    let key = (client?["api_key"] as? [[String: Any]])?.first?["current_key"] as? String
    let app = (client?["client_info"] as? [String: Any])?["mobilesdk_app_id"] as? String
    let values: [String?] = [password, address, project?["project_id"] as? String, project?["storage_bucket"] as? String, key,
                             project?["firebase_url"] as? String, id, app]
    let d = try? JSONSerialization.data(withJSONObject: values.map { $0 as Any? ?? NSNull() }, options: [.withoutEscapingSlashes])
    return d.map { String(decoding: $0, as: UTF8.self) } ?? ""
}
