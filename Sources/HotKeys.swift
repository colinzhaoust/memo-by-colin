import AppKit
import Carbon.HIToolbox

// System-wide shortcuts: ⌃⌥N new note, ⌃⌥S hide / show all notes.
// Carbon hot keys need no Accessibility permission.
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    private var refs: [EventHotKeyRef?] = []
    private var actions: [UInt32: () -> Void] = [:]

    static let newNoteLabel = "⌃⌥N"
    static let hideAllLabel = "⌃⌥S"

    func register() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKeys.shared.fire(id) } }
            return noErr
        }, 1, &spec, nil, nil)

        let mods = UInt32(controlKey | optionKey)
        add(1, key: UInt32(kVK_ANSI_N), mods: mods) { WindowManager.shared.newMemo() }
        add(2, key: UInt32(kVK_ANSI_S), mods: mods) { WindowManager.shared.toggleHideAll() }
    }

    private func add(_ id: UInt32, key: UInt32, mods: UInt32, _ action: @escaping () -> Void) {
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x424C_5454), id: id) // 'BLTT'
        RegisterEventHotKey(key, mods, hkID, GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
        actions[id] = action
    }

    private func fire(_ id: UInt32) { actions[id]?() }
}
