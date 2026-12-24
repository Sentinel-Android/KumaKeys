# Device Controller 0.2.29+31 for Windows

The app waits up to 30 seconds for the selected Bluetooth LE endpoint to appear. Its first observation during that window starts a separate 30 seconds for input setup. Classic connections, other devices and repeated observations cannot extend that wait. A late subscription from the selected receiver can still succeed. The app only enables typing after it sees a suitable input subscription.

Retry input asks Windows to refresh the active advertisement in place. The service, characteristic handles and original discovery expiry stay in place. If Windows declines the update, diagnostics record the result and the app asks for a reconnect on the receiver. It offers one retry per continuous observed link. Windows can keep reporting a Bluetooth connection even when the phone has stopped trying to enable input.

When a previously working input receiver leaves, the app retains the normal three-second grace period. If a stop request leaves advertising active, the app tries to hide the advertisement in place. If that fails too, it reports the failure and preserves the scheduled expiry. The app does not change system Bluetooth settings, remove pairings or close unrelated connections.

## Test with the existing pairing

1. Enable the controller on the PC and select Connect next to the phone. Wait for the app to ask you to select the PC.
2. Tap the saved PC once on the phone. Allow up to a minute for setup. If the app says Connected for controller input, try typing into an empty note.
3. If Retry input appears, use it once and select the PC again on the phone when prompted. Leave the PC controller enabled. Leave Calls and Audio alone.
4. If it fails, use Copy diagnostics on the PC before stopping the controller. Names and addresses can be redacted consistently.

The log separates endpoint changes, LE timing, service reads and writes, input subscriptions and live advertising updates. Read counts cover the lifetime of this service. A cached description can lead to zero new reads. An advertising update cannot guarantee that the receiver will subscribe. The keyboard, gamepad and media descriptors are unchanged. Keep the current Android installation.
