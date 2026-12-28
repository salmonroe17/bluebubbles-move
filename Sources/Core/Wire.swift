import AppKit
import CommonCrypto
import Foundation
import Network

enum RunningApps {
    static func quit(_ path: String) {
        let quitAll = {
            for a in NSWorkspace.shared.runningApplications where a.bundleURL?.path == path { a.terminate() }
        }
        if Thread.isMainThread { quitAll() } else { DispatchQueue.main.sync(execute: quitAll) }
    }
}

/// The code shown on the old Mac. It is the key for the encrypted link between the two.
enum Code {
    static let letters = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
    static let length = 12
    static func make() -> String { String((0..<length).map { _ in letters.randomElement()! }) }
    static func clean(_ s: String) -> String { String(s.uppercased().filter { letters.contains($0) }.prefix(length)) }
    static func pretty(_ s: String) -> String {
        let c = Array(clean(s))
        return stride(from: 0, to: c.count, by: 4).map { String(c[$0..<min($0 + 4, c.count)]) }.joined(separator: "-")
    }
}

enum Ask: String, Codable { case settings, switchOff, switchOn }
struct Reply: Codable { var error: String?; var note: String?; var bundle: MovedFiles? }

enum Wire {
    static let service = "_bbmove._tcp"
    static let limit = 500_000_000

    static func parameters(_ code: String) -> NWParameters {
        var key = [UInt8](repeating: 0, count: 32)
        let pass = Array(Code.clean(code).utf8).map { Int8(bitPattern: $0) }, salt = Array("bluebubbles-move-1".utf8)
        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass, pass.count, salt, salt.count,
                             CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &key, key.count)
        let tls = NWProtocolTLS.Options()
        func dd(_ b: [UInt8]) -> dispatch_data_t { b.withUnsafeBytes { DispatchData(bytes: $0) } as dispatch_data_t }
        sec_protocol_options_add_pre_shared_key(tls.securityProtocolOptions, dd(key), dd(Array("bbmove".utf8)))
        sec_protocol_options_append_tls_ciphersuite(tls.securityProtocolOptions,
            tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_max_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        let p = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        p.includePeerToPeer = true
        return p
    }

    static func send(_ c: NWConnection, _ d: Data, _ done: @escaping (Bool) -> Void) {
        var n = UInt32(d.count).bigEndian
        c.send(content: Data(bytes: &n, count: 4) + d, completion: .contentProcessed { done($0 == nil) })
    }

    static func receive(_ c: NWConnection, _ done: @escaping (Data?) -> Void) {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { d, _, _, _ in
            guard let d = d, d.count == 4 else { return done(nil) }
            let n = d.reduce(0) { $0 << 8 | Int($1) }
            guard n > 0, n <= limit else { return done(nil) }
            c.receive(minimumIncompleteLength: n, maximumLength: n) { b, _, _, _ in done(b?.count == n ? b : nil) }
        }
    }
}

/// Runs on the old Mac and answers the new one.
final class Host {
    let code = Code.make()
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "host")
    private let work = DispatchQueue(label: "host.work")
    private let answer: (Ask) -> Reply
    var failed: (String) -> Void = { _ in }

    init(answer: @escaping (Ask) -> Reply) { self.answer = answer }

    func start() {
        do {
            let l = try NWListener(using: Wire.parameters(code))
            l.service = NWListener.Service(name: Foundation.Host.current().localizedName ?? "Old Mac", type: Wire.service)
            l.newConnectionHandler = { [weak self] in self?.serve($0) }
            l.stateUpdateHandler = { [weak self] in if case .failed(let e) = $0 { self?.failed(e.localizedDescription) } }
            l.start(queue: queue)
            listener = l
        } catch { failed(error.localizedDescription) }
    }

    func stop() { listener?.cancel(); listener = nil }

    private func serve(_ c: NWConnection) {
        c.stateUpdateHandler = { if case .failed = $0 { c.cancel() } }
        c.start(queue: queue)
        // Only a Mac that knows the code gets past the handshake to here.
        Wire.receive(c) { [weak self] d in
            guard let self = self, let d = d, let ask = try? JSONDecoder().decode(Ask.self, from: d) else { return c.cancel() }
            self.work.async {
                let out = (try? JSONEncoder().encode(self.answer(ask))) ?? Data()
                Wire.send(c, out) { _ in self.queue.asyncAfter(deadline: .now() + 5) { c.cancel() } }
            }
        }
    }
}

/// Runs on the new Mac. Each question is its own short connection.
struct Caller {
    let code: String

    func ask(_ ask: Ask, find: Double = 12, reply: Double = 120) throws -> Reply {
        let queue = DispatchQueue(label: "caller")
        let found = DispatchSemaphore(value: 0)
        var ends: [NWEndpoint] = []
        let params = NWParameters(); params.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: Wire.service, domain: nil), using: params)
        browser.browseResultsChangedHandler = { r, _ in
            let first = ends.isEmpty
            ends = r.map { $0.endpoint }
            if first && !ends.isEmpty { found.signal() }
        }
        browser.start(queue: queue)
        defer { browser.cancel() }
        guard found.wait(timeout: .now() + find) == .success else {
            throw Problem("Couldn't find the old Mac. Check that this app is open there and both Macs are on the same Wi-Fi or network.")
        }
        usleep(500_000)
        let secure = Wire.parameters(code)
        var wrongCode = false
        for end in queue.sync(execute: { ends }) {
            if let r = try talk(NWConnection(to: end, using: secure), ask, queue, reply, &wrongCode) {
                if let e = r.error { throw Problem(e) }
                return r
            }
        }
        guard wrongCode else {
            throw Problem("Couldn't connect to the old Mac. Check that this app is still open there, then try again.")
        }
        throw Problem("That code didn't work. Check it against the old Mac and try again.")
    }

    /// Nil when it couldn't connect. A failed handshake means the codes differ.
    private func talk(_ c: NWConnection, _ ask: Ask, _ queue: DispatchQueue, _ limit: Double, _ wrongCode: inout Bool) throws -> Reply? {
        let ready = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        var isReady = false, badKey = false, reply: Reply?
        c.stateUpdateHandler = {
            switch $0 {
            case .ready: isReady = true; ready.signal()
            case .failed(let e), .waiting(let e):
                if case .tls = e { badKey = true }
                ready.signal()
            default: break
            }
        }
        c.start(queue: queue)
        defer { c.cancel() }
        guard ready.wait(timeout: .now() + 15) == .success, queue.sync(execute: { isReady }) else {
            if queue.sync(execute: { badKey }) { wrongCode = true }
            return nil
        }
        let out = try JSONEncoder().encode(ask)
        queue.async {
            Wire.send(c, out) { sent in
                guard sent else { done.signal(); return }
                Wire.receive(c) { reply = $0.flatMap { try? JSONDecoder().decode(Reply.self, from: $0) }; done.signal() }
            }
        }
        guard done.wait(timeout: .now() + limit) == .success, let r = queue.sync(execute: { reply }) else {
            throw Problem("The old Mac stopped answering. Check that this app is still open there.")
        }
        return r
    }
}

func answerAsOldMac(_ place: Place, _ ask: Ask) -> Reply {
    do {
        switch ask {
        case .settings: return Reply(bundle: try MovedFiles.read(from: place))
        case .switchOff: return Reply(note: try place.stopServer())
        case .switchOn: try place.resumeServer(); return Reply()
        }
    } catch { return Reply(error: error.localizedDescription) }
}
