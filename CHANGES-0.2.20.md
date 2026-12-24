# 0.2.20+22 — Windows advertising lifecycle

Windows-only repair based on 0.2.19. The installed Android 0.2.19 app remains current; no APK accompanies this patch. Brightness keys, HID reports/descriptors, layouts, pairing identities and the 0.2.12-derived controls are retained.

Make discoverable previously treated only Started as an active GATT advertisement, called StopAdvertising and StartAdvertising back-to-back, and committed the visibility flag before Windows accepted the operation. Windows can also report StartedWithoutAllAdvertisementData, and the native stop/start transitions need confirmation. The attached real-PC log reports repeated HRESULT 0x8000000E without a successful input receiver. It does not record the native phase, so the exact failing call on that adapter cannot be established from that log alone.

One serialized lifecycle now handles initial advertising, visibility changes, expiry, automatic recovery and shutdown. Both native active states are recognized. Parameter changes wait for Stopped before starting again and wait for a native active state before committing visibility. Repeated clicks in the same confirmed mode renew the five-minute window without restarting advertising. The watchdog cannot restart the provider in the deliberate stopped gap. Failed commands retain a diagnostic error instead of being overwritten by a generic ready message or an automatic retry. The same GATT service/characteristics remain in use.

Diagnostics include action ID, native events/errors, stop/start phases, HRESULT, confirmed native state and visibility. Partial advertising is explicitly logged as incomplete and still requires receiver verification. No manual diagnostic questions, Android diagnostics, driver changes, radio toggles, pairing removal or Windows-wide discoverability calls are introduced.

Validation uses an injected native transport to simulate delayed transitions, partial advertising, repeated clicks, stop/start failure, timeout, aborted advertising, expiry and a concurrent watchdog. Existing report, connection-state, async and UI checks remain required. These are software checks; discovery and input on the user's Realtek/Windows hardware require a fresh receiver test.

Windows test: install this MSI, close any previous app instance, enable the controller, then select Make discoverable. Scan from the receiving phone's Bluetooth pairing screen. If the PC still does not appear, copy diagnostics after that attempt; native status/error and the exact failing phase are now recorded. Existing saved receivers can reconnect from their saved entry. Do not delete pairings just for this patch.

References:
- https://learn.microsoft.com/en-us/uwp/api/windows.devices.bluetooth.genericattributeprofile.gattserviceprovideradvertisementstatus
- https://learn.microsoft.com/en-us/windows/apps/develop/devices-sensors/gatt-server
