import AppKit

/// The panel that slides over the page. It never takes the keyboard from Safari.
final class Panel: NSPanel {
    let list = TabList()
    /// James let go of the edge at this width; nil: he double-clicked it, back to the panel's own.
    var pulled: ((CGFloat?) -> Void)?
    private(set) var isPulled = false

    private let stage = NSView()
    private let edge = PanelEdge()
    private var layout: Layout?
    private static let shadow: CGFloat = 24
    private static let slide = "sublayerTransform.translation.x"

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        allowsToolTipsWhenApplicationIsInactive = true
        animationBehavior = .none
        stage.wantsLayer = true
        contentView = stage
        stage.addSubview(list)
        stage.addSubview(edge)
        edge.pull = { [weak self] in self?.pull($0) }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// A menu is open, or James has a tab or the edge in his hand: the panel stays, and nothing changes under him.
    var isHeld: Bool { isPulled || list.isHeld }

    /// The window starts at the edge the panel slides out from and is a little larger, to hold its shadow.
    func place(_ layout: Layout) {
        endPull()
        self.layout = layout
        let left = layout.strip.minX + 2
        let frame = CGRect(x: left, y: layout.panel.minY - Layout.gap, width: layout.panel.maxX - left + Self.shadow,
                           height: layout.panel.height + Layout.gap * 2)
        setFrame(frame, display: true)
        list.frame = CGRect(x: layout.panel.minX - left, y: Layout.gap, width: layout.panel.width, height: layout.panel.height)
        placeEdge()
    }

    private func placeEdge() {
        edge.frame = CGRect(x: list.frame.maxX - 5, y: list.frame.minY + 14, width: 10, height: max(0, list.frame.height - 28))
    }

    /// The window grows once, to its widest, and only the card follows the hand: moving a window at every step is slow.
    private func pull(_ step: PanelEdge.Step) {
        guard !list.isLeaving, let most = layout?.most else { return }
        switch step {
        case .to(let right):
            if !isPulled {
                isPulled = true
                setFrame(CGRect(x: frame.minX, y: frame.minY, width: list.frame.minX + most + Self.shadow, height: frame.height), display: true)
            }
            list.frame.size.width = min(max(right - list.frame.minX, Layout.widths.lowerBound), most).rounded()
            placeEdge()
        case .done where isPulled:
            isPulled = false
            pulled?(list.frame.width)
        case .done: break
        case .reset: pulled?(nil)
        }
    }

    private func endPull() {
        isPulled = false
        edge.letGo()
    }

    /// Esc with something in his hand: the edge, a tab or the slider goes back to where it was; else the gear's page goes. False when there was nothing of it.
    func putBack() -> Bool {
        guard isPulled, let layout else { return list.putBack() || list.page.bar.letGo() || list.bring(page: false) }
        place(layout)
        return true
    }

    func come() {
        let hidden = isVisible ? nil : -frame.width
        if let hidden {
            set(hidden)
            orderFrontRegardless()
        }
        list.isLeaving = false  // now that it is on the screen: the signs begin to move
        move(from: hidden, to: 0, seconds: 0.26, curve: CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1))
    }

    func leave() {
        endPull()
        list.isLeaving = true
        move(from: nil, to: -frame.width, seconds: 0.18, curve: CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)) { [weak self] in
            self?.hide()
        }
    }

    private func hide() {
        orderOut(nil)
        list.bring(page: false)
    }

    func vanish() {
        endPull()
        list.isLeaving = true
        turn += 1
        stage.layer?.removeAllAnimations()
        hide()
    }

    /// Counts the slides, so an interrupted "leave" can't hide a panel that is already coming back.
    private var turn = 0

    private func set(_ x: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.layer?.removeAnimation(forKey: "slide")
        stage.layer?.setValue(x, forKeyPath: Self.slide)
        CATransaction.commit()
    }

    /// The graphics chip does the moving, so it stays smooth whatever the app is doing. `from` nil: from wherever the
    /// panel is right now, so turning back halfway doesn't jump. With macOS's Reduce Motion on, nothing slides.
    private func move(from: CGFloat?, to: CGFloat, seconds: Double, curve: CAMediaTimingFunction, done: (() -> Void)? = nil) {
        guard let layer = stage.layer else { return }
        turn += 1
        let mine = turn
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            set(to)
            done?()
            return
        }
        let animation = CABasicAnimation(keyPath: Self.slide)
        animation.fromValue = from ?? (layer.presentation() ?? layer).value(forKeyPath: Self.slide)
        animation.toValue = to
        animation.duration = seconds
        animation.timingFunction = curve
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            if self?.turn == mine { done?() }
        }
        layer.setValue(to, forKeyPath: Self.slide)
        layer.add(animation, forKey: "slide")
        CATransaction.commit()
    }
}

/// The panel's right edge. Pull it: wider or narrower. Double-click: back to the panel's own width.
final class PanelEdge: NSView {
    enum Step {
        /// Where the panel's right side belongs, in the window.
        case to(CGFloat)
        case done, reset
    }

    var pull: ((Step) -> Void)?
    /// From the pointer to the edge, where he took hold of it; nil when he hasn't.
    private var grip: CGFloat?
    private var isMoving = false
    private let bar = NSView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 1.5
        bar.alphaValue = 0
        addSubview(bar)
        toolTip = "Pull to make it wider. Double-click to put it back."
        setAccessibilityRole(.splitter)
        setAccessibilityLabel("Width of the panel")
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        bar.layer?.backgroundColor = NSColor.secondaryLabelColor.cgColor
        let height = min(56, bounds.height)
        bar.frame = CGRect(x: bounds.midX - 1.5, y: bounds.midY - height / 2, width: 3, height: height)
    }

    /// The bar says "you can pull here", since macOS may not show the double arrow for an app that is not in front. It waits a
    /// moment, so that it doesn't flash each time the pointer leaves the panel this way.
    private var isPointed = false {
        didSet {
            guard isPointed != oldValue else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (isPointed ? 0.1 : 0)) { [weak self] in
                guard let self else { return }
                let isLit = self.isPointed || self.grip != nil
                NSAnimationContext.runAnimationGroup { $0.duration = 0.15; self.bar.animator().alphaValue = isLit ? 1 : 0 }
            }
            (isPointed ? NSCursor.frameResize(position: .right, directions: .all) : .arrow).set()
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// The bar lets the pointer through: only this view takes the first click.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseEntered(with event: NSEvent) { isPointed = true }
    override func mouseExited(with event: NSEvent) { if grip == nil { isPointed = false } }

    /// Out of his hand, whatever the button does.
    func letGo() {
        guard grip != nil else { return }
        grip = nil
        isMoving = false
        isPointed = false
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { return pull?(.reset) ?? () }
        grip = frame.midX - event.locationInWindow.x
    }

    override func mouseDragged(with event: NSEvent) {
        guard let grip else { return }
        let right = event.locationInWindow.x + grip
        // A click that trembles is no pull.
        if isMoving || abs(right - frame.midX) > 2 { isMoving = true; pull?(.to(right)) }
    }

    override func mouseUp(with event: NSEvent) {
        grip = nil
        isMoving = false
        pull?(.done)
        isPointed = bounds.contains(convert(event.locationInWindow, from: nil))
    }
}
