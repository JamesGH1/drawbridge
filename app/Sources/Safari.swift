import AppKit

/// Everything Drawbridge ever says to Safari. This file is the only one that talks to it.
///
/// Seven messages, each with fixed codes from Safari's own dictionary (Safari.sdef):
///   1. the names of the tabs in one window
///   2. their addresses, cut down to the site's name ("github.com") before anything else sees them
///   3. which of them is in front
///   4. put this tab in front
///   5. open one of James's favourites (Favourites.swift) and nothing else
///   6. the full address of the page in front, only when James presses + to make it a favourite
///   7. close this tab, only when James clicks its x
/// Safari's dictionary also offers a page's text and its source, and can run scripts. None of those codes may
/// ever appear here: SAFETY.md, and `tools/check-rules.sh` refuses the code if one does.
enum Safari {
    static let bundleID = "com.apple.Safari"

    struct Tabs: Equatable {
        var titles: [String]
        /// "github.com" for each tab, or empty: only to choose an icon.
        var sites: [String] = []
        /// Counted from 0; nil when Safari didn't say.
        var current: Int?

        var names: [TabName] { titles.indices.map { TabName(title: titles[$0], site: sites.indices.contains($0) ? sites[$0] : "") } }
    }

    enum Answer: Equatable {
        case tabs(Tabs)
        /// James said no, or took it back.
        case notAllowed
        /// macOS has not asked him yet.
        case notAsked
        /// Safari didn't answer in time: what was known still stands.
        case busy
        /// This window has no tabs, or is gone.
        case nothing
    }

    enum Permission { case allowed, refused, undecided }

    /// Asks macOS to ask James, once, whether Drawbridge may talk to Safari. Waits for his answer, so never
    /// call it on the main thread.
    static func askPermission(pid: pid_t) -> Permission {
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        return withExtendedLifetime(target) {
            guard let address = target.aeDesc else { return .undecided }
            switch Int(AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, true)) {
            case 0: return .allowed
            case errAEEventNotPermitted: return .refused
            default: return .undecided
            }
        }
    }

    static func tabs(window: Int, pid: pid_t) -> Answer {
        switch titles(window: window, pid: pid) {
        case .failure(let error):
            switch error.code {
            case errAEEventNotPermitted: return .notAllowed
            case Int(errAEEventWouldRequireUserConsent): return .notAsked
            case Int(errAETimeout): return .busy
            default: return .nothing
            }
        case .success(let titles):
            guard !titles.isEmpty else { return .nothing }
            var current: Int?
            let front = property("pidx", of: property("cTab", of: windowObject(window)))
            if case .success(let index) = ask("getd", front, pid: pid) {
                let place = Int(index.int32Value) - 1
                if titles.indices.contains(place) { current = place }
            }
            return .tabs(Tabs(titles: titles, sites: sites(window: window, pid: pid, count: titles.count), current: current))
        }
    }

    /// Puts a tab in front and says how the tabs stand then; nil if it couldn't. The list on screen can be a moment
    /// old, so the tab is looked up again first: a tab opened or closed meanwhile must not send James to the wrong one.
    static func show(tab index: Int, titled title: String, of count: Int, window: Int, pid: pid_t) -> Tabs? {
        guard case .success(let now) = titles(window: window, pid: pid),
              let place = TabFinder.place(of: title, near: index, of: count, in: now) else { return nil }
        let tab = object("bTab", form: "indx", NSAppleEventDescriptor(int32: Int32(place + 1)), in: windowObject(window))
        guard case .success = ask("setd", property("cTab", of: windowObject(window)), value: tab, pid: pid) else { return nil }
        return Tabs(titles: now, sites: sites(window: window, pid: pid, count: now.count), current: place)
    }

    /// Closes a tab and says how the tabs stand then; nil if it was left alone: gone already, the last one, or not surely the one he meant.
    static func close(tab index: Int, of was: Tabs, window: Int, pid: pid_t) -> Tabs? {
        guard case .success(let names) = titles(window: window, pid: pid), names.count > 1 else { return nil }
        let now = Tabs(titles: names, sites: sites(window: window, pid: pid, count: names.count))
        guard let place = TabFinder.sure(index, was: was.names, now: now.names) else { return nil }
        let tab = object("bTab", form: "indx", NSAppleEventDescriptor(int32: Int32(place + 1)), in: windowObject(window))
        guard case .success = ask("clos", tab, pid: pid), case .tabs(let after) = tabs(window: window, pid: pid) else { return nil }
        return after
    }

    /// Opens a favourite in the tab in front, as Safari's own Favourites bar does. A `Favourite` can only be made
    /// in Favourites.swift, so no other address can ever get here.
    static func visit(_ favourite: Favourite, window: Int, pid: pid_t) {
        let front = property("cTab", of: windowObject(window))
        _ = ask("setd", property("pURL", of: front), value: NSAppleEventDescriptor(string: favourite.address), pid: pid)
    }

    /// The page James is on, as a favourite; nil if it can't be one. Called only when he presses +.
    static func page(window: Int, pid: pid_t) -> Favourite? {
        let front = property("cTab", of: windowObject(window))
        guard case .success(let address) = ask("getd", property("pURL", of: front), pid: pid),
              case .success(let title) = ask("getd", property("pnam", of: front), pid: pid) else { return nil }
        return Favourite.page(title: title.stringValue ?? "", address: address.stringValue ?? "")
    }

    /// The site of every tab. The addresses live only inside this function: what leaves it is the site's name.
    private static func sites(window: Int, pid: pid_t, count: Int) -> [String] {
        let everyTab = object("bTab", form: "indx", all, in: windowObject(window))
        guard case .success(let answer) = ask("getd", property("pURL", of: everyTab), pid: pid) else { return [] }
        let sites = strings(answer).map(SiteName.of)
        return sites.count == count ? sites : []
    }

    private static func titles(window: Int, pid: pid_t) -> Result<[String], NSError> {
        let everyTab = object("bTab", form: "indx", all, in: windowObject(window))
        return ask("getd", property("pnam", of: everyTab), pid: pid).map(strings)
    }

    // MARK: - Building the messages

    private static func windowObject(_ id: Int) -> NSAppleEventDescriptor {
        object("cwin", form: "ID  ", NSAppleEventDescriptor(int32: Int32(clamping: id)), in: .null())
    }

    private static func property(_ name: String, of container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        object("prop", form: "prop", NSAppleEventDescriptor(typeCode: code(name)), in: container)
    }

    /// "every", as in "every tab".
    private static var all: NSAppleEventDescriptor {
        var value = code("all ")
        return NSAppleEventDescriptor(descriptorType: code("abso"), bytes: &value, length: MemoryLayout<OSType>.size)!
    }

    private static func object(
        _ kind: String, form: String, _ which: NSAppleEventDescriptor, in container: NSAppleEventDescriptor
    ) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(kind)), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: code("form"))
        record.setDescriptor(which, forKeyword: code("seld"))
        record.setDescriptor(container, forKeyword: code("from"))
        return record.coerce(toDescriptorType: code("obj ")) ?? record
    }

    private static func ask(
        _ verb: String, _ subject: NSAppleEventDescriptor, value: NSAppleEventDescriptor? = nil, pid: pid_t
    ) -> Result<NSAppleEventDescriptor, NSError> {
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code(verb),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: pid),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(subject, forKeyword: code("----"))
        if let value { event.setParam(value, forKeyword: code("data")) }
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2)
            if let error = reply.paramDescriptor(forKeyword: code("errn")), error.int32Value != 0 {
                return .failure(NSError(domain: NSOSStatusErrorDomain, code: Int(error.int32Value)))
            }
            return .success(reply.paramDescriptor(forKeyword: code("----")) ?? .null())
        } catch {
            return .failure(error as NSError)
        }
    }

    private static func strings(_ answer: NSAppleEventDescriptor) -> [String] {
        if answer.descriptorType == code("list") {
            guard answer.numberOfItems > 0 else { return [] }
            return (1...answer.numberOfItems).map { answer.atIndex($0)?.stringValue ?? "" }
        }
        return answer.stringValue.map { [$0] } ?? []
    }

    private static func code(_ text: String) -> OSType {
        precondition(text.utf8.count == 4)
        return text.utf8.reduce(0) { $0 << 8 + OSType($1) }
    }
}
