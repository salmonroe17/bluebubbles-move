import Foundation

/// Help the app can show. The words are in Guides.swift.
enum GuideID: String, CaseIterable {
    case overview, messages, access, forwarding, ngrok, ownAddress
    case noAnswer, useNgrok, firebase
    case encryption, oldMacOS, updateServer, afterwards, recoveryOff, recoveryOn
    // Screens that do the work themselves. They're in Tools.swift.
    case noAddress, phone, password, privateAPI, domain, cloudflare
}

enum Version {
    /// True when `a` is a later version than `b`, comparing number by number.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { s.drop { $0 == "v" }.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let m = i < x.count ? x[i] : 0, n = i < y.count ? y[i] : 0
            if m != n { return m > n }
        }
        return false
    }
}

/// Looks for a newer BlueBubbles Move. It only reads the version number: downloading is up to the user.
enum Updates {
    static let page = URL(string: "https://github.com/salmonroe17/bluebubbles-move/releases/latest")!
    private static let feed = URL(string: "https://api.github.com/repos/salmonroe17/bluebubbles-move/releases/latest")!

    static func version(in data: Data) -> String? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let tag = o["tag_name"] as? String,
              tag.range(of: #"^v\d+(\.\d+){1,2}$"#, options: .regularExpression) != nil else { return nil }
        return String(tag.dropFirst())
    }

    static func check(current: String, found: @escaping (String) -> Void) {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        URLSession(configuration: c).dataTask(with: feed) { data, _, _ in
            if let d = data, let v = version(in: d), Version.isNewer(v, than: current) { found(v) }
        }.resume()
    }
}

extension Place {
    var serverVersion: String? {
        NSDictionary(contentsOfFile: app + "/Contents/Info.plist")?["CFBundleShortVersionString"] as? String
    }

    /// Advice only. None of it stops the move.
    func securityChecks() -> [Check] {
        guard let s = try? Settings(db, readOnly: true) else { return [] }
        var list: [Check] = []
        let long = s["password"].count >= 16
        list.append(Check(long ? .good : .advice,
                          long ? "Your server password is long" : "Your server password is short. BlueBubbles doesn't limit guesses, so make it longer.",
                          guide: long ? nil : .password))
        let address = s["server_address"].lowercased()
        if s["proxy_service"] == "lan-url" { list.append(Check(.good, "Only your home network can reach it")) }
        else if address.hasPrefix("https://") { list.append(Check(.good, "The connection to your devices is encrypted")) }
        else if address.hasPrefix("http://") {
            list.append(Check(.advice, "Your address starts with http://, so your password and messages travel unprotected.", guide: .encryption))
        }
        if let v = serverVersion, Version.isNewer(Release.version, than: v) {
            list.append(Check(.advice, "BlueBubbles \(v) is out of date", guide: .updateServer))
        }
        if sipIsOff {
            list.append(Check(.advice, privateAPIIsOn ? "SIP is off, which Private API needs" : "SIP is off, but nothing is using it", guide: .privateAPI))
        }
        if macOS <= 13 {
            list.append(Check(.advice, "macOS \(macOS) no longer gets regular security updates from Apple", guide: .oldMacOS))
        }
        return list
    }

    /// BlueBubbles was set up here to start by itself, so this Mac is the one doing the work.
    var isServing: Bool {
        let fm = FileManager.default
        return hasServer && fm.fileExists(atPath: agent) && fm.fileExists(atPath: app)
    }
    var wasSwitchedOff: Bool {
        let fm = FileManager.default
        return hasServer && !fm.fileExists(atPath: agent) && fm.fileExists(atPath: agentOff)
    }
}
