import Foundation

/// Everything there is to set up on the new Mac, in the order to do it.
enum SetupStep: String, CaseIterable {
    case server, access, messages, address, notifications
    case phone, forwarding, test
    case sip, privateAPI, phoneAPI
    case restart, clear

    /// The app can't see these, so the person ticks them.
    var isTicked: Bool { [.phone, .forwarding, .test, .phoneAPI, .restart, .clear].contains(self) }
    static let groups: [(title: String, steps: [SetupStep])] = [
        ("This Mac", [.server, .access, .messages, .address, .notifications]),
        ("Your phone", [.phone, .forwarding, .test]),
        ("Private API, if you want reactions and typing indicators", [.sip, .privateAPI, .phoneAPI]),
        ("Finish", [.restart, .clear]),
    ]
}

struct SetupItem: Equatable, Identifiable {
    enum State { case done, todo, problem, waiting }
    var step: SetupStep, state: State, text: String, guide: GuideID? = nil
    var id: SetupStep { step }
}

enum Checklist {
    static func items(_ checks: [Check], sipOff: Bool, apiOn: Bool, ticked: Set<SetupStep>) -> [SetupItem] {
        let running = checks.first { $0.step == .server }?.level == .good
        return SetupStep.allCases.map { step in
            if step.isTicked { return tick(step, ticked.contains(step), apiOn: apiOn && sipOff) }
            if step == .sip {
                if sipOff { return SetupItem(step: step, state: .done, text: "SIP is off") }
                return SetupItem(step: step, state: apiOn ? .problem : .todo, text: apiOn ? "Private API is on, but it can't work until SIP is off." : "Private API needs this Apple protection off. The app takes you through it.", guide: .recoveryOff)
            }
            if step == .privateAPI && !sipOff { return SetupItem(step: step, state: .waiting, text: "Turn SIP off first") }
            if step == .privateAPI && !apiOn { return SetupItem(step: step, state: .todo, text: "The app does this for you.", guide: .privateAPI) }
            if let c = checks.first(where: { $0.step == step }) {
                return SetupItem(step: step, state: c.level == .good ? .done : .problem, text: c.text, guide: c.guide)
            }
            if step == .messages && running {
                let done = ticked.contains(step)
                return SetupItem(step: step, state: done ? .done : .todo, text: done ? "Done" : "Use the same Apple Account as on the old Mac. Tick this if you're signed in.", guide: done ? nil : .messages)
            }
            return SetupItem(step: step, state: .waiting, text: "Checked once BlueBubbles is running")
        }
    }

    private static func tick(_ step: SetupStep, _ done: Bool, apiOn: Bool) -> SetupItem {
        let text: String, guide: GuideID
        switch step {
        case .phone: (text, guide) = ("It should find this Mac by itself. If not, scan a code.", .phone)
        case .forwarding: (text, guide) = ("For green bubbles, if you have an iPhone. Otherwise, tick it and move on.", .forwarding)
        case .test: (text, guide) = ("Turn Wi-Fi off on your phone, then send and receive a text.", .afterwards)
        case .phoneAPI:
            if !apiOn && !done { return SetupItem(step: step, state: .waiting, text: "Turn on Private API here first") }
            (text, guide) = ("In BlueBubbles' settings on your phone.", .privateAPI)
        case .restart: (text, guide) = ("Make sure BlueBubbles starts by itself.", .afterwards)
        default: (text, guide) = ("After a few days, when everything works.", .afterwards)
        }
        return SetupItem(step: step, state: done ? .done : .todo, text: done ? "Done" : text, guide: guide)
    }
}
