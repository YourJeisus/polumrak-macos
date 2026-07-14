import Carbon.HIToolbox

final class EmergencyHotKey: @unchecked Sendable {
    private(set) var isRegistered = false
    private let action: @Sendable () -> Void
    private var hotKeyReference: EventHotKeyRef?
    private var eventHandlerReference: EventHandlerRef?

    init(action: @escaping @Sendable () -> Void) {
        self.action = action
        install()
    }

    deinit {
        if let hotKeyReference {
            UnregisterEventHotKey(hotKeyReference)
        }
        if let eventHandlerReference {
            RemoveEventHandler(eventHandlerReference)
        }
    }

    private func install() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let hotKey = Unmanaged<EmergencyHotKey>
                .fromOpaque(userData)
                .takeUnretainedValue()
            hotKey.action()
            return noErr
        }

        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerReference
        )

        let hotKeyID = EventHotKeyID(
            signature: OSType(0x504C_4D52), // "PLMR"
            id: 1
        )
        let modifiers = UInt32(controlKey | optionKey | cmdKey)

        let hotKeyStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_0),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyReference
        )

        isRegistered = handlerStatus == noErr && hotKeyStatus == noErr
    }
}
