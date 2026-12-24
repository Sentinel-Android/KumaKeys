# Device Controller 0.2.31+33 for Windows

This test build combines the HID publication code from 0.2.26 with the manual discovery controls and receiver selection from 0.2.30. Existing keyboard layouts, gamepad mappings and Android code are unchanged.

## What changed

Enable controller checks the adapter and loads paired devices. The first Make discoverable or Connect creates the HID service and starts advertising in the same command. The registration sequence, characteristic order, protection levels, report references and initial advertising flags match 0.2.26. Windows serves the encrypted Report Map and HID Information values directly again.

A receiver leaving disarms input and keeps the same provider available for reconnecting. Disconnecting no longer triggers an automatic advertising stop after three seconds. The original discovery window continues until its five-minute expiry. It does not restart when a receiver leaves. At expiry the app requests a connectable, non-discoverable advertisement. If Windows refuses the update the app reports that discovery remains active. Stop controller ends the provider.

The receiver name is shown once a single eligible keyboard receiver subscribes. When a paired entry has a generic label, the app also tries to resolve a name using that exact active session. It never authorizes input by display name. A Bluetooth connection alone does not enable typing.

## Testing a saved pairing

Keep a working pairing intact. Enable the PC controller and select Connect beside the saved phone. If needed select the saved PC on the phone. Try one key in an empty note after the receiver name appears. If this works, disconnect from the phone, keep the PC controller running and reconnect from the phone. A separate stop and re-enable test can then check whether the pairing survives a new provider instance.

A phone with an existing pairing that has never received input can be tested separately. Make discoverable starts pairing for a new receiver. If two PC names appear, record which one was selected. Copy PC diagnostics before stopping the controller. Device names and addresses may appear in the log. The app never logs typed input.

## Reading the log

The static metadata values are served by Windows, so their read counters are marked n/a. A zero dynamic read count does not establish that the receiver skipped the report map. Subscription events show callbacks and subscriptionSummary lists currently active reports. The app retains pairing observations, confirmable advertising state and the receiver filter. It never initiates a reverse GATT client connection, toggles the system radio or removes a pairing.

The two older logs confirm that 0.2.26 reached a named input session at least once and also had an unsuccessful attempt. They do not establish why first pairing was intermittent. The source comparison and software tests do not verify actual phone compatibility.
