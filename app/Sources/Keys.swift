import AppKit
import Carbon.HIToolbox

/// The only keys Drawbridge can ever get. macOS hands an app the keys it has named beforehand, here, and no others: whatever else is
/// typed goes to Safari and cannot be seen from here. That needs no permission. When they are named: `nameKeys` in Bridge.swift.
final class Keys {
    enum Key: UInt32 {
        /// Option-Command with an arrow calls the panel, from anywhere in Safari.
        case callDown, callUp
        /// Plain keys, only while James is at the panel.
        case down, up, open, leave

        fileprivate var code: (key: Int, with: Int) {
            switch self {
            case .callDown: (kVK_DownArrow, optionKey | cmdKey)
            case .callUp: (kVK_UpArrow, optionKey | cmdKey)
            case .down: (kVK_DownArrow, 0)
            case .up: (kVK_UpArrow, 0)
            case .open: (kVK_Return, 0)
            case .leave: (kVK_Escape, 0)
            }
        }

        /// These two end the panel's stay, and with it their own: they act when he lets go, so that a key held a little long doesn't reach
        /// the page that comes next.
        fileprivate var actsLate: Bool { self == .open || self == .leave }
    }

    var pressed: ((Key) -> Void)?
    /// None of the plain keys come here.
    var isQuiet: Bool { named.keys.allSatisfy { $0 == .callDown || $0 == .callUp } }
    private var named: [Key: EventHotKeyRef] = [:]
    /// macOS tells when such a key goes down and up, not that it is being held.
    private var held: (key: Key, timer: Timer)?
    /// Return or Esc went down here and has not come up yet.
    private var late: Key?

    init() {
        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
            var id = EventHotKeyID()
            guard let event, let me, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                                       MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  let key = Key(rawValue: id.id) else { return OSStatus(eventNotHandledErr) }
            let keys = Unmanaged<Keys>.fromOpaque(me).takeUnretainedValue()
            GetEventKind(event) == UInt32(kEventHotKeyPressed) ? keys.goesDown(key) : keys.comesUp(key)
            return noErr
        }, kinds.count, kinds, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// From now on exactly these keys come here; all others go where they always went.
    func name(_ wanted: Set<Key>) {
        for (key, ref) in named where !wanted.contains(key) {
            UnregisterEventHotKey(ref)
            named[key] = nil
            if held?.key == key { stopRepeating() }
            if late == key { late = nil }
        }
        for key in wanted where named[key] == nil {
            var ref: EventHotKeyRef?
            RegisterEventHotKey(UInt32(key.code.key), UInt32(key.code.with), EventHotKeyID(signature: 0x4452_4247, id: key.rawValue),
                                GetApplicationEventTarget(), 0, &ref)
            named[key] = ref
        }
    }

    private func goesDown(_ key: Key) {
        stopRepeating()
        guard !key.actsLate else { return late = key }
        // At the pace James set for his keyboard. Letting go of Option-Command first ends it too, should macOS then not tell of the arrow.
        let needsModifiers = key.code.with != 0
        let timer = Timer(fire: Date(timeIntervalSinceNow: NSEvent.keyRepeatDelay), interval: max(NSEvent.keyRepeatInterval, 0.02), repeats: true) { [weak self] _ in
            guard !needsModifiers || NSEvent.modifierFlags.isSuperset(of: [.option, .command]) else { return self?.stopRepeating() ?? () }
            self?.pressed?(key)
        }
        RunLoop.main.add(timer, forMode: .common)
        held = (key, timer)
        pressed?(key)
    }

    private func comesUp(_ key: Key) {
        if held?.key == key { stopRepeating() }
        if late == key {
            late = nil
            pressed?(key)
        }
    }

    private func stopRepeating() {
        held?.timer.invalidate()
        held = nil
    }
}
