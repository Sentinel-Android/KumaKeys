# 0.2.21+23 — Windows controller startup

Windows-only follow-up to 0.2.20. Android 0.2.19 remains current. No Android package is rebuilt, and report descriptors, brightness keys, keyboard/gamepad controls and paired-device data are unchanged.

The user's 0.2.20 log shows a hidden initial advertising request returning without throwing, followed by five seconds in Created with no native start event. The resulting 0x80131505 is the helper's confirmation timeout, not a Bluetooth driver error. The new check correctly stopped reporting false success but prevented controller startup on this path.

Enable controller now starts advertising with IsDiscoverable=true and IsConnectable=true, matching Microsoft's GATT server example. It opens the same five-minute visibility window as Make discoverable. Make discoverable renews the window without calling StartAdvertising again when already active. Native parameter readback is logged before invoking Windows.

Visibility changes use the optional Windows UpdateAdvertisingParameters API on the existing provider. They never stop a working advertisement just to change discovery. When the API is absent or Windows rejects hiding at expiry, the controller keeps running, the discoverable flag stays true, and diagnostics/status explain that it remains discoverable. It does not claim that new-device visibility ended when Windows did not accept the change. Saved-receiver input and the HID characteristic handles are retained.

During startup an Aborted event is allowed to settle within the bounded confirmation interval, because some real Windows implementations transition through it before reaching Started. A lasting abort, a native exception or an unconfirmed start still fails. Shutdown attempts to cancel a submitted start even when the native status remains Created.

Software checks include a fake transport that exactly models a hidden StartAdvertising returning normally but remaining Created. They also cover both active states, visibility expiry/renewal, supported/unsupported/rejected parameter updates, transient and lasting aborts, startup timeout, failed native calls, pending-request shutdown and concurrent maintenance. These checks do not verify radio discovery on the user's PC.

References:
- Microsoft GATT server sample: https://learn.microsoft.com/en-us/windows/apps/develop/devices-sensors/gatt-server
- Native parameter update method: https://learn.microsoft.com/en-us/uwp/api/windows.devices.bluetooth.genericattributeprofile.gattserviceprovider.updateadvertisingparameters
- Independent implementation's measured startup/abort observations (device-specific evidence, not a Windows guarantee): https://github.com/abhishek-raj/windows-ble-hid/blob/main/DEVELOPMENT.md#advertising-facts
