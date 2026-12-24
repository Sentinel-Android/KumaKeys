# Windows Bluetooth test build 0.2.28+30

This update targets an established Bluetooth LE link with no input subscriptions. The PC stays in Waiting on Enable and publishes the same encrypted HID service on Make discoverable or Connect. Pairing, device names, profiles, report descriptor bytes, report IDs, mappings and Android are unchanged.

When a paired LE link appears during discovery and remains without subscriptions for ten seconds, the paired row can show Retry input. The helper uses the exact LE address. It ignores an already connected mouse at startup and keeps Classic audio state separate. A saved receiver can also be selected with Connect. This starts the normal 30-second wait before offering another attempt.

The previous Connect command only selected the receiver if advertising was active. The new explicit retry checks for recent HID traffic and subscriptions, then briefly stops and restarts this app's advertisement on the same provider if eligible. It keeps the original discovery deadline. It does not toggle the radio, close other profiles, delete pairings or recreate the service. Windows or Android may keep an existing link open and the phone controls its subscriptions. A retry cannot guarantee recovery.

HID Information and the Report Map now use encrypted read handlers. They return the same bytes in chunks according to the read offset and capacity. The old static values were served by Windows without incrementing the read counter. The new log separates metadata requests, individual report reads, Windows endpoint status and actual report subscriptions. A cached description can also result in no new read. The log excludes input contents. Device names and addresses may be present.

## Test on the receiving phone

Keep the existing bond. Enable the controller, choose Connect for the phone and select the saved PC from the phone if needed. If input stalls, wait for Retry input next to the phone and click once. Keep the controller running. Try one key when the app reports Connected for controller input. If input still fails, use Copy diagnostics after the wait and before stopping the controller. No changes to Calls or Audio are required.

The desktop UI and helper checks use simulated connections. Physical recovery on each device still needs confirmation.
