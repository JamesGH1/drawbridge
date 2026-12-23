import AppKit

/// What a tab with sound wears: a small meter at the row's edge, and a speaker in the site's own colour, which mutes the tab. Muted, the meter lies
/// flat and the speaker is grey and crossed out. The graphics chip does the moving, and only while the panel is out. How loud a tab really is, nobody
/// tells the app: the meter only says that it plays.
final class SoundSign: NSView {
    /// Where the speaker is. On the icon: pointing at the tab turns its icon into the speaker, and no title loses any room. James chose that one
    /// (2026-12-23) and wanted the other kept: always there, before the title.
    enum Place { case onTheIcon, beforeTheTitle }
    static var place = Place.onTheIcon
    /// The gear's page shows each place by itself, whichever he has chosen.
    private let always: Place?
    private var isTile: Bool { (always ?? Self.place) == .onTheIcon }

    struct Look: Equatable {
        var sound: TabSound
        var tone: Tone
        /// The pointer is on this tab; on its speaker.
        var isPointed = false, isOnSpeaker = false
    }

    /// nil: a quiet tab.
    var look: Look? {
        didSet {
            guard look != oldValue else { return }
            isHidden = look == nil
            // A row that stands for another tab now does not melt from one into the other.
            dress(slowly: look?.tone == oldValue?.tone)
        }
    }
    /// On the icon it shows only while he points at the tab, or when the tab is muted.
    var showsSpeaker: Bool { look.map { !isTile || $0.isPointed || $0.sound == .muted } ?? false }
    /// Off while the panel is away, and with macOS's Reduce Motion on.
    var isMoving = true { didSet { if isMoving != oldValue { move() } } }

    /// The speaker's place in a row that fills `row`: the hand gets more than the eye.
    static func area(_ row: CGRect) -> CGRect { area(row, isTile: place == .onTheIcon) }
    private static func area(_ row: CGRect, isTile: Bool) -> CGRect {
        CGRect(x: row.minX + (isTile ? 14 : 41), y: row.minY, width: 28, height: row.height)
    }
    /// How far the title moves over.
    static var shift: CGFloat { place == .onTheIcon ? 0 : 23 }

    private let meter = CALayer(), tile = CALayer(), speaker = CALayer()
    private let body = CAShapeLayer(), waves = [CAShapeLayer(), CAShapeLayer()], slash = CAShapeLayer()

    init(always: Place? = nil) {
        self.always = always
        super.init(frame: .zero)
        wantsLayer = true
        isHidden = true
        meter.cornerRadius = 1.5
        tile.cornerRadius = 5
        // Drawn on a field of 16 by 16.
        speaker.bounds = CGRect(x: 0, y: 0, width: 16, height: 16)
        let box = CGMutablePath()
        box.addLines(between: [CGPoint(x: 2, y: 6.2), CGPoint(x: 4, y: 6.2), CGPoint(x: 7, y: 3.6), CGPoint(x: 7, y: 12.4), CGPoint(x: 4, y: 9.8), CGPoint(x: 2, y: 9.8)])
        box.closeSubpath()
        body.path = box
        for (wave, radius) in zip(waves, [2.9, 5.7]) {
            let arc = CGMutablePath()
            arc.addArc(center: CGPoint(x: 7.4, y: 8), radius: radius, startAngle: -0.72, endAngle: 0.72, clockwise: false)
            wave.path = arc
        }
        let line = CGMutablePath()
        line.addLines(between: [CGPoint(x: 2.6, y: 13.4), CGPoint(x: 13.4, y: 2.6)])
        slash.path = line
        for shape in [body] + waves + [slash] {
            shape.frame = speaker.bounds
            shape.fillColor = nil
            shape.lineWidth = 1.4
            shape.lineCap = .round
            shape.lineJoin = .round
            speaker.addSublayer(shape)
        }
        [meter, tile, speaker].forEach { layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { nil }

    /// The row takes the clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        dress(slowly: false)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        // Sharp on his screen.
        for shape in [meter, tile, speaker, body, slash] + waves { shape.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    override func layout() {
        super.layout()
        dress(slowly: false)
    }

    private func dress(slowly: Bool) {
        guard let look else { return move() }
        CATransaction.begin()
        CATransaction.setDisableActions(!slowly || Self.isStill)
        CATransaction.setAnimationDuration(0.18)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        let isMuted = look.sound == .muted, isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        func paint(_ use: Tone.Use) -> CGColor { let c = look.tone.colour(use); return CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1) }
        let grey = CGColor(gray: isDark ? 1 : 0, alpha: 0.5), own = paint(isDark ? .onDark : .onLight), middle = bounds.midY

        meter.bounds.size = CGSize(width: 3, height: isMuted ? 4 : 15)
        meter.position = CGPoint(x: 12.5, y: middle)
        meter.backgroundColor = isMuted ? grey : own

        let area = Self.area(bounds, isTile: isTile), centre = CGPoint(x: area.midX, y: middle)
        tile.bounds.size = CGSize(width: 20, height: 20)
        tile.position = centre
        // Over the icon it covers it whole; before the title it is only the light under the pointer.
        tile.cornerRadius = isTile ? 5 : 10
        tile.backgroundColor = !isTile ? CGColor(gray: isDark ? 1 : 0, alpha: 0.14) : isMuted ? CGColor(gray: 0.42, alpha: 1) : paint(.behindWhite)
        tile.opacity = isTile ? (isMuted || look.isPointed ? 1 : 0) : (look.isOnSpeaker ? 1 : 0)
        tile.borderWidth = isTile && look.isOnSpeaker ? 1.5 : 0
        tile.borderColor = CGColor(gray: 1, alpha: 0.45)

        speaker.position = centre
        speaker.setAffineTransform(CGAffineTransform(scaleX: isTile ? 0.92 : 1.06, y: isTile ? 0.92 : 1.06))
        speaker.opacity = isTile ? tile.opacity : 1
        let ink = isTile ? CGColor(gray: 1, alpha: 1) : isMuted ? grey : own
        body.fillColor = ink
        for shape in [body] + waves + [slash] { shape.strokeColor = ink }
        for wave in waves { wave.isHidden = isMuted }
        slash.strokeEnd = isMuted ? 1 : 0
        slash.isHidden = !isMuted
        CATransaction.commit()
        move()
    }

    private static var isStill: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The meter dances and the waves light up in turn, for as long as the tab plays.
    private func move() {
        let moves = isMoving && look?.sound == .playing && !Self.isStill
        guard moves != (meter.animation(forKey: "sound") != nil) else { return }
        guard moves else { return ([meter] + waves).forEach { $0.removeAnimation(forKey: "sound") } }
        func go(_ layer: CALayer, _ what: String, _ values: [Double], _ times: [Double], _ seconds: Double, late: Double = 0) {
            let dance = CAKeyframeAnimation(keyPath: what)
            dance.values = values
            dance.keyTimes = times.map { $0 as NSNumber }
            dance.duration = seconds
            dance.timeOffset = seconds - late
            dance.repeatCount = .infinity
            dance.calculationMode = .cubic
            layer.add(dance, forKey: "sound")
        }
        go(meter, "bounds.size.height", [8, 19, 12, 22, 10, 8], [0, 0.18, 0.36, 0.58, 0.8, 1], 1.3)
        for (n, wave) in waves.enumerated() { go(wave, "opacity", [0.3, 1, 1, 0.3], [0, 0.4, 0.6, 1], 1.7, late: Double(n) * 0.28) }
    }
}
