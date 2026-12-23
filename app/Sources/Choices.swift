import Foundation

/// What James chose behind the gear (his request, 2026-12-23): two values, saved in the app's own folder on the Mac, beside his favourites.
enum Choices {
    /// How loud the two small sounds are, 0 to 1. Until he moves it: as he picked them.
    static func loudness() -> Double {
        guard let loudness = UserDefaults.standard.object(forKey: "loudness") as? Double, (0...1).contains(loudness) else { return Chime.loudness }
        return loudness
    }
    static func save(loudness: Double) { UserDefaults.standard.set(loudness, forKey: "loudness") }

    static func place() -> SoundSign.Place { UserDefaults.standard.bool(forKey: "speakerBeforeTitle") ? .beforeTheTitle : .onTheIcon }
    static func save(place: SoundSign.Place) { UserDefaults.standard.set(place == .beforeTheTitle, forKey: "speakerBeforeTitle") }
}
