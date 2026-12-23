import AppKit

/// Watches the pointer while Safari is in front, and lets the panel out and in.
final class Bridge {
    var isPaused = false { didSet { isPaused ? sleep() : wake() } }

    private let panel = Panel()
    private let keys = Keys()
    let sound = Sound()
    private let queue = DispatchQueue(label: "safari", qos: .userInteractive)
    /// Of its own: macOS sometimes never answers this question, and that must not hold up the others.
    private let permissionQueue = DispatchQueue(label: "permission")
    private var pid: pid_t?
    private var monitors: [Any] = []
    /// Fast, only while a coming or leaving is being counted: a pointer that stops moving sends no events.
    private var clock: Timer?
    /// Slow, only while the panel is out: Safari's window can close or move under it, and tabs change.
    private var pulse: Timer?
    private var beats = 0
    private var cameAt: TimeInterval = 0
    /// When he last used one of our keys, and where the pointer was then.
    private var keyedAt: TimeInterval = 0
    private var keyedFrom = CGPoint.zero
    private var lastPointer = CGPoint.zero

    private var window: (id: Int, layout: Layout)?
    private var windowReadAt: TimeInterval = 0
    private var reveal = Reveal()
    /// The front window's tabs, and only while Safari is in front: no titles are kept longer than needed.
    private var known: (id: Int, tabs: Safari.Tabs)?
    /// Which of them have sound, as the extension said last; dropped with them.
    private var heard: (id: Int, report: SoundReport)?
    /// The order James dragged the tabs into, for each window where he did.
    private var orders: [Int: TabOrder] = [:]
    /// How wide he pulled the panel; nil: never.
    private var width = PanelWidth.saved()
    private var asking = false
    /// He called the panel before Safari had named this window's tabs: it comes with the answer.
    private var isCallWaiting = false
    /// Goes up when James changes something in Safari: what Safari answered to an older question no longer counts.
    private var era = 0
    private var isAllowed = true
    /// At most one permission question each time Safari comes to the front.
    private var hasAskedPermission = false
    /// While macOS's question is on the screen, Safari is asked nothing: a second question could close it.
    private var isWaitingForPermission = false
    private var hasSeenPointer = false
    private var gotNoTabs = false
    private var pendingPick: DispatchWorkItem?

    func start(version: String) {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.wake() }
        }
        panel.list.picked = { [weak self] in self?.pick($0) }
        panel.list.closed = { [weak self] in self?.close($0) }
        panel.list.arranged = { [weak self] in self?.arrange($0) }
        panel.list.turned = { [weak self] in self?.turn($0) }
        sound.heard = { [weak self] in self?.hear($0, window: $1) }
        sound.start()
        Chime.prepare()
        openGear(version: version)
        // The watch outside sees no movement over the app's own panel, so the panel tells itself.
        panel.list.stirred = { [weak self] in self?.look() }
        panel.list.favourites.stirred = { [weak self] in self?.look() }
        panel.pulled = { [weak self] in self?.pull($0) }
        keys.pressed = { [weak self] in self?.press($0) }
        panel.list.favourites.picked = { [weak self] in self?.visit($0) }
        panel.list.favourites.wantsPage = { [weak self] in self?.addPage() }
        wake()
    }

    /// The page behind the gear: what he chose before, and what he chooses now.
    private func openGear(version: String) {
        let page = panel.list.page
        Chime.loudness = Choices.loudness()
        SoundSign.place = Choices.place()
        page.fill(loudness: Chime.loudness)
        page.fill(place: SoundSign.place)
        page.loudened = {
            Chime.loudness = $0
            Chime.play(isMuted: true)
            Choices.save(loudness: $0)
        }
        page.placed = { [weak self] in
            SoundSign.place = $0
            self?.panel.list.placeSigns()
            Choices.save(place: $0)
        }
        page.wantsSwitch = { [weak self] in self?.sound.showSwitch() }
        panel.list.about = { [weak self] in
            guard let self else { return "" }
            page.isOff = self.sound.state == .off
            return "\(version)  ·  \(self.sound.trouble ?? self.status)"
        }
    }

    /// One line for the menu, so that "nothing happens" has a reason James can read out.
    var status: String {
        if isPaused { return "Paused" }
        if isWaitingForPermission { return "Waiting for macOS: may it talk to Safari?" }
        if !isAllowed { return "Not allowed to talk to Safari" }
        if monitors.isEmpty { return "Resting: Safari is not in front" }
        if window == nil { return "Sees no Safari window" }
        if !hasSeenPointer { return "Does not see the pointer" }
        if let known { return known.tabs.titles.count == 1 ? "Sees 1 tab" : "Sees \(known.tabs.titles.count) tabs" }
        return gotNoTabs ? "Safari names no tabs for this window" : "Waiting for Safari"
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // MARK: - Safari in front or not

    /// Nothing at all runs while another app is in front: no watching, no clock, no questions to Safari.
    private func wake() {
        let front = NSWorkspace.shared.frontmostApplication
        guard !isPaused, let front, front.bundleIdentifier == Safari.bundleID else { return sleep() }
        putAway()
        if monitors.isEmpty {
            let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseUp]
            if let outside = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
                guard let self else { return }
                self.hasSeenPointer = true
                // A click on the page: he is done with the panel he called from the keyboard.
                if event.type == .leftMouseDown || event.type == .rightMouseDown { return self.endCall() }
                self.look(rereadsWindow: event.type == .leftMouseUp)
            }) { monitors.append(outside) }
        }
        nameKeys()
        sound.recheck()
        // James may have changed the permission in System Settings meanwhile: the next question finds out.
        if !isWaitingForPermission {
            isAllowed = true
            hasAskedPermission = false
        }
        if pid != front.processIdentifier {
            pid = front.processIdentifier
            orders = [:]  // another Safari, other windows
            readWindow(thenAsks: false)
            requestPermission()
        } else {
            readWindow()
            askTabs()
        }
    }

    private func sleep() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        putAway()
        window = nil
        pendingPick?.cancel()
        pendingPick = nil
        forgetTabs()
    }

    private func forgetTabs() {
        known = nil
        heard = nil
        panel.list.forget()
    }

    /// Away at once, without the slide: what it belonged to is gone.
    private func putAway() {
        isCallWaiting = false
        reveal.reset()
        stopTimers()
        panel.vanish()
        nameKeys()
    }

    /// A panel he called from the keyboard goes when he turns to something else: a click, this app's menu, or nothing for a while.
    func endCall() {
        isCallWaiting = false
        if reveal.isCalled { dismiss() }
    }

    /// Sent away by a key, with the slide.
    private func dismiss() {
        guard reveal.isOut else { return }
        reveal.dismiss()
        stopTimers()
        panel.leave()
        nameKeys()
    }

    private func requestPermission() {
        guard let pid, !hasAskedPermission else { return isAllowed = false }
        hasAskedPermission = true
        isWaitingForPermission = true
        isAllowed = false
        permissionQueue.async { [weak self] in
            let answer = Safari.askPermission(pid: pid)
            DispatchQueue.main.async {
                self?.isWaitingForPermission = false
                // No clear answer: the next question to Safari shows how things stand.
                self?.isAllowed = answer != .refused
                self?.askTabs()
            }
        }
    }

    // MARK: - The pointer

    private func look(rereadsWindow: Bool = false) {
        // No monitors: Safari is not in front, and a menu or a drag has only just ended.
        guard pid != nil, !monitors.isEmpty else { return }
        let now = Self.now, pointer = Pointer.place()
        // While he is at the keys, a pointer that only trembles changes nothing.
        guard !panel.isHeld, !reveal.isCalled || hypot(pointer.x - keyedFrom.x, pointer.y - keyedFrom.y) > 3 else { return nameKeys() }
        // Safari's window can move without a word, so its place is read again now and then: seldom while the pointer
        // is far from the edge, and after every click, which is how windows are moved.
        if !reveal.isOut {
            let isNear = window.map { pointer.x < $0.layout.strip.maxX + 250 } ?? false
            if rereadsWindow || now - windowReadAt > (isNear ? 0.4 : 1.5) {
                readWindow()
                // Asked before the panel comes, so that it comes with its signs.
                if isNear { askSound() }
            }
        }
        guard let window else {
            reveal.reset()
            return stopClock()
        }
        switch reveal.pointer(at: pointer, layout: window.layout, buttonDown: NSEvent.pressedMouseButtons != 0, now: now) {
        case .come: come(window)
        case .leave:
            stopTimers()
            panel.leave()
        case .stay: break
        }
        if reveal.isOut || !keys.isQuiet { nameKeys() }
        reveal.isCounting ? startClock() : stopClock()
    }

    private func come(_ window: (id: Int, layout: Layout)) {
        guard !isAllowed || known?.id == window.id else {
            // No tabs known: Safari's Settings window, or an answer still on its way, which looks again (`receive`).
            reveal.reset()
            askTabs()
            return
        }
        panel.place(window.layout)
        if isAllowed {
            show(scrolls: true)
        } else {
            panel.list.say("Drawbridge may not talk to Safari yet.\n\nSystem Settings → Privacy & Security → Automation → Drawbridge → turn on Safari.")
        }
        panel.come()
        cameAt = Self.now
        startPulse()
        askTabs()
        askSound()
        if sound.state == .off { sound.recheck() }  // he may have switched it on a moment ago
    }

    private func startClock() {
        guard clock == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.look() }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func stopClock() {
        clock?.invalidate()
        clock = nil
    }

    private func startPulse() {
        pulse?.invalidate()
        beats = 0
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.beat() }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        pulse = timer
    }

    private func beat() {
        guard reveal.isOut else { return }
        let before = window
        readWindow()
        guard let window, window.id == before?.id else { return putAway() }
        // Called and then left alone: it must not keep the arrows for good.
        if Self.now - keyedAt > 10, !panel.isHeld { endCall() }
        guard reveal.isOut else { return }
        nameKeys()
        guard !panel.isHeld else { return }
        askSound()
        if window.layout != before?.layout { panel.place(window.layout) }
        // Fresh titles while James is at the panel; seldom when the pointer just rests there.
        beats += 1
        let pointer = Pointer.place()
        if pointer != lastPointer || reveal.isCalled || beats % 10 == 0 { askTabs() }
        lastPointer = pointer
    }

    private func stopTimers() {
        stopClock()
        pulse?.invalidate()
        pulse = nil
        sound.rest()
    }

    // MARK: - Safari's window and tabs

    /// Place and number of Safari's front window. macOS gives these to any app; window names are not asked for.
    private func readWindow(thenAsks asks: Bool = true) {
        windowReadAt = Self.now
        let before = window?.id
        window = nil
        guard let pid, let main = NSScreen.screens.first,
              let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]]
        else { return }
        for one in all {
            guard one[kCGWindowOwnerPID] as? pid_t == pid, one[kCGWindowLayer] as? Int == 0,
                  let id = one[kCGWindowNumber] as? Int, let bounds = one[kCGWindowBounds] as? NSDictionary,
                  let raw = CGRect(dictionaryRepresentation: bounds), raw.width > 300, raw.height > 200 else { continue }
            let frame = CGRect(x: raw.minX, y: main.frame.maxY - raw.maxY, width: raw.width, height: raw.height)
            let screen = NSScreen.screens.max { $0.frame.intersection(frame).area < $1.frame.intersection(frame).area }
            if let screen, let layout = Layout.over(window: frame, screen: screen.frame, wanted: width) { window = (id, layout) }
            break
        }
        guard window?.id != before else { return }
        forgetTabs()
        if asks { askTabs() }
    }

    private func askTabs() {
        guard !asking, let pid, let id = window?.id, isAllowed else { return }
        asking = true
        queue.async { [weak self, era] in
            let answer = Safari.tabs(window: id, pid: pid)
            DispatchQueue.main.async { self?.receive(answer, window: id, era: era) }
        }
    }

    private func receive(_ answer: Safari.Answer, window id: Int, era asked: Int) {
        asking = false
        gotNoTabs = answer == .nothing
        // An answer about a window that is no longer in front, or from before he changed something: ask again.
        guard window?.id == id, asked == era else { return askTabs() }
        // The list stands still while he has a tab in his hand; `beat` asks again.
        guard !panel.list.isDragging else { return }
        switch answer {
        case .tabs(let tabs):
            var tabs = tabs
            // No sites this time (Safari was slow, or a tab opened between the two questions): keep the icons there are.
            if tabs.sites.isEmpty, let old = known?.tabs, old.titles.count == tabs.titles.count { tabs.sites = old.sites }
            learn(tabs, window: id)
        case .notAllowed: isAllowed = false
        case .notAsked: return requestPermission()
        case .busy: return
        case .nothing:
            isCallWaiting = false
            return forgetTabs()
        }
        if isCallWaiting {
            isCallWaiting = false
            // Not when Safari took so long that he has turned to something else.
            if Self.now - keyedAt < 3 { call() }
            nameKeys()
        }
        // The pointer may have been waiting at the edge for this answer.
        if !reveal.isOut { look() }
    }

    private func visit(_ favourite: Favourite) {
        // A favourite replaces the page James is on. A click meant for the page's own corner, just as the panel comes over
        // it, must not do that.
        guard let pid, let id = window?.id, isAllowed, Self.now - cameAt > 0.4 else { return }
        beats = 6  // so the new name is asked for again in about two seconds
        queue.async { [weak self] in
            Safari.visit(favourite, window: id, pid: pid)
            DispatchQueue.main.async { self?.askTabs() }
        }
    }

    /// James pressed +: the page he is on becomes a favourite.
    private func addPage() {
        guard let pid, let id = window?.id, isAllowed, Self.now - cameAt > 0.4 else { return }
        queue.async { [weak self] in
            let page = Safari.page(window: id, pid: pid)
            DispatchQueue.main.async { self?.panel.list.favourites.add(page) }
        }
    }

    // MARK: - What James does with the tabs

    /// How the tabs of the front window stand now.
    private func learn(_ tabs: Safari.Tabs, window id: Int) {
        let isNews = known?.id != id || known?.tabs != tabs
        known = (id, tabs)
        // Another tab came in front: the signs stay on their tabs until the extension has spoken again.
        if heard?.id == id { heard?.report.move(front: tabs.current) }
        if isNews { askSound(isNews: true) }
        orders[id]?.follow(tabs.titles.map(\.hashValue))
        guard reveal.isOut else { return }
        show(scrolls: false)
        // Called with a list a moment old: the light goes to the tab that is really in front, unless an arrow has moved it.
        if reveal.isCalled, !panel.list.isChosen { panel.list.markCurrent() }
    }

    private func show(scrolls: Bool) {
        guard let known else { return }
        let names = known.tabs.names, places = orders[known.id]?.places ?? Array(names.indices)
        // Only when it speaks of exactly these tabs: rather no sign than one on the wrong tab.
        let sounds = heard.flatMap { $0.id == known.id && $0.report.fits(count: names.count, current: known.tabs.current) ? $0.report : nil }
        panel.list.show(places.map { TabList.Row(name: names[$0], place: $0, isCurrent: $0 == known.tabs.current, sound: sounds?[$0] ?? .none) }, scrolls: scrolls)
    }

    // MARK: - Sound

    private func askSound(isNews: Bool = false) {
        // Safari must be there: the message would start it.
        guard !monitors.isEmpty, let id = window?.id, let pid, NSRunningApplication(processIdentifier: pid)?.isTerminated == false else { return }
        if sound.isSilent, heard != nil {
            heard = nil
            if reveal.isOut, !panel.isHeld { show(scrolls: false) }
        }
        sound.ask(window: id, isNews: isNews)
    }

    private func hear(_ report: SoundReport, window id: Int) {
        // Safari is no longer in front, or another window is.
        guard !monitors.isEmpty, window?.id == id else { return }
        if let known, known.id == id, !report.fits(count: known.tabs.titles.count, current: known.tabs.current) { return }
        heard = (id, report)
        if reveal.isOut, !panel.isHeld { show(scrolls: false) }
    }

    /// He clicked a speaker. The row shows it already.
    private func turn(_ row: TabList.Row) {
        // The panel's first moment: the click was meant for the page.
        guard let known, let heard, heard.id == known.id, window?.id == known.id, let id = heard.report.id(row.place), Self.now - cameAt > 0.25 else { return show(scrolls: false) }
        let isMuted = row.sound == .muted
        Chime.play(isMuted: isMuted)
        self.heard?.report.turn(row.place, muted: isMuted)
        sound.mute(id, to: isMuted, window: known.id)
    }

    private func pick(_ row: TabList.Row) {
        guard let known else { return }
        // Only the last click counts, if Safari was too busy for the ones before.
        pendingPick?.cancel()
        let item = change { Safari.show(tab: row.place, titled: row.name.title, of: known.tabs.titles.count, window: $0, pid: $1) }
        pendingPick = item
        // It holds titles: let go of it as soon as it is done.
        item?.notify(queue: .main) { [weak self, weak item] in
            if self?.pendingPick === item { self?.pendingPick = nil }
        }
    }

    /// Not in the panel's first moment, like the favourites: a click meant for the page must not close a tab.
    private func close(_ row: TabList.Row) {
        guard let known, Self.now - cameAt > 0.4 else { return }
        change { Safari.close(tab: row.place, of: known.tabs, window: $0, pid: $1) }
    }

    /// Changes something in Safari's front window and shows how its tabs stand then, or asks when that isn't clear.
    @discardableResult private func change(_ work: @escaping (Int, pid_t) -> Safari.Tabs?) -> DispatchWorkItem? {
        guard let pid, let id = window?.id, known?.id == id else { return nil }
        era += 1
        let item = DispatchWorkItem { [weak self] in
            let after = work(id, pid)
            DispatchQueue.main.async {
                guard let self, self.window?.id == id else { return }
                if let after, !self.panel.list.isDragging { self.learn(after, window: id) } else { self.askTabs() }
            }
        }
        queue.async(execute: item)
        return item
    }

    private func arrange(_ places: [Int]) {
        guard let known, places.count == known.tabs.titles.count else { return }
        if orders.count > 30 { orders = [:] }  // windows long gone
        orders[known.id] = TabOrder(places, prints: known.tabs.titles.map(\.hashValue))
        show(scrolls: false)
    }

    private func pull(_ width: CGFloat?) {
        self.width = width
        PanelWidth.save(width)
        readWindow()
        guard reveal.isOut else { return }
        guard let window else { return putAway() }
        panel.place(window.layout)
        look()
    }

    // MARK: - Keys

    /// Which keys macOS hands to Drawbridge right now. None unless Safari is in front. The two that call the panel, then; the plain ones only
    /// while the panel is out and James is at it: he called it, his pointer is on it, or he has a tab or the edge in his hand. Return only
    /// once an arrow has chosen a tab. All else he types never comes here.
    private func nameKeys() {
        var wanted: Set<Keys.Key> = monitors.isEmpty ? [] : [.callDown, .callUp]
        // An open menu needs the arrows itself.
        if !wanted.isEmpty, reveal.isOut, let window, !panel.list.hasMenu,
           reveal.isCalled || panel.isHeld || window.layout.panel.contains(Pointer.place()) {
            wanted.formUnion([.down, .up, .leave])
            if panel.list.isChosen { wanted.insert(.open) }
        }
        keys.name(wanted)
    }

    private func press(_ key: Keys.Key) {
        keyedAt = Self.now
        keyedFrom = Pointer.place()
        switch key {
        case .callDown where !reveal.isOut, .callUp where !reveal.isOut: call()
        case .callDown, .callUp, .down, .up:
            if key == .callDown || key == .callUp { reveal.call() }  // out already, but from now on he is at the keyboard
            panel.list.step(key == .callDown || key == .down ? 1 : -1)
        case .open:
            panel.list.openMarked()
            dismiss()
        case .leave:
            // With a tab or the edge in his hand, Esc only puts that back.
            if !panel.putBack() { dismiss() }
        }
        nameKeys()
    }

    private func call() {
        readWindow()
        isCallWaiting = isAllowed && window != nil && known?.id != window?.id
        guard let window, !isCallWaiting else { return askTabs() }
        reveal.call()
        come(window)
        panel.list.markCurrent()
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
}
