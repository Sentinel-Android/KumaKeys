# Device Controller Windows 0.2.12+14

Adds the missing Windows connection controls and fixes stale connection state:

- Make discoverable and Hide from new devices control the existing BLE HID service. Hiding retains connectable advertising for saved receivers. Repeating Make discoverable while already advertising does not recreate the service.
- Paired devices appear after enabling the controller, with Refresh and Allow reconnect actions. Windows remains the HID peripheral: the receiving device must initiate the connection through its saved controller entry. Allow reconnect makes the service available; it does not claim that a receiver connected.
- Paired devices are enumerated from Windows Bluetooth LE and Classic caches and deduplicated by remote identity/address. Subscribed receiver names are resolved from Windows metadata rather than the previous hardcoded Bluetooth keyboard receiver label. Unresolved names explicitly show the receiver address.
- Counts a composite keyboard/gamepad/media subscriber as one receiver. Shows Connected for controller input only when exactly one current receiver has a keyboard subscription. A Bluetooth link or media-only subscription is not sufficient.
- Reconciles active subscriptions on events and every second, removes closed-session handlers and ignores stale session-close events that would previously clear a newer link. Resets suspend/protocol ownership across connections, preserves negotiation on the current connection and invalidates unsent input when a receiver changes.
- Reuses the same service/characteristic handles during receiver reconnect and visibility changes. Does not create an additional advertisement publisher. Windows/phone may still retain a normal PC entry alongside the LE keyboard entry; this build cannot delete receiver-side cached entries or disable the PC's other Bluetooth services.
- Rename PC opens the Windows PC-name settings through an explanatory dialog. Windows owns the radio/GAP name; the app does not invent a local alias or silently rename the computer. The name shown while enabled is read from the actual default radio when available.

Bluetooth impact: controls are scoped to the app’s own HID service; they do not toggle adapter power, unpair devices, change Classic visibility or alter Bluetooth drivers/services. See BLUETOOTH_COEXISTENCE.md for the code audit and hardware coexistence check. Rename PC requires an explicit user change in Windows settings.

Retains 0.2.11 landscape startup, DPI/work-area clamping, remembered bounds, and the missing-assembly fix. Keyboard mappings, HID descriptors and profiles are unchanged. Keep Android 0.2.10; this release provides only a Windows MSI.

Validation: 62 Flutter tests and analysis pass. C# 5 tests cover receiver identity, readiness, duplicate report subscriptions, stale snapshots, two-receiver input isolation, 20 reconnect cycles, async completion/error/cancellation/timeout and keyboard/Consumer encoding. C++ checks cover peer transport encoding, DPI/window bounds and printable HID keys. The native Windows runner is cross-compiled, and the extracted MSI is compared against its bundle.

Hardware limit: Linux software checks do not exercise the actual Windows WinRT projection, Bluetooth radio, Android settings, name change/reboot or installer UI. The physical OnePlus disconnect/reconnect and duplicate-entry report still need retesting. Windows uses the matching Flutter debug-engine preview.
