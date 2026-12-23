import AppKit
import SafariServices

/// The way to the small extension in Safari (app/Extension), and the only one. Two messages go there: "which tabs of the front window play?" and
/// "mute this one, or give it its sound back". What comes back is a `SoundReport`: numbers.
///
/// Safari itself carries the messages there. The answers come through one mailbox: of all sealed programs, macOS lets only the app open it and only the
/// extension write to it (tried on 2026-12-23). Nothing is written to the disk.
final class Sound {
    enum State { case unknown, on, off }

    var heard: ((SoundReport, _ window: Int) -> Void)?
    /// Whether the extension is switched on in Safari's settings, as far as is known.
    private(set) var state = State.unknown
    /// It has not answered for a while. In a private window that is as it should be, unless he allowed it there in Safari's settings.
    var isSilent: Bool { questions.isSilent(now: Self.now) }

    private static let extensionID = "com.james.drawbridge.sound"
    private var mailbox: CFMessagePort?
    private var questions = Questions()
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// For the menu, so that missing signs have a reason he can read out; nil when all is well.
    var trouble: String? {
        if mailbox == nil { return "Sound: macOS refused the mailbox" }
        return state != .off && isSilent ? "Sound: no answer from Safari's half" : nil
    }

    func start() { takeMailbox() }

    /// macOS gives it to one program at a time: when it was taken, `recheck` tries again.
    private func takeMailbox() {
        guard mailbox == nil else { return }
        // `Sound` lives as long as the app, so the mailbox may point to it plainly.
        var me = CFMessagePortContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        mailbox = CFMessagePortCreateLocal(nil, SoundReport.mailbox as CFString, { _, _, data, me in
            if let data, let me, let report = try? JSONDecoder().decode(SoundReport.self, from: data as Data) {
                Unmanaged<Sound>.fromOpaque(me).takeUnretainedValue().receive(report)
            }
            return nil
        }, &me, nil)
        if let mailbox { CFRunLoopAddSource(CFRunLoopGetMain(), CFMessagePortCreateRunLoopSource(nil, mailbox, 0), .commonModes) }
    }

    /// `isNews`: something has just changed; else it is asked only now and then.
    func ask(window: Int, isNews: Bool) {
        if isNews || questions.isDue(window: window, now: Self.now) { send("which", window: window) }
    }

    /// The panel is away.
    func rest() { questions.rest() }

    /// `id`: Safari's own number for that tab, from the report he saw.
    func mute(_ id: Int, to isMuted: Bool, window: Int) { send("mute", ["id": id, "muted": isMuted], window: window, isClick: true) }

    /// He may just have switched it on, or off.
    func recheck() {
        takeMailbox()
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: Self.extensionID) { [weak self] state, _ in
            DispatchQueue.main.async { self?.state = state.map { $0.isEnabled ? .on : .off } ?? .off }
        }
    }

    /// Safari's own settings, at this extension.
    func showSwitch() { SFSafariApplication.showPreferencesForExtension(withIdentifier: Self.extensionID) }

    private func send(_ name: String, _ more: [String: Any] = [:], window: Int, isClick: Bool = false) {
        guard state != .off, mailbox != nil else { return }
        let ask = questions.next(window: window, isClick: isClick, now: Self.now)
        SFSafariApplication.dispatchMessage(withName: name, toExtensionWithIdentifier: Self.extensionID, userInfo: more.merging(["ask": ask]) { $1 })
    }

    private func receive(_ report: SoundReport) {
        if questions.takes(report.ask) { heard?(report, questions.window) }
    }
}
