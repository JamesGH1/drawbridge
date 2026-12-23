import AppKit

/// The icons packed into the app (app/Icons, collected beforehand by tools/get-icons.py). Nothing is ever fetched.
enum Icons {
    private static var found: [String: NSImage?] = [:]

    static func of(_ site: String) -> NSImage? {
        guard !site.isEmpty else { return nil }
        if let known = found[site] { return known }
        let image = SiteName.files(for: site).lazy.compactMap { Bundle.main.image(forResource: $0) }.first
        if found.count > 300 { found = [:] }
        found[site] = image
        return image
    }

    /// The sites looked up are dropped with the tabs they came from.
    static func forget() { found = [:] }

    static func draw(_ image: NSImage, in place: CGRect) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: place, xRadius: place.width * 0.25, yRadius: place.width * 0.25).addClip()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: place)
        NSGraphicsContext.restoreGraphicsState()
    }
}
