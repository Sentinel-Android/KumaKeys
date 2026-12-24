# Windows Bluetooth test build 0.2.27+29

Enable controller prepares the local HID service in Waiting. It sends no advertising request until an explicit pairing or reconnect action. Make discoverable opens the five-minute pairing window. Extend discovery renews it. An adapter that refuses the visibility update can remain discoverable, in which case the UI reports this. Stop controller ends the service.

Connect selects a saved Bluetooth LE endpoint. It starts connectable, discoverable advertising if the service is idle. Windows cannot make a phone subscribe to its input reports. Tap the saved keyboard entry on the receiver if needed. The previous reverse GATT client session and 15-second command-loop wait are removed. An ordinary PC pairing can appear as Classic Bluetooth only. Pair controller starts discovery for the receiver to complete pairing. Discovery is public and is not directed at just that row.

The app uses matching Windows endpoint containers or Bluetooth addresses to associate Classic and LE records. A generic keyboard label may be replaced by a matching device name. Equal names alone never authorize a merge. Windows and phone system menus control their own listings and may still show both identities.

Input requires a single subscribed HID receiver. Connect blocks a different receiver during selection and after a timeout. Choose the intended row to change selection. When the last ready receiver leaves for three seconds, the helper requests a pause of its own advertisement. It stays enabled for another Connect or Make discoverable request. A brief report change, failed initial pairing or another explicit request does not trigger this pause. No adapter reset, bond deletion, Classic discoverability change or system-wide disconnect is issued.

PC diagnostics record windowsRadioDiscoverable using a read-only check of local Windows radios, separate from this service’s discoverable flag. They also include Windows endpoint transport, pairing and reported link state where available, advertising events, selected address, active report subscriptions, read/write counts for dynamic requests and HID protocol state. Logs can contain device names and addresses. Redact consistently before sharing. Input text and report payloads are excluded.

## Check on the PC

1. Leave existing pairings intact. Test one phone at a time. Leave the PC Bluetooth selector closed during discovery. Check that Enable alone leaves the app Waiting. Scan once before Make discoverable and again after it. Compare the results because phone icons and the computer name alone do not distinguish the entries.
2. For an existing LE receiver use Connect. Otherwise choose Make discoverable and pair the keyboard entry on the phone. Try a key in an empty text field.
3. Disconnect from the phone. Wait about five seconds and compare the app status with Windows. Try Connect again. Copy diagnostics after each attempt and identify the phone. No hardware questionnaire is required.

The Windows Bluetooth flyout may show other profile connections after HID input ends. The app cannot remove entries in another device's picker. Software tests use simulated events. Physical compatibility with each phone requires a radio test. The Android 0.2.25 package remains unchanged.

Microsoft references
- https://learn.microsoft.com/en-us/windows/apps/develop/devices-sensors/gatt-server
- https://learn.microsoft.com/en-us/windows/apps/develop/devices-sensors/device-information-properties
- https://learn.microsoft.com/en-us/uwp/api/windows.devices.bluetooth.genericattributeprofile.gattsession.maintainconnection
