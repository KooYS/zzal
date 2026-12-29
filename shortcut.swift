import Carbon.HIToolbox
import Cocoa

struct Shortcut: Equatable {
    var code = UInt32(kVK_ANSI_Z)
    var modifiers = UInt32(optionKey)

    init() {}

    /// Needs ⌘, ⌥ or ⌃, otherwise ordinary typing would trigger it.
    init?(_ event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.isDisjoint(with: [.command, .option, .control]) else { return nil }
        code = UInt32(event.keyCode)
        modifiers = 0
        for (flag, key) in [(NSEvent.ModifierFlags.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey)]
        where flags.contains(flag) { modifiers |= UInt32(key) }
    }

    static var saved: Shortcut {
        get {
            var shortcut = Shortcut()
            if let pair = UserDefaults.standard.array(forKey: "shortcut") as? [Int], pair.count == 2 {
                shortcut.code = UInt32(pair[0])
                shortcut.modifiers = UInt32(pair[1])
            }
            return shortcut
        }
        set { UserDefaults.standard.set([Int(newValue.code), Int(newValue.modifiers)], forKey: "shortcut") }
    }

    var label: String {
        let marks = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return marks.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + keyName
    }

    /// Read from the Latin layout: with a Korean input source active the key itself would report ㅋ, not Z.
    private var keyName: String {
        let named = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋", kVK_Delete: "⌫",
                     kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        if let name = named[Int(code)] { return name }
        let layout = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        guard let pointer = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData) else { return "키 \(code)" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
        data.withUnsafeBytes {
            _ = UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                               UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &length, &chars)
        }
        let name = String(utf16CodeUnits: chars, count: length).uppercased()
        return name.trimmingCharacters(in: .controlCharacters).isEmpty ? "키 \(code)" : name
    }
}

/// The one system-wide shortcut. Presses arrive at `handler`.
final class HotKey {
    static var handler: () -> Void = {}
    private var ref: EventHotKeyRef?

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in HotKey.handler(); return noErr }, 1, &pressed, nil, nil)
    }

    func register(_ shortcut: Shortcut) -> Bool {
        unregister()
        return RegisterEventHotKey(shortcut.code, shortcut.modifiers, EventHotKeyID(signature: 0x5A5A_414C, id: 1),
                                   GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
