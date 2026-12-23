import AppKit

/// The icons packed into the app (app/Icons, collected beforehand by tools/get-icons.py). Nothing is ever fetched.
enum Icons {
    private static var found: [String: NSImage?] = [:]
    private static var tones: [String: Tone] = [:]

    static func of(_ site: String) -> NSImage? {
        guard !site.isEmpty else { return nil }
        if let known = found[site] { return known }
        let image = SiteName.files(for: site).lazy.compactMap { Bundle.main.image(forResource: $0) }.first
        if found.count > 300 { found = [:] }
        found[site] = image
        return image
    }

    /// The site's own colour, out of its icon; nil without one.
    static func tone(of site: String) -> Tone? {
        if let known = tones[site] { return known }
        guard let image = of(site) else { return nil }
        var pixels = [UInt8](repeating: 0, count: 32 * 32 * 4)
        pixels.withUnsafeMutableBytes { bytes in
            guard let canvas = CGContext(data: bytes.baseAddress, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
            image.draw(in: CGRect(x: 0, y: 0, width: 32, height: 32))
            NSGraphicsContext.restoreGraphicsState()
        }
        if tones.count > 300 { tones = [:] }
        let tone = Tone(pixels: pixels)
        tones[site] = tone
        return tone
    }

    /// The sites looked up are dropped with the tabs they came from.
    static func forget() { found = [:]; tones = [:] }

    static func draw(_ image: NSImage, in place: CGRect) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: place, xRadius: place.width * 0.25, yRadius: place.width * 0.25).addClip()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: place)
        NSGraphicsContext.restoreGraphicsState()
    }
}
