import AppKit

/// The two small sounds, made by tools/make-sounds.mjs. James's picks of 2026-12-23: an old bell held by the hand for mute, two soft wooden notes for
/// the sound coming back.
enum Chime {
    private static let mute = NSSound(named: "mute"), unmute = NSSound(named: "unmute")

    /// Loaded beforehand, or the first one would come late.
    static func prepare() { _ = (mute, unmute) }

    /// 0 to 1, his slider behind the gear; 0.6 is as loud as he picked them. Squared: that is how the ear counts.
    static var loudness = 0.6

    static func play(isMuted: Bool) {
        [mute, unmute].forEach { $0?.stop() }
        guard loudness > 0, let sound = isMuted ? mute : unmute else { return }
        sound.volume = Float(loudness * loudness)
        sound.play()
    }
}
