import AppKit

/// What the gear brings up: a drawer at the foot of the panel. The tabs stay above it, so he sees on them at once what a choice does.
final class SettingsPage: NSView {
    /// He let go of the slider here, 0 to 1.
    var loudened: ((Double) -> Void)?
    var placed: ((SoundSign.Place) -> Void)?
    var wantsSwitch: (() -> Void)?
    /// The slider left his hand: the pointer may be anywhere.
    var stirred: (() -> Void)?
    /// While the panel slides away, a click is meant for the page behind it.
    var isLeaving = false {
        didSet {
            guard isLeaving else { return }
            bar.letGo()
            (rows + [switchOn]).forEach { $0.isPointed = false }
        }
    }

    /// Safari has the sound signs switched off: a line says so, and leads there.
    var isOff = false { didSet { switchOn.isHidden = !isOff } }
    /// Only while it is out.
    var isMoving = false { didSet { rows.forEach { $0.sign.isMoving = isMoving } } }
    var height: CGFloat { isOff ? 196 : 164 }

    let bar = LoudnessBar()
    let rows = [PlaceRow(.onTheIcon, "On the icon"), PlaceRow(.beforeTheTitle, "Before the title")]
    let switchOn = SwitchOnRow()
    private let line = NSBox()
    private let words = ["Click sounds", "Speaker on playing tabs"].map { NSTextField(labelWithString: $0) }

    init() {
        super.init(frame: .zero)
        line.boxType = .separator
        for word in words {
            word.font = .systemFont(ofSize: 11, weight: .semibold)
            word.textColor = .secondaryLabelColor
            word.lineBreakMode = .byTruncatingTail
        }
        switchOn.isHidden = true
        switchOn.clicked = { [weak self] in if self?.isLeaving == false { self?.wantsSwitch?() } }
        bar.done = { [weak self] in
            self?.loudened?($0)
            self?.stirred?()
        }
        for row in rows {
            row.clicked = { [weak self] in
                guard let self, !self.isLeaving else { return }
                self.fill(place: $0)
                self.placed?($0)
            }
        }
        ([line, bar, switchOn] + words + rows).forEach(addSubview)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { isLeaving ? nil : super.hitTest(point) }

    func fill(loudness: Double) { bar.level = loudness }
    func fill(place: SoundSign.Place) { rows.forEach { $0.isChosen = $0.place == place } }

    override func layout() {
        super.layout()
        let width = bounds.width
        line.frame = CGRect(x: 18, y: 0, width: max(0, width - 36), height: 1)
        words[0].frame = CGRect(x: 16, y: 13, width: max(0, width - 32), height: 15)
        bar.frame = CGRect(x: 18, y: 31, width: max(0, width - 36), height: 26)
        words[1].frame = CGRect(x: 16, y: 66, width: max(0, width - 32), height: 15)
        for (n, row) in rows.enumerated() { row.frame = CGRect(x: 0, y: 85 + CGFloat(n) * 38, width: width, height: 36) }
        switchOn.frame = CGRect(x: 8, y: 164, width: max(0, width - 16), height: 28)
    }
}

/// A slider in Apple's manner. Apple's own is grey in an app that is never in front, and does not take the first click.
final class LoudnessBar: NSView {
    var level = 0.0 { didSet { needsDisplay = true; setAccessibilityValue(Int((level * 100).rounded())) } }
    var done: ((Double) -> Void)?
    /// Where it stood when he took it; nil when it isn't in his hand. The panel doesn't ask: a held button keeps it out anyway, and `isHeld` there would name
    /// keys to macOS that SAFETY.md allows only for a tab and the edge.
    private var before: Double?
    var isHeld: Bool { before != nil }

    private static let knob = CGSize(width: 22, height: 14)
    /// Between the two small speakers.
    private var track: CGRect { CGRect(x: 26, y: bounds.midY - 2, width: max(1, bounds.width - 54), height: 4) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityRole(.slider)
        setAccessibilityLabel("Volume of the click sounds")
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        before = level
        follow(event)
    }
    override func mouseDragged(with event: NSEvent) { follow(event) }
    override func mouseUp(with event: NSEvent) {
        guard isHeld else { return }
        follow(event)
        before = nil
        done?(level)
    }

    /// Out of his hand, and back to where it stood, whatever the button does. False when it wasn't in his hand.
    @discardableResult func letGo() -> Bool {
        guard let before else { return false }
        level = before
        self.before = nil
        return true
    }

    /// The middle of the knob goes to the pointer. Close to the left end it is silent.
    private func follow(_ event: NSEvent) {
        let reach = track.width - Self.knob.width
        guard isHeld, reach > 0 else { return }
        let part = (convert(event.locationInWindow, from: nil).x - track.minX - Self.knob.width / 2) / reach
        level = part < 0.03 ? 0 : min((part * 100).rounded() / 100, 1)
    }

    override func draw(_ dirtyRect: NSRect) {
        speaker(level == 0 ? "speaker.slash.fill" : "speaker.fill", at: 8)
        speaker("speaker.wave.3.fill", at: bounds.width - 10)
        let knob = CGRect(origin: CGPoint(x: track.minX + (track.width - Self.knob.width) * level, y: bounds.midY - Self.knob.height / 2), size: Self.knob)
        NSColor.labelColor.withAlphaComponent(0.16).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: CGRect(x: track.minX, y: track.minY, width: knob.midX - track.minX, height: 4), xRadius: 2, yRadius: 2).fill()
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 2.5
        shadow.shadowOffset = CGSize(width: 0, height: -0.5)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: knob, xRadius: 7, yRadius: 7).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func speaker(_ name: String, at middle: CGFloat) { Symbol.draw(name, size: 11, colour: .secondaryLabelColor, at: CGPoint(x: middle, y: bounds.midY)) }
}

/// One place for the speaker, and its own picture: a pretend tab that plays.
final class PlaceRow: GridCell {
    let place: SoundSign.Place
    let sign: SoundSign
    var clicked: ((SoundSign.Place) -> Void)?
    var isChosen = false { didSet { needsDisplay = true; setAccessibilityValue(isChosen ? 1 : 0) } }
    private let title: NSTextField
    private static let tone = Tone(hue: 0.94, saturation: 0.75)

    init(_ place: SoundSign.Place, _ name: String) {
        self.place = place
        sign = SoundSign(always: place)
        title = NSTextField(labelWithString: name)
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: 13)
        title.lineBreakMode = .byTruncatingTail
        addSubview(title)
        addSubview(sign)
        sign.isMoving = false
        sign.look = SoundSign.Look(sound: .playing, tone: Self.tone, isPointed: true)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(name)
    }

    required init?(coder: NSCoder) { nil }

    /// The title lets the pointer through to the row.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func layout() {
        super.layout()
        let left: CGFloat = place == .onTheIcon ? 47 : 70
        title.frame = CGRect(x: left, y: (bounds.height - 17) / 2, width: max(0, bounds.width - left - 36), height: 17)
        sign.frame = CGRect(x: 0, y: 0, width: min(bounds.width, 72), height: bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let strength = (isChosen ? 0.16 : 0) + (isPointed ? isChosen ? 0.05 : 0.09 : 0)
        NSColor.labelColor.withAlphaComponent(strength).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 0), xRadius: 9, yRadius: 9).fill()
        if place == .beforeTheTitle {
            let tile = CGRect(x: 18, y: (bounds.height - 20) / 2, width: 20, height: 20), colour = Self.tone.colour(.behindWhite)
            NSColor(srgbRed: colour[0], green: colour[1], blue: colour[2], alpha: 1).setFill()
            NSBezierPath(roundedRect: tile, xRadius: 5, yRadius: 5).fill()
            Symbol.draw("music.note", size: 11, colour: .white, at: CGPoint(x: tile.midX, y: tile.midY))
        }
        if isChosen { Symbol.draw("checkmark", size: 11, colour: .labelColor, at: CGPoint(x: bounds.width - 26, y: bounds.midY)) }
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { clicked?(place) }
    }
}

/// Leads to the switch in Safari's settings. Only there while it is off.
final class SwitchOnRow: GridCell {
    var clicked: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        toolTip = "Switch on the sound signs in Safari…"
        setAccessibilityLabel("Switch on the sound signs in Safari…")
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let text = NSAttributedString(string: "Switch on in Safari…", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.controlAccentColor])
        text.draw(at: CGPoint(x: 10, y: (bounds.height - text.size().height) / 2))
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { clicked?() }
    }
}

/// One of Apple's own small pictures, its middle at a point.
enum Symbol {
    static func draw(_ name: String, size: CGFloat, colour: NSColor, at middle: CGPoint) {
        let look = NSImage.SymbolConfiguration(pointSize: size, weight: size > 12 ? .regular : .semibold).applying(.init(paletteColors: [colour]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
        image.draw(in: CGRect(x: middle.x - image.size.width / 2, y: middle.y - image.size.height / 2, width: image.size.width, height: image.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
