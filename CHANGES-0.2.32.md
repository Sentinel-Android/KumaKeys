# Device Controller 0.2.32+34 for Windows

The successful 0.2.31 Samsung trace showed a new paired LE endpoint, followed about a second later by keyboard, gamepad, media and boot subscriptions. The app advanced its input generation twice more as these reports joined. This build preserves the successful HID registration and fixes how the Windows helper handles that sequence. The trace does not establish why some pairing attempts never reached a keyboard subscription.

## Restarting the controller

Stop controller shuts down the Windows helper and its Bluetooth service. In 0.2.31, Enable controller checked the adapter and waited for an explicit Connect or Make discoverable action. A tap on a phone alone could not start the PC service.

After the first confirmed paired keyboard connection on this version, the Windows app stores the endpoint address in %LOCALAPPDATA%\DeviceController\last-receiver.txt. This allows the same action after closing and reopening the app. It does not import past diagnostics. The name is kept in memory for display. A fresh app launch may display the saved address until the phone reconnects.

Enable & reconnect checks that exact address against Windows' paired LE list, starts the HID service and opens the standard five-minute discovery window. Nearby devices may see the advertisement. The selected address gates controller input. If Windows cannot verify the pairing, the app waits without advertising. Enable only leaves discovery off. It allows manual receiver selection or new pairing.

## What changed

- One phone adding gamepad, media or boot reports keeps its existing keyboard session. Losing the keyboard, replacing its session or adding another receiver still invalidates live input. A second receiver cannot receive typed input alongside the first.
- If subscription events arrive during a refresh, they schedule another snapshot. An advertising error no longer skips the subscription check.
- Connect on a saved receiver opens a five-minute discovery window, including when the previous window expired and Windows still reports Started. It reuses the existing provider. Retry input on an eligible stalled link keeps the original expiry. There is no automatic radio reset or unpairing.
- The selected receiver filter applies immediately. The 30-second wait begins once Windows confirms advertising. A matching early subscription can complete the request during startup. A Windows Bluetooth link by itself never enables input.
- In Copy diagnostics, notifiedReports counts user-path reports accepted by Windows, including releases. It excludes automatic cleanup and does not prove receipt by the phone. The legacy sentCount covers the typing path only. No key contents are logged. Logs may contain device names and addresses.

## Test with an existing pairing

Leave the working pairing saved. From the PC choose Enable controller, then Connect beside the saved phone. If needed, select the saved PC on the phone. Try a key in a blank note. Click Stop controller and then Enable & reconnect. Select the saved PC on the phone if needed. Separately, disconnect from the phone, leave the PC controller enabled and try Connect again after discovery expires. Check that the receiver name returns and typing works. For a new phone use Make discoverable. If an attempt stalls, copy diagnostics before stopping the controller.

The Android app, Windows HID report map, characteristic definitions, and system Bluetooth settings are unchanged. Hardware validation is pending.
