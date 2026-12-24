# Windows Bluetooth preview 0.2.30+32

Retry input now waits up to five seconds for Windows to confirm the advertising status after a live update. A brief Aborted event followed by Started can complete normally. If the provider stays inactive the PC app still reports the failure. The original discovery expiry is retained. A later return to active advertising clears the obsolete inactive warning.

The Bluetooth panel in Windows shows device connectivity. The app requires an input subscription from the selected receiver to enable typing. A phone can therefore be linked in Windows and still be unable to receive controller input.

The diagnostics now separate the first read or write callback from a usable request and record whether a paired Bluetooth LE endpoint was present in the first complete paired list or first appeared later. An endpoint appearing later can also mean that enumeration was delayed. These observations do not authorize input or prove why a phone failed to subscribe. No input content is recorded. Device names and addresses can appear in diagnostics.

## Test a single controller session

If the existing saved connection still fails, compare a fresh pairing with a reconnect. Removing a pairing also removes the normal Bluetooth pairing between these two devices. Skip this step if you need to keep it.

1. Remove only the S24 and PC pairing on both sides. Close the Windows Bluetooth picker.
2. Enable the controller. Once paired devices load, choose Make discoverable and pair from the phone. Keep this controller session running for the entire test.
3. If the PC app reports Connected for controller input, try a key in a blank note. Disconnect from the phone, then select Connect beside the phone in the PC app and tap the saved PC on the phone. Try the key again.
4. If either stage fails, copy PC diagnostics before stopping the controller. Keep Calls and Audio unchanged. No Android update is needed.

A saved pairing that fails after restarting a Windows Bluetooth HID service is one possible explanation. This build does not establish that cause or guarantee recovery on a physical device.
