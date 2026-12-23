import AppKit

/// Where the pointer is, and whether its button is down. The walk (tests/walk.swift) puts a pretend one in its place.
enum Pointer {
    static var place: () -> CGPoint = { NSEvent.mouseLocation }
    static var isDown: () -> Bool = { NSEvent.pressedMouseButtons & 1 == 1 }
}

/// The rounded card: James's favourites, and below them the tabs in his order.
final class TabList: NSView, NSTableViewDataSource, NSTableViewDelegate {
    struct Row: Equatable {
        var name: TabName
        /// Its place in Safari, counted from 0; not its place here.
        var place: Int
        var isCurrent: Bool
        var sound = TabSound.none
    }

    var picked: ((Row) -> Void)?
    var closed: ((Row) -> Void)?
    /// He clicked a tab's speaker: muted or not as the row says now.
    var turned: ((Row) -> Void)?
    /// He dropped a tab somewhere else: the tabs' places in Safari, in the order he wants to see them.
    var arranged: (([Int]) -> Void)?
    /// The pointer moved on the card, came onto it or left it, or something left his hand.
    var stirred: (() -> Void)?
    /// While the panel slides away, a click is meant for the page behind it.
    var isLeaving = false {
        didSet {
            favourites.isLeaving = isLeaving
            page.isLeaving = isLeaving
            gear.isPointed = false
            eachRow { row, _ in row.sign.isMoving = !isLeaving }
            guard isLeaving else { return }
            putBack()
            restsAt = nil
            mark(nil)
        }
    }
    let favourites = FavouriteGrid()
    let page = SettingsPage()
    /// Beside the gear while its page is out: the version, and how things stand.
    var about: (() -> String)?
    /// While a menu is open the panel stays, and the arrows belong to the menu.
    var hasMenu: Bool { favourites.isHeld }
    var isHeld: Bool { drag != nil || hasMenu }
    var isDragging: Bool { drag != nil }

    private let card = NSVisualEffectView()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let note = NSTextField(wrappingLabelWithString: "")
    private let gear = GearCell()
    /// Holds the page and hides what of it is not out yet.
    private let drawer = NSView()
    private let words = NSTextField(labelWithString: "")
    private(set) var isPageOut = false
    /// The strip at the foot where the gear is; the tabs end above it.
    private static let foot: CGFloat = 34
    private var rows: [Row] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width: 2, height: -1)

        card.material = .sidebar
        card.blendingMode = .behindWindow
        card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 14
        card.layer?.cornerCurve = .continuous
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 0.5
        addSubview(card)

        table.addTableColumn(NSTableColumn(identifier: .init("tab")))
        table.headerView = nil
        table.backgroundColor = .clear
        table.style = .plain
        table.rowHeight = 36
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.selectionHighlightStyle = .none
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        // The panel's edge, which he can pull, lies over the last points.
        scroll.scrollerInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 5)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        card.addSubview(scroll)
        card.addSubview(favourites)
        favourites.resized = { [weak self] in self?.needsLayout = true }
        card.addSubview(gear)
        gear.clicked = { [weak self] in if let self { self.bring(page: !self.isPageOut) } }
        page.stirred = { [weak self] in self?.stirred?() }
        drawer.clipsToBounds = true
        drawer.addSubview(page)
        card.addSubview(drawer)
        words.font = .systemFont(ofSize: 11)
        words.textColor = .secondaryLabelColor
        words.lineBreakMode = .byTruncatingTail
        words.isHidden = true
        card.addSubview(words)

        note.isHidden = true
        note.alignment = .center
        note.textColor = .secondaryLabelColor
        card.addSubview(note)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        card.frame = bounds
        card.layer?.borderColor = NSColor.separatorColor.cgColor
        arrange { $0.frame = $1 }
        // Its middle stands under the middles of the tabs' icons.
        gear.frame = CGRect(x: 15, y: (Self.foot - 26) / 2 + 1, width: 26, height: 26)
        words.frame = CGRect(x: 47, y: (Self.foot - 14) / 2 + 1, width: max(0, card.bounds.width - 65), height: 14)
        table.tableColumns.first?.width = card.bounds.width
        note.frame = scroll.frame.insetBy(dx: 20, dy: 0).divided(atDistance: 160, from: .maxYEdge).slice
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: 14, cornerHeight: 14, transform: nil)
    }

    /// The favourites, the tabs and the drawer, from the top. In a low window the favourites make room, so that he still sees two tabs or so.
    private func arrange(_ put: (NSView, CGRect) -> Void) {
        let all = card.bounds, tall = favourites.height(width: all.width), out = isPageOut ? min(page.height, max(0, all.height - Self.foot)) : 0
        let top = out > 0 && all.height - Self.foot - out < tall + 84 ? 0 : tall
        favourites.isHidden = top == 0 && tall > 0
        favourites.frame = CGRect(x: 0, y: all.height - tall, width: all.width, height: tall)
        put(scroll, CGRect(x: 0, y: Self.foot + out, width: all.width, height: max(0, all.height - top - Self.foot - out)))
        put(drawer, CGRect(x: 0, y: Self.foot, width: all.width, height: out))
        put(page, CGRect(x: 0, y: out - page.height, width: all.width, height: page.height))
    }

    /// The gear's page comes up under the tabs, or goes. False when it stood that way already.
    @discardableResult func bring(page isOut: Bool) -> Bool {
        guard isOut != isPageOut, !(isOut && isLeaving) else { return false }
        page.bar.letGo()
        isPageOut = isOut
        gear.isOpen = isOut
        words.stringValue = isOut ? about?() ?? "" : ""
        words.toolTip = words.stringValue
        words.isHidden = !isOut
        page.isMoving = isOut
        if Self.isStill || isLeaving {
            arrange { $0.frame = $1 }
        } else {
            NSAnimationContext.runAnimationGroup {
                $0.duration = 0.22
                $0.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
                arrange { $0.animator().frame = $1 }
            }
        }
        markPointed()
        return true
    }

    /// He chose the other place for the speaker: every row has to look again.
    func placeSigns() {
        eachRow { row, _ in
            row.needsLayout = true
            row.sign.needsLayout = true
        }
    }

    // MARK: - What it shows

    /// `scrolls`: bring the tab in front into view, when the panel is about to come out.
    func show(_ new: [Row], scrolls: Bool) {
        note.isHidden = true
        scroll.isHidden = false
        let change = new.map(\.name).difference(from: rows.map(\.name))
        let isOneStep = change.count == abs(new.count - rows.count) && change.count <= 3
        let hasOther = new.count != rows.count
        let lit = marked.flatMap { rows.indices.contains($0) ? rows[$0].name : nil }
        rows = new
        if hasOther { shiftedAt = ProcessInfo.processInfo.systemUptime }
        if hasOther, isOneStep, !scrolls {
            // A tab was closed or opened: the others move up or make room.
            table.beginUpdates()
            for step in change {
                switch step {
                case .remove(let row, _, _): table.removeRows(at: [row], withAnimation: Self.isStill ? [] : [.effectFade, .slideUp])
                case .insert(let row, _, _): table.insertRows(at: [row], withAnimation: Self.isStill ? [] : [.effectFade, .slideDown])
                }
            }
            table.endUpdates()
        } else if hasOther {
            table.reloadData()
        }
        // The rows stay where they are and only what they say changes, so the one under the pointer stays lit.
        eachRow { $0.fill(rows[$1]) }
        // The row the keys have lit stays lit wherever it is now. In the same number of rows it may just have another name.
        if let at = marked, hasOther || rows[at].name != lit {
            let now = rows.indices.filter { rows[$0].name == lit }.min { abs($0 - at) < abs($1 - at) }
            mark(now ?? (hasOther ? nil : at), isChosen: isChosen && (now != nil || !hasOther))
        }
        if scrolls, let current = rows.firstIndex(where: \.isCurrent) {
            layoutSubtreeIfNeeded()
            table.scrollRowToVisible(current)
        }
        markPointed()
    }

    /// Drops the titles, on screen and off.
    func forget() {
        putBack()
        rows = []
        mark(nil)
        table.reloadData()
        table.layoutSubtreeIfNeeded()
        Icons.forget()
    }

    func say(_ message: String) {
        note.stringValue = message
        note.isHidden = false
        scroll.isHidden = true
    }

    private static var isStill: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func eachRow(_ body: (TabRow, Int) -> Void) {
        table.enumerateAvailableRowViews { view, index in
            if rows.indices.contains(index), let row = view.view(atColumn: 0) as? TabRow { body(row, index) }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        // A new view each time: the table would keep used ones, titles and all, after `forget`.
        let view = TabRow()
        view.list = self
        view.fill(rows[row])
        view.light = light(row)
        view.isLifted = drag?.row == row
        view.sign.isMoving = !isLeaving
        return view
    }

    // MARK: - The lit row: under the pointer, or where the arrow keys went

    private var marked: Int?
    /// Which part of the lit row the pointer is on.
    private var part = TabRow.Part.tab
    /// Where the pointer was when he last used a key. Until it moves, rows that pass under it don't count.
    private var restsAt: CGPoint?
    private var isKeyed: Bool { restsAt != nil && marked != nil }
    /// An arrow key chose the lit row, so Return opens it.
    private(set) var isChosen = false

    private func light(_ row: Int) -> TabRow.Light {
        guard row == marked else { return .none }
        if isKeyed { return .row }
        if part == .speaker { return .speaker(hasClose: rows.count > 1) }
        return rows.count < 2 ? .only : part == .close ? .close : .rowAndClose
    }

    private func mark(_ row: Int?, isChosen: Bool = false) {
        marked = row
        self.isChosen = isChosen
        eachRow { $0.light = light($1) }
    }

    private func pointer(in view: NSView) -> CGPoint? {
        window.map { view.convert($0.convertPoint(fromScreen: Pointer.place()), from: nil) }
    }

    private func markPointed() {
        guard !isLeaving, drag == nil, let point = pointer(in: table), let onCard = pointer(in: card) else { return }
        // A finger that only touches the trackpad moves it by a point or two.
        if let restsAt, hypot(Pointer.place().x - restsAt.x, Pointer.place().y - restsAt.y) <= 3 { return }
        // Off the panel the pointer means nothing to a row the keys have lit.
        guard !isKeyed || card.bounds.contains(onCard) else { return }
        restsAt = nil
        let row = !scroll.isHidden && scroll.frame.contains(onCard) ? table.row(at: point) : -1
        part = row >= 0 ? TabRow.part(at: point, in: table.frameOfCell(atColumn: 0, row: row), sound: rows[row].sound) : .tab
        mark(row >= 0 ? row : nil)
    }

    override func mouseMoved(with event: NSEvent) {
        markPointed()
        stirred?()
    }
    @objc private func scrolled() { markPointed() }

    override func mouseEntered(with event: NSEvent) {
        markPointed()
        stirred?()
    }

    override func mouseExited(with event: NSEvent) {
        markPointed()
        stirred?()
    }

    /// The arrow keys: from the lit row, else from the tab in front. They stop at the ends.
    func step(_ by: Int) {
        guard !rows.isEmpty, drag == nil else { return }
        let from = marked ?? rows.firstIndex(where: \.isCurrent) ?? (by > 0 ? -1 : rows.count)
        light(up: min(max(from + by, 0), rows.count - 1), isChosen: true)
    }

    /// The panel was called from the keyboard: the tab in front is lit.
    func markCurrent() {
        if let current = rows.firstIndex(where: \.isCurrent), current != marked { light(up: current, isChosen: false) }
    }

    private func light(up row: Int, isChosen: Bool) {
        restsAt = Pointer.place()
        mark(row, isChosen: isChosen)
        table.scrollRowToVisible(row)
    }

    func openMarked() {
        if isChosen, let marked { open(marked) }
    }

    // MARK: - Opening and closing

    private func open(_ row: Int) {
        guard !isLeaving, rows.indices.contains(row) else { return }
        // Show it as chosen at once; Safari's own answer follows a moment later.
        for n in rows.indices { rows[n].isCurrent = n == row }
        eachRow { $0.fill(rows[$1]) }
        picked?(rows[row])
    }

    /// When a click last closed a tab, or tabs came or went: another one has just come under the pointer, and the second click of a double one
    /// must not close that too.
    private var shiftedAt: TimeInterval = 0

    /// `pressed`: the tab the row stood for when the button went down.
    fileprivate func click(_ view: TabRow, pressed: Row, part: TabRow.Part) {
        let row = table.row(for: view)
        guard !isLeaving, rows.indices.contains(row) else { return }
        guard part != .tab else { return open(row) }
        guard rows[row].name == pressed.name, rows[row].place == pressed.place else { return }
        guard part == .close else { return turn(row) }
        let now = ProcessInfo.processInfo.systemUptime
        guard rows.count > 1, now - shiftedAt > 0.25 else { return }
        shiftedAt = now
        closed?(rows[row])
    }

    /// Mutes the tab, or gives it its sound back. Shown at once; Safari's own answer follows.
    private func turn(_ row: Int) {
        guard rows[row].sound != .none else { return }
        rows[row].sound = rows[row].sound == .muted ? .playing : .muted
        eachRow { $0.fill(rows[$1]) }
        turned?(rows[row])
    }

    // MARK: - Dragging a tab

    /// `ghost` is a copy of the row in his hand; the row itself is invisible and keeps the place free.
    private var drag: (row: Int, ghost: TabRow, grip: CGFloat, before: [Row], link: CADisplayLink)?

    /// `point`: where in the row he took hold of it. A quick hand is already further when the drag begins.
    fileprivate func lift(_ view: TabRow, at point: CGPoint) {
        let row = table.row(for: view)
        guard !isLeaving, drag == nil, rows.count > 1, rows.indices.contains(row) else { return }
        let grip = card.convert(point, from: view).y - card.convert(view.bounds, from: view).minY
        mark(nil)
        let ghost = TabRow(frame: card.convert(table.frameOfCell(atColumn: 0, row: row), from: table))
        ghost.fill(rows[row])
        ghost.light = .inHand
        ghost.wantsLayer = true
        ghost.layer?.shadowOpacity = 0.3
        ghost.layer?.shadowRadius = 6
        ghost.layer?.shadowOffset = CGSize(width: 0, height: -2)
        ghost.layer?.shadowPath = CGPath(roundedRect: ghost.bounds.insetBy(dx: 8, dy: 0), cornerWidth: 9, cornerHeight: 9, transform: nil)
        card.addSubview(ghost)
        view.isLifted = true
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        drag = (row, ghost, grip, rows, link)
    }

    /// At every picture the screen shows.
    @objc private func tick(_ link: CADisplayLink) { followPointer(after: link.targetTimestamp - link.timestamp) }

    /// The copy follows the pointer, the others make room, and near the ends the list scrolls.
    func followPointer(after seconds: TimeInterval) {
        guard let drag, let point = pointer(in: card) else { return }
        // The button can come up without a word when the row it went down on has scrolled out of sight.
        guard Pointer.isDown() else { return drop() }
        let height = drag.ghost.frame.height, view = scroll.frame
        drag.ghost.frame.origin.y = min(max(point.y - drag.grip, view.minY), view.maxY - height)

        let zone: CGFloat = 44
        let depth = max(0, view.minY + zone - point.y) - max(0, point.y - (view.maxY - zone))
        if depth != 0 {
            // Gently at first: the last row he can see lies in this zone already when he takes it.
            let clip = scroll.contentView, pace = min(max(depth / zone, -1), 1), speed = pace * abs(pace) * 700
            var bounds = clip.bounds
            bounds.origin.y += speed * seconds
            clip.scroll(to: clip.constrainBoundsRect(bounds).origin)
            scroll.reflectScrolledClipView(clip)
        }

        // The others make room as soon as its middle passes the line between two rows.
        let middle = table.convert(CGPoint(x: 0, y: drag.ghost.frame.midY), from: card).y
        let to = min(max(Int(middle / (table.rowHeight + table.intercellSpacing.height)), 0), rows.count - 1)
        guard to != drag.row else { return }
        rows = moving(rows, from: drag.row, to: to)
        self.drag?.row = to
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.isStill ? 0 : 0.2
            table.moveRow(at: drag.row, to: to)
        }
    }

    fileprivate func drop() {
        guard let drag else { return }
        endDrag()
        let places = rows.map(\.place)
        if places != drag.before.map(\.place) { arranged?(places) }
        markPointed()
        stirred?()
    }

    /// Everything as it was before he took the tab. False when there was none in his hand.
    @discardableResult func putBack() -> Bool {
        guard let drag else { return false }
        let home = drag.before.firstIndex { $0.place == rows[drag.row].place } ?? 0
        rows = drag.before
        self.drag?.row = home
        table.reloadData()
        table.layoutSubtreeIfNeeded()
        endDrag()
        return true
    }

    private func endDrag() {
        guard let drag else { return }
        drag.link.invalidate()
        self.drag = nil
        let place = card.convert(table.frameOfCell(atColumn: 0, row: drag.row), from: table).origin
        NSAnimationContext.runAnimationGroup({
            $0.duration = Self.isStill || isLeaving ? 0 : 0.15
            drag.ghost.animator().setFrameOrigin(place)
        }, completionHandler: { [weak self] in
            drag.ghost.removeFromSuperview()
            if self?.drag == nil { self?.eachRow { row, _ in row.isLifted = false } }
        })
    }
}

/// One tab: its site's icon, or a coloured letter, and the title; an x while the pointer is on it; a sign while it has sound. It takes its clicks itself: Safari stays the
/// active app, so the click must count the first time, and macOS asks the very view under the pointer whether it does.
final class TabRow: NSView {
    enum Light: Equatable {
        case none
        /// Lit by the keys, wherever the pointer is.
        case row
        /// The pointer is on it: on the tab, on its x, on its speaker. The only tab of a window has no x.
        case rowAndClose, only, close, speaker(hasClose: Bool)
        case inHand
    }
    /// What a click on it means.
    enum Part { case tab, close, speaker }

    fileprivate weak var list: TabList?
    var light = Light.none {
        didSet {
            guard light != oldValue else { return }
            needsDisplay = true
            needsLayout = true
            dressSign()
        }
    }
    /// A copy of it is in his hand: nothing is drawn here.
    var isLifted = false { didSet { alphaValue = isLifted ? 0 : 1 } }

    private let badge = NSTextField(labelWithString: "")
    private let title = NSTextField(labelWithString: "")
    let sign = SoundSign()
    private var icon: NSImage?
    private var tint = NSColor.gray
    private var shown: TabList.Row?

    override init(frame: NSRect) {
        super.init(frame: frame)
        badge.font = .systemFont(ofSize: 11, weight: .bold)
        badge.textColor = .white
        badge.alignment = .center
        title.lineBreakMode = .byTruncatingTail
        title.maximumNumberOfLines = 1
        addSubview(badge)
        addSubview(title)
        addSubview(sign)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { nil }

    func fill(_ row: TabList.Row) {
        guard row != shown else { return }
        shown = row
        let text = row.name.title.isEmpty ? "Untitled" : row.name.title
        let mark = Badge(title: text, site: row.name.site)
        icon = Icons.of(row.name.site)
        badge.isHidden = icon != nil
        badge.stringValue = mark.letter
        tint = NSColor(calibratedHue: CGFloat(mark.colour) / 360, saturation: 0.55, brightness: 0.68, alpha: 1)
        title.stringValue = text
        title.font = .systemFont(ofSize: 13, weight: row.isCurrent ? .semibold : .regular)
        toolTip = text
        setAccessibilityLabel(text)
        setAccessibilityValue(row.sound == .none ? nil : row.sound == .muted ? "Muted" : "Playing sound")
        needsDisplay = true
        needsLayout = true
        dressSign()
    }

    private func dressSign() {
        guard let shown, shown.sound != .none else { return sign.look = nil }
        let isPointed: Bool, isOnSpeaker: Bool
        switch light {
        case .rowAndClose, .only, .close: (isPointed, isOnSpeaker) = (true, false)
        case .speaker: (isPointed, isOnSpeaker) = (true, true)
        case .none, .row, .inHand: (isPointed, isOnSpeaker) = (false, false)
        }
        // Without an icon: the colour of its letter.
        let tone = Icons.tone(of: shown.name.site) ?? Tone(hue: Double(tint.hueComponent), saturation: 0.55)
        sign.look = SoundSign.Look(sound: shown.sound, tone: tone, isPointed: isPointed, isOnSpeaker: isOnSpeaker)
    }

    /// Where the x is, and a little around it, in a row that fills `row`.
    static func closeArea(_ row: CGRect) -> CGRect { CGRect(x: row.maxX - 38, y: row.minY + 6, width: 25, height: row.height - 12) }

    static func part(at point: CGPoint, in row: CGRect, sound: TabSound) -> Part {
        closeArea(row).contains(point) ? .close : sound != .none && SoundSign.area(row).contains(point) ? .speaker : .tab
    }

    private var hasClose: Bool { light == .rowAndClose || light == .close || light == .speaker(hasClose: true) }

    /// The x and the speaker count only where he can see them.
    private func part(at point: CGPoint) -> Part {
        switch Self.part(at: point, in: bounds, sound: shown?.sound ?? .none) {
        case .close where hasClose: .close
        case .speaker where sign.showsSpeaker: .speaker
        default: .tab
        }
    }

    override func layout() {
        super.layout()
        badge.frame = CGRect(x: 18, y: (bounds.height - 15) / 2, width: 20, height: 15)
        let left = 47 + (sign.look == nil ? 0 : SoundSign.shift)
        title.frame = CGRect(x: left, y: (bounds.height - 17) / 2, width: max(0, bounds.width - left - (hasClose ? 42 : 18)), height: 17)
        sign.frame = CGRect(x: 0, y: 0, width: min(bounds.width, 72), height: bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let isCurrent = shown?.isCurrent == true, plate = NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 0), xRadius: 9, yRadius: 9)
        if light == .inHand {
            // Solid, so that the rows it passes over don't show through.
            NSColor.windowBackgroundColor.setFill()
            plate.fill()
        }
        let strength = light == .inHand ? 0.16 : (isCurrent ? 0.16 : 0) + (light == .none ? 0 : isCurrent ? 0.05 : 0.09)
        if strength > 0 {
            NSColor.labelColor.withAlphaComponent(strength).setFill()
            plate.fill()
        }
        let place = CGRect(x: 18, y: (bounds.height - 20) / 2, width: 20, height: 20)
        if let icon {
            Icons.draw(icon, in: place)
        } else {
            tint.setFill()
            NSBezierPath(roundedRect: place, xRadius: 5, yRadius: 5).fill()
        }
        guard hasClose else { return }
        let area = Self.closeArea(bounds), middle = CGPoint(x: area.midX, y: area.midY)
        if light == .close {
            NSColor.labelColor.withAlphaComponent(0.14).setFill()
            NSBezierPath(ovalIn: CGRect(x: middle.x - 10, y: middle.y - 10, width: 20, height: 20)).fill()
        }
        let cross = NSBezierPath()
        cross.lineWidth = 1.5
        cross.lineCapStyle = .round
        for side in [CGFloat(-1), 1] {
            cross.move(to: CGPoint(x: middle.x - 3.5, y: middle.y - 3.5 * side))
            cross.line(to: CGPoint(x: middle.x + 3.5, y: middle.y + 3.5 * side))
        }
        (light == .close ? NSColor.labelColor : .secondaryLabelColor).setStroke()
        cross.stroke()
    }

    // MARK: - Clicks

    private var press: (at: CGPoint, row: TabList.Row, part: Part)?
    private var isDragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// The letter and the title let the pointer through to the row.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        press = shown.map { (point, $0, part(at: point)) }
        isDragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press, press.part != .close, !isDragged else { return }
        let point = convert(event.locationInWindow, from: nil)
        // A few points of slip still count as a click.
        guard hypot(point.x - press.at.x, point.y - press.at.y) > 9 else { return }
        isDragged = true
        list?.lift(self, at: press.at)
    }

    override func mouseUp(with event: NSEvent) {
        defer { press = nil }
        guard !isDragged else { return list?.drop() ?? () }
        let point = convert(event.locationInWindow, from: nil)
        guard let press, bounds.contains(point) else { return }
        // Pressed on the x or the speaker and let go beside it, or the other way round: he changed his mind.
        if press.part == part(at: point) { list?.click(self, pressed: press.row, part: press.part) }
    }

    /// The middle button closes, wherever on the row.
    override func otherMouseDown(with event: NSEvent) { press = shown.map { (.zero, $0, .close) } }
    override func otherMouseUp(with event: NSEvent) {
        defer { press = nil }
        guard let press, event.buttonNumber == 2, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        list?.click(self, pressed: press.row, part: .close)
    }
}
