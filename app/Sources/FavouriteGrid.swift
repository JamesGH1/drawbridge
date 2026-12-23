import AppKit

/// James's favourites as small cells, as many to a row as fit, and a + at the end. Click: open. Right-click: remove.
/// Drag: change the order. +: add the page he is on.
final class FavouriteGrid: NSView {
    var picked: ((Favourite) -> Void)?
    var wantsPage: (() -> Void)?
    /// The grid needs another height.
    var resized: (() -> Void)?
    /// A menu opened or closed, or a drag ended: the pointer may be anywhere.
    var stirred: (() -> Void)?

    var isLeaving = false { didSet { cells.forEach { $0.isPointed = false }; plus.isPointed = false } }
    /// While his menu is open the panel stays.
    private(set) var isHeld = false

    private static let cell: CGFloat = 26
    /// Beside the grid, so that its first icon stands over the tabs' icons; and above and below it.
    private static let side: CGFloat = 13
    private static let edge: CGFloat = 9
    private var list = Favourite.saved()
    private var cells: [FavouriteCell] = []
    private let plus = PlusCell()
    private let line = NSBox()
    private var dragged: (cell: FavouriteCell, grip: CGPoint)?

    init() {
        super.init(frame: .zero)
        line.boxType = .separator
        addSubview(line)
        plus.clicked = { [weak self] in
            guard let self, !self.isLeaving else { return }
            self.wantsPage?()
        }
        addSubview(plus)
        fill()
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    // MARK: - Changing the list

    /// nil: the page he is on can't be a favourite (the Start Page, or not https).
    func add(_ page: Favourite?) {
        guard let page else { return plus.refuse() }
        if let place = list.firstIndex(where: { $0.address == page.address }) { return cells[place].blink() }
        change(to: list + [page])
        cells.last?.blink()
    }

    private func change(to new: [Favourite]) {
        list = new
        Favourite.save(new)
        fill()
        resized?()
    }

    private func fill() {
        cells.forEach { $0.removeFromSuperview() }
        cells = list.map(FavouriteCell.init)
        for cell in cells {
            cell.owner = self
            addSubview(cell)
        }
        needsLayout = true
    }

    fileprivate func click(_ cell: FavouriteCell) {
        if !isLeaving { picked?(cell.favourite) }
    }

    fileprivate func menu(_ cell: FavouriteCell, _ event: NSEvent) {
        guard !isLeaving else { return }
        let menu = NSMenu()
        let title = NSMenuItem(title: String(cell.favourite.name.prefix(60)), action: nil, keyEquivalent: "")
        let remove = NSMenuItem(title: "Remove from Favourites", action: #selector(removeChosen(_:)), keyEquivalent: "")
        let site = NSMenuItem(title: SiteName.of(cell.favourite.address), action: nil, keyEquivalent: "")
        remove.target = self
        remove.representedObject = cell
        menu.items = [title, site, .separator(), remove]
        isHeld = true
        stirred?()
        NSMenu.popUpContextMenu(menu, with: event, for: cell)
        isHeld = false
        cell.isPointed = false
        stirred?()
    }

    @objc private func removeChosen(_ item: NSMenuItem) {
        guard let cell = item.representedObject as? FavouriteCell, let place = cells.firstIndex(where: { $0 === cell }) else { return }
        change(to: list.enumerated().filter { $0.offset != place }.map(\.element))
    }

    // MARK: - Dragging

    fileprivate func drag(_ cell: FavouriteCell, _ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if dragged == nil {
            dragged = (cell, CGPoint(x: point.x - cell.frame.minX, y: point.y - cell.frame.minY))
            cell.layer?.zPosition = 1  // above the others
        }
        guard let grip = dragged?.grip else { return }
        cell.frame.origin = CGPoint(x: point.x - grip.x, y: point.y - grip.y)
        guard let from = cells.firstIndex(where: { $0 === cell }), let to = place(at: CGPoint(x: cell.frame.midX, y: cell.frame.midY)), to != from else { return }
        cells = moving(cells, from: from, to: to)
        list = moving(list, from: from, to: to)
        Favourite.save(list)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            for (n, other) in cells.enumerated() where other !== cell { other.animator().frame = frame(of: n) }
        }
    }

    /// True when a drag ended here, so that letting go is not taken for a click.
    fileprivate func drop(_ cell: FavouriteCell) -> Bool {
        guard dragged != nil else { return false }
        dragged = nil
        cell.layer?.zPosition = 0
        needsLayout = true
        cell.isPointed = false
        stirred?()
        return true
    }

    // MARK: - Places

    private func columns(_ width: CGFloat) -> Int { max(1, Int((width - Self.side * 2) / Self.cell)) }

    func height(width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        let rows = (list.count + 1 + columns(width) - 1) / columns(width)
        return CGFloat(rows) * Self.cell + Self.edge * 2
    }

    private func frame(of n: Int) -> CGRect {
        let columns = columns(bounds.width)
        // The cells share the width evenly, so the grid lines up with the tabs below on both sides.
        let step = (bounds.width - Self.side * 2) / CGFloat(columns)
        return CGRect(x: Self.side + CGFloat(n % columns) * step + (step - Self.cell) / 2,
                      y: Self.edge + CGFloat(n / columns) * Self.cell, width: Self.cell, height: Self.cell)
    }

    /// Dropping on the + means the end of the list.
    private func place(at point: CGPoint) -> Int? {
        plus.frame.contains(point) ? cells.count - 1 : cells.indices.first { frame(of: $0).contains(point) }
    }

    /// A drag whose end never came (Safari's window closed under it).
    fileprivate func forgetDrag() {
        guard let cell = dragged?.cell else { return }
        cell.layer?.zPosition = 0
        dragged = nil
        needsLayout = true
    }

    override func layout() {
        super.layout()
        for (n, cell) in cells.enumerated() where cell !== dragged?.cell { cell.frame = frame(of: n) }
        plus.frame = frame(of: cells.count)
        line.frame = CGRect(x: 18, y: bounds.height - 1, width: max(0, bounds.width - 36), height: 1)
    }
}

/// What the favourites and the + have in common: they light up under the pointer, and take their clicks at once.
class GridCell: NSView {
    var isPointed = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityRole(.button)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard isPointed else { return }
        NSColor.labelColor.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
    }

    /// "Here it is": lit for a moment.
    func blink() {
        isPointed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.isPointed = false }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseEntered(with event: NSEvent) { isPointed = true }
    override func mouseExited(with event: NSEvent) { isPointed = false }
}

final class FavouriteCell: GridCell {
    let favourite: Favourite
    fileprivate weak var owner: FavouriteGrid?
    private let icon: NSImage?
    private let badge: Badge
    private var pressedAt = CGPoint.zero

    init(_ favourite: Favourite) {
        self.favourite = favourite
        let site = SiteName.of(favourite.address)
        icon = Icons.of(site)
        badge = Badge(title: favourite.name, site: site)
        super.init(frame: .zero)
        toolTip = favourite.label
        setAccessibilityLabel(favourite.name)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let place = bounds.insetBy(dx: 4.5, dy: 4.5)
        if let icon { return Icons.draw(icon, in: place) }
        NSColor(calibratedHue: CGFloat(badge.colour) / 360, saturation: 0.55, brightness: 0.68, alpha: 1).setFill()
        NSBezierPath(roundedRect: place, xRadius: 4, yRadius: 4).fill()
        let letter = NSAttributedString(string: badge.letter, attributes: [.font: NSFont.systemFont(ofSize: 10, weight: .bold), .foregroundColor: NSColor.white])
        let size = letter.size()
        letter.draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }

    override func mouseDown(with event: NSEvent) {
        isDragged = false
        owner?.forgetDrag()
        // Ctrl-click is the Mac's other right-click.
        isMenuClick = event.modifierFlags.contains(.control)
        if isMenuClick { owner?.menu(self, event) }
        pressedAt = event.locationInWindow
    }
    private var isMenuClick = false
    override func mouseDragged(with event: NSEvent) {
        let now = event.locationInWindow
        guard !isMenuClick else { return }
        // A few points of slip still count as a click.
        if hypot(now.x - pressedAt.x, now.y - pressedAt.y) > 9 || isDragged { isDragged = true; owner?.drag(self, event) }
    }
    private var isDragged = false
    override func mouseUp(with event: NSEvent) {
        isDragged = false
        if owner?.drop(self) == true { return }
        // Only the first click of a double one: right after +, the second would open what was just added.
        if !isMenuClick, event.clickCount == 1, bounds.contains(convert(event.locationInWindow, from: nil)) { owner?.click(self) }
    }
    override func rightMouseDown(with event: NSEvent) { owner?.menu(self, event) }
}

final class PlusCell: GridCell {
    var clicked: (() -> Void)?
    private var isRefusing = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        toolTip = "Add this page to Favourites"
        setAccessibilityLabel("Add this page to Favourites")
    }

    required init?(coder: NSCoder) { nil }

    /// Red for a moment: this page can't be a favourite.
    func refuse() {
        isRefusing = true
        needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            self?.isRefusing = false
            self?.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        (isRefusing ? NSColor.systemRed : isPointed ? .labelColor : .secondaryLabelColor).setStroke()
        let sign = NSBezierPath()
        sign.lineWidth = 1.5
        sign.lineCapStyle = .round
        sign.move(to: CGPoint(x: bounds.midX - 5, y: bounds.midY))
        sign.line(to: CGPoint(x: bounds.midX + 5, y: bounds.midY))
        sign.move(to: CGPoint(x: bounds.midX, y: bounds.midY - 5))
        sign.line(to: CGPoint(x: bounds.midX, y: bounds.midY + 5))
        sign.stroke()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { clicked?() }
    }
}

/// Apple's own gear, at the panel's lower left. It brings up the settings and puts them away.
final class GearCell: GridCell {
    var clicked: (() -> Void)?
    var isOpen = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        toolTip = "Settings"
        setAccessibilityLabel("Settings")
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        Symbol.draw(isOpen ? "gearshape.fill" : "gearshape", size: 14, colour: isPointed || isOpen ? .labelColor : .secondaryLabelColor, at: CGPoint(x: bounds.midX, y: bounds.midY))
    }

    override func mouseUp(with event: NSEvent) {
        // Only the first click of a double one, or it would go as it came.
        if event.clickCount < 2, bounds.contains(convert(event.locationInWindow, from: nil)) { clicked?() }
    }
}
