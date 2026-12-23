import Foundation

/// Whether a tab makes sound.
enum TabSound { case none, playing, muted }

/// All that the extension in Safari (app/Extension) ever says: numbers about the front window's tabs. This file is part of both halves, and
/// nothing gets through it but numbers.
struct SoundReport: Codable, Equatable {
    /// Where it is handed over. The app has the right to open this one mailbox, the extension to write to it: the two permission files.
    static let mailbox = "com.james.drawbridge.mailbox"

    /// Which question this answers.
    private(set) var ask: Int
    /// Safari's own number for each tab, in the order of the tabs.
    private var ids: [Int]
    private var current: Int
    private var playing: Set<Int>
    private var muted: Set<Int>

    /// nil when it says anything else than plain numbers that fit together.
    init?(_ said: Any?) {
        guard let said = said as? [String: Any], said.count == 5, let ask = said["ask"] as? Int, let ids = said["ids"] as? [Int], let current = said["current"] as? Int,
              let playing = said["playing"] as? [Int], let muted = said["muted"] as? [Int],
              ask >= 0, ids.count <= 5000, Set(ids).count == ids.count, current == -1 || ids.indices.contains(current),
              (playing + muted).allSatisfy(ids.indices.contains) else { return nil }
        (self.ask, self.ids, self.current, self.playing, self.muted) = (ask, ids, current, Set(playing), Set(muted))
    }

    /// Whether it is about these tabs: as many, and the same one in front.
    func fits(count: Int, current: Int?) -> Bool { count == ids.count && (current == nil || current == self.current) }

    /// A muted tab says so even when it is quiet, or there would be no way back.
    subscript(place: Int) -> TabSound { muted.contains(place) ? .muted : playing.contains(place) ? .playing : .none }

    func id(_ place: Int) -> Int? { ids.indices.contains(place) ? ids[place] : nil }

    /// He clicked: shown at once, until Safari's own answer comes.
    mutating func turn(_ place: Int, muted isMuted: Bool) {
        if isMuted { muted.insert(place) } else { muted.remove(place) }
    }

    /// The same tabs, another one in front.
    mutating func move(front: Int?) { if let front, ids.indices.contains(front) { current = front } }
}

/// The questions to the extension. Each has a number, so that an answer from before he clicked, or about another window, no longer counts. After a
/// question the extension goes on for three seconds by itself, under the same number.
struct Questions {
    /// So often it is asked again, so that it never stops while the panel is out. Seldom, because every question costs Safari some work.
    static let pace: TimeInterval = 2
    /// So long without an answer: something is wrong, and old signs must not stay.
    static let patience: TimeInterval = 4

    private(set) var window = 0
    private var number = 0, countsFrom = 1
    private var askedAt = -TimeInterval.infinity, waitsSince: TimeInterval?

    /// Whether it is time to ask again.
    func isDue(window: Int, now: TimeInterval) -> Bool { window != self.window || now - askedAt >= Self.pace }

    func isSilent(now: TimeInterval) -> Bool { waitsSince.map { now - $0 >= Self.patience } ?? false }

    /// The number of the next one. `isClick`: whatever was asked before no longer counts.
    mutating func next(window: Int, isClick: Bool = false, now: TimeInterval) -> Int {
        number += 1
        if window != self.window || isClick { countsFrom = number }
        if window != self.window { waitsSince = nil }
        self.window = window
        askedAt = now
        waitsSince = waitsSince ?? now
        return number
    }

    /// Whether this answer still counts. An older one than the last that came doesn't.
    mutating func takes(_ answer: Int) -> Bool {
        guard answer >= countsFrom, answer <= number else { return false }
        countsFrom = answer
        waitsSince = nil
        return true
    }

    /// Nobody asked for a while, so nobody owes an answer.
    mutating func rest() { waitsSince = nil }
}
