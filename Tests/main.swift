// A plain test program. Everything happens in a temporary folder with made-up Macs.
import AppKit
import SwiftUI

var failures = 0
func expect(_ ok: Bool, _ what: String) { print(ok ? "ok    \(what)" : "FAIL  \(what)"); if !ok { failures += 1 } }
func fails(_ what: String, _ body: () throws -> Void) { do { try body(); expect(false, what) } catch { expect(true, what + " (" + error.localizedDescription + ")") } }

let fm = FileManager.default
let root = NSTemporaryDirectory() + "bbmove-test-" + UUID().uuidString
let password = "te\"st\\ & it's ü"
let port = 20000 + Int(getpid()) % 20000

func makeMac(_ name: String, macOS: Int) -> Place {
    let home = root + "/" + name
    try! fm.createDirectory(atPath: home, withIntermediateDirectories: true)
    let app = root + "/\(name)-Apps/BlueBubbles.app"
    try! fm.createDirectory(atPath: app + "/Contents/MacOS", withIntermediateDirectories: true)
    fm.createFile(atPath: app + "/Contents/MacOS/BlueBubbles", contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
    try! PropertyListSerialization.data(fromPropertyList: ["CFBundleExecutable": "BlueBubbles"], format: .xml, options: 0).write(to: URL(fileURLWithPath: app + "/Contents/Info.plist"))
    return Place(home: home, app: app, macOS: macOS, pretendLog: root + "/\(name).log", sipOverride: false)
}
func fill(_ p: Place, proxy: String) {
    for d in ["/FCM", "/Certs"] { try! fm.createDirectory(atPath: p.data + d, withIntermediateDirectories: true) }
    let esc = password.replacingOccurrences(of: "'", with: "''")
    run("/usr/bin/sqlite3", [p.db], input: """
    CREATE TABLE config(name TEXT PRIMARY KEY NOT NULL, value TEXT);
    INSERT INTO config VALUES('password','\(esc)'),('proxy_service','\(proxy)'),('server_address','https://old.example.com'),
    ('ngrok_key',''),('socket_port','\(port)'),('enable_private_api','1'),('auto_start_method','launch-agent'),('use_custom_certificate','0');
    """)
    fm.createFile(atPath: p.data + "/FCM/client.json", contents: Data("{\"c\":1}".utf8))
    fm.createFile(atPath: p.data + "/FCM/server.json", contents: Data("{\"s\":1}".utf8))
    try! fm.createDirectory(atPath: (p.agent as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    fm.createFile(atPath: p.agent, contents: Data("old".utf8))
}
func log(_ p: Place) -> String { (try? String(contentsOfFile: p.pretendLog!, encoding: .utf8)) ?? "" }
/// Off the main thread, while the main loop keeps running as it does in the app.
func background(_ body: @escaping () -> Void) {
    var done = false
    DispatchQueue.global().async { body(); DispatchQueue.main.async { done = true } }
    while !done { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
}

try fm.createDirectory(atPath: root, withIntermediateDirectories: true)
let old = makeMac("old", macOS: 12), new = makeMac("new", macOS: 13)
fill(old, proxy: "cloudflare")

// Codes
expect(Code.pretty("abcd efgh-jkmn99") == "ABCD-EFGH-JKMN", "a typed code is tidied")
expect(Code.make().count == 12 && Code.make() != Code.make(), "codes are long and differ")

// Updates
expect(Version.isNewer("1.10.0", than: "1.9.12") && Version.isNewer("v2.0", than: "1.9") && !Version.isNewer("1.1.0", than: "1.1") && !Version.isNewer("1.0.9", than: "1.1.0"), "versions compare by number")
expect(Updates.version(in: Data(#"{"tag_name":"v1.2.0"}"#.utf8)) == "1.2.0", "the latest version is read")
expect(Updates.version(in: Data(#"{"tag_name":"v1<b>"}"#.utf8)) == nil && Updates.version(in: Data("x".utf8)) == nil, "an odd answer is ignored")

// Only the expected files are ever written
for bad in ["../x", "FCM/../x", "FCM/..", "/etc/x", "FCM/a/b", "other", "FCM/", "FCM/.x"] { expect(!MovedFiles.isAllowed(bad), "refuses the file name \(bad)") }

// A whole move between two Macs
let host = Host { answerAsOldMac(old, $0) }
host.start()
background {
    fails("a wrong code is refused") { _ = try Caller(code: "AAAABBBBCCCC").ask(.settings) }
    do {
        let caller = Caller(code: host.code)
        let moved = try caller.ask(.settings).bundle!
        expect(moved.macOS == 12 && moved.hasFirebase && moved.files.count == 3, "the settings arrive")
        expect(try moved.setting("proxy_service") == "cloudflare", "the connection service is read")
        expect(fm.fileExists(atPath: old.agent) && log(old).isEmpty, "copying changes nothing on the old Mac")

        try fm.createDirectory(atPath: new.data, withIntermediateDirectories: true)
        fm.createFile(atPath: new.data + "/keep", contents: Data())
        try moved.restore(to: new, connection: .ngrok(token: "tok'en"))
        let s = try Settings(new.db)
        expect(s["password"] == password, "the password survives exactly")
        expect(s["proxy_service"] == "ngrok" && s["ngrok_key"] == "tok'en" && s["server_address"] == "", "ngrok is set and the old address cleared")
        expect(s["enable_private_api"] == "0" && s["auto_start_method"] == "unset", "Mac-specific settings start off")
        let kept = try fm.contentsOfDirectory(atPath: (new.data as NSString).deletingLastPathComponent).first { $0.contains(".before-move-") }
        expect(kept != nil && fm.fileExists(atPath: (new.data as NSString).deletingLastPathComponent + "/" + kept! + "/keep"), "settings already on the new Mac are kept")
        let mode = try fm.attributesOfItem(atPath: new.db)[.posixPermissions] as? Int
        expect(mode == 0o600, "only this user can read the settings")

        var damaged = moved; damaged.files["config.db"] = Data("junk".utf8)
        fails("damaged settings are refused") { try damaged.restore(to: new, connection: .keep) }
        expect(try Settings(new.db)["password"] == password, "and what was there stays")

        _ = try caller.ask(.switchOff)
        expect(!fm.fileExists(atPath: old.agent) && fm.fileExists(atPath: old.agentOff) && log(old).contains("bootout"), "the old Mac switches off and keeps its files")
        try new.startServer()
        expect(log(new).contains("bootstrap") && s["auto_start_method"] == "launch-agent", "the new Mac starts, and starts by itself later")
        expect(run("/usr/bin/plutil", ["-lint", new.agent]).code == 0, "the auto-start file is valid")

        expect(new.check(wait: 1).contains { !$0.good && $0.text.contains("isn't answering") }, "a silent server is reported")
        var heard: [(String, Double)] = []
        let start = Date(), shut = new.check(wait: 60, closedAfter: 3) { heard.append(($0, $1)) }
        expect(shut.contains { $0.text.contains("isn't open") } && Date().timeIntervalSince(start) < 20, "a closed server is reported without the full wait")
        expect(heard.contains { $0.0.hasSuffix("seconds") } && zip(heard, heard.dropFirst()).allSatisfy { $0.1 <= $1.1 }, "each step is shown, and the bar only moves forward")
        // A stand-in server that knows the password, sent as base64 because Process changes how accents are written.
        let py = """
        import http.server,urllib.parse,sys,base64
        want=base64.b64decode(sys.argv[2]).decode()
        class H(http.server.BaseHTTPRequestHandler):
          def do_GET(s):
            p=urllib.parse.parse_qs(urllib.parse.urlparse(s.path).query).get('password',[''])[0]
            s.send_response(200 if p==want else 401); s.end_headers()
            if 'info' in s.path and p==want: s.wfile.write(b'{"data":{"helper_connected":true,"detected_imessage":"me"}}')
          def log_message(s,*a): pass
        http.server.HTTPServer(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
        """
        let web = Process(); web.executableURL = URL(fileURLWithPath: "/usr/bin/python3"); web.arguments = ["-I", "-c", py, String(port), Data(password.utf8).base64EncodedString()]
        try web.run(); defer { web.terminate() }
        expect(new.check(wait: 3).contains { !$0.good && $0.guide == .noAddress && $0.text.contains("no address") }, "a missing address is reported")
        try new.setNgrokToken("")
        expect(new.check(wait: 1).contains { $0.text.contains("didn't accept your token") }, "a rejected ngrok token is named")
        fails("an address that leads to another Mac is refused") { try new.setOwnAddress("http://localhost:\(port)") }
        expect(s["proxy_service"] == "ngrok", "and nothing changes")
        try new.setOwnAddress("https://made-up.invalid")
        expect(s["proxy_service"] == "dynamic-dns" && s["server_address"] == "https://made-up.invalid", "your own domain is saved")
        expect(new.check(wait: 1).contains { !$0.good && $0.text.contains("Couldn't reach https://made-up.invalid") }, "a domain that doesn't answer is reported")
        // The checklist
        func item(_ step: SetupStep, _ c: [Check], sip: Bool = false, api: Bool = false, _ t: Set<SetupStep> = []) -> SetupItem { Checklist.items(c, sipOff: sip, apiOn: api, ticked: t).first { $0.step == step }! }
        let seen = new.check(wait: 1)
        expect(item(.server, seen).state == .done && item(.messages, seen).state == .done, "the checklist ticks what the app can see")
        expect(item(.address, seen).state == .problem && item(.address, seen).guide == .noAddress, "and offers a fix for what's broken")
        expect(item(.address, []).state == .waiting, "nothing is ticked before it's checked")
        expect(item(.sip, seen).guide == .recoveryOff && item(.privateAPI, seen).state == .waiting, "SIP comes before Private API")
        expect(item(.sip, seen, sip: true).state == .done && item(.privateAPI, seen, sip: true).state == .todo, "and then Private API is next")
        expect(item(.phone, seen).state == .todo && item(.phone, seen, [.phone]).state == .done, "you tick what the app can't see")
        expect(Checklist.items(seen, sipOff: false, apiOn: false, ticked: []).count == SetupStep.groups.flatMap { $0.steps }.count, "every step is on the list")
        // Cloudflare, with a stand-in for its tool
        let fake = root + "/cloudflared", calls = root + "/cloudflared.log"
        try """
        #!/bin/zsh
        print -r -- "$*" >> '\(calls)'
        case "$*" in
          *login*) [[ -e '\(root)/slow' ]] && exec sleep 30; [[ -e '\(root)/refuse' ]] && exit 1; mkdir -p $HOME/.cloudflared; print cert > $HOME/.cloudflared/cert.pem ;;
          *create*) print '{"TunnelID":"1111-2222","TunnelSecret":"x"}' > "${@[-2]}" ;;
          *route*) [[ -e '\(root)/other' ]] && print "Added CNAME ${@[-1]}.other.org which will route" >&2 || print "Added CNAME ${@[-1]} which will route" >&2 ;;
        esac
        """.write(toFile: fake, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake)
        var cf = new; cf.tunnelOverride = fake
        let here = "http://localhost:\(port)", fm2 = FileManager.default
        func called() -> String { (try? String(contentsOfFile: calls, encoding: .utf8)) ?? "" }
        func keys() -> [String] { ((try? fm2.contentsOfDirectory(atPath: cf.tunnelFolder)) ?? []).filter { $0.hasSuffix(".json") } }
        let found = try cf.look(at: here)
        expect(found == .answers, "a working address is recognised")
        fails("a domain outside Cloudflare is explained") { _ = try cf.look(at: "https://made-up.invalid") }
        fm2.createFile(atPath: root + "/refuse", contents: nil)
        fails("no sign-in changes nothing") { try cf.setUpTunnel(here, wait: 1, cancel: Canceller()) { _, _ in } }
        expect(!called().contains("create"), "and no tunnel is made")
        try fm2.removeItem(atPath: root + "/refuse"); fm2.createFile(atPath: root + "/other", contents: nil)
        fails("signing in for another domain is caught") { try cf.setUpTunnel(here, wait: 1, cancel: Canceller()) { _, _ in } }
        expect(called().contains("delete -f 1111-2222") && keys().isEmpty, "and its tunnel is removed")
        try fm2.removeItem(atPath: root + "/other"); fm2.createFile(atPath: root + "/slow", contents: nil)
        let stop = Canceller(), began = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { stop.cancel() }
        fails("waiting for the browser can be cancelled") { try cf.setUpTunnel(here, wait: 1, cancel: stop) { _, _ in } }
        expect(Date().timeIntervalSince(began) < 10, "and it stops at once")
        try fm2.removeItem(atPath: root + "/slow")
        try cf.setUpTunnel(here, wait: 5, cancel: Canceller()) { _, _ in }
        try cf.setUpTunnel(here, wait: 5, cancel: Canceller()) { _, _ in }
        let yml = try String(contentsOfFile: cf.tunnelFolder + "/config.yml", encoding: .utf8)
        expect(yml.contains("hostname: \"localhost\"") && yml.contains("http://127.0.0.1:\(port)"), "the tunnel leads to BlueBubbles on this Mac")
        expect(called().contains("route dns --overwrite-dns 1111-2222 localhost"), "the domain is pointed at it")
        let keyMode = try keys().first.map { try fm2.attributesOfItem(atPath: cf.tunnelFolder + "/" + $0)[.posixPermissions] as? Int }
        expect(keys().count == 1 && keyMode == 0o600, "only one key is kept, and only you can read it")
        expect(log(new).contains("bootstrap gui/\(getuid()) \(cf.tunnelAgent)"), "the connection is kept running")
        expect(!fm2.fileExists(atPath: cf.home + "/.cloudflared"), "the sign-in isn't kept")
        try new.setNgrokToken("fresh")
        expect(try Settings(new.db)["ngrok_key"] == "fresh" && fm.fileExists(atPath: new.agent), "a new token is saved and the server started again")
        try s.set("server_address", "http://localhost:\(port)")
        expect(new.check(wait: 15).allSatisfy { $0.good }, "a working server passes every check")

        // Security advice
        func advice(_ g: GuideID) -> Bool { new.securityChecks().contains { $0.guide == g && $0.good && $0.level == .advice } }
        expect(advice(.password) && advice(.encryption) && advice(.oldMacOS), "a short password, plain http and an old macOS are pointed out")
        let mine = try Settings(new.db)["password"]
        try s.set("password", "a-much-longer-password"); try s.set("server_address", "https://x.example.com")
        var modern = new; modern.macOS = 26
        expect(modern.securityChecks().allSatisfy { $0.level == .good }, "a safe setup gets no advice")
        try s.set("password", mine)

        // Private API
        fails("Private API waits until SIP is off") { try new.setPrivateAPI(true) }
        expect(!new.privateAPIIsOn, "and stays off")
        try new.goToRecovery(turningOff: true)
        expect(log(new).contains("DisableLibraryValidation -bool true"), "the Mac is prepared for Recovery")
        expect(log(new).contains("/sbin/reboot recovery") == !new.isAppleChip, "only Intel Macs are restarted by the app")
        var open = new; open.sipOverride = true
        try open.setPrivateAPI(true)
        expect(open.privateAPIIsOn && open.check(wait: 5).contains { $0.level == .good && $0.text.contains("Private API is connected") }, "Private API turns on and is checked")
        expect(open.securityChecks().contains { $0.guide == .privateAPI && $0.level == .advice }, "SIP being off is pointed out")
        expect(new.check(wait: 5).contains { !$0.good && $0.text.contains("until SIP is off") }, "Private API with SIP on is explained")
        try open.setPrivateAPI(false)
        expect(!new.privateAPIIsOn, "and it can be turned off again")

        // Password and phone
        fails("a weak password is refused") { try new.setPassword("123456789012") }
        let fresh = Password.make()
        try new.setPassword(fresh)
        expect(fresh.count == 20 && Password.isStrong(fresh) && s["password"] == fresh, "a new password is saved")
        let google = #"{"project_info":{"project_id":"p","storage_bucket":"s","firebase_url":"https://f"},"client":[{"client_info":{"mobilesdk_app_id":"app"},"oauth_client":[{"client_id":"123-abc"}],"api_key":[{"current_key":"k"}]}]}"#
        expect(phoneLink(password: "a\"b", address: "https://x.example.com", firebase: Data(google.utf8)) == #"["a\"b","https://x.example.com","p","s","k","https://f","123","app"]"#, "the phone code holds all eight values the phone reads")
        expect(phoneLink(password: "a", address: "https://x.example.com") == #"["a","https://x.example.com",null,null,null,null,null,null]"#, "and works without notifications")
        try s.set("password", mine)
        expect(new.isServing && old.wasSwitchedOff && !old.isServing, "each Mac knows which one is working")

        _ = try new.stopServer(); _ = try caller.ask(.switchOn)
        expect(fm.fileExists(atPath: old.agent) && !fm.fileExists(atPath: new.agent) && log(old).contains("bootstrap"), "going back restarts the old Mac")

        try moved.restore(to: new, connection: .own(address: "https://me.example.com"))
        expect(try Settings(new.db)["server_address"] == "https://me.example.com", "your own address is set")
    } catch { expect(false, "the move: \(error.localizedDescription)") }

    // Installing
    var none = new; none.app = root + "/Empty/BlueBubbles.app"
    let fake = root + "/fake.dmg"; fm.createFile(atPath: fake, contents: Data("nope".utf8))
    fails("a download that doesn't match isn't installed") {
        try none.install(Release(url: "file://" + fake, sha256: String(repeating: "0", count: 64), size: 4)) { _ in }
    }
    expect(!fm.fileExists(atPath: none.app), "and nothing is left behind")
}
host.stop()
background {
    do { _ = try Caller(code: host.code).ask(.settings, find: 2); expect(false, "a closed old Mac is reported") }
    catch { expect(!error.localizedDescription.contains("code"), "a closed old Mac is reported (\(error.localizedDescription))") }
}

try? fm.removeItem(atPath: root)
print(failures == 0 ? "All good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
