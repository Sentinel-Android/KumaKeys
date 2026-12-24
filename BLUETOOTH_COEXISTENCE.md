# Device Controller 0.2.32+34 Windows preview

A fresh Connect opens a five-minute discovery window. Losing the receiver retains the provider and does not extend this window. No adapter-wide visibility or pairing changes are made.

# Device Controller 0.2.31+33 Windows preview

After a receiver leaves the controller keeps the provider open. Discovery retains the original five-minute window. Stop controller closes this app’s provider. The app leaves the system radio and existing pairings alone.

## Earlier notes

# Device Controller 0.2.30+32 Windows preview

The app observes the paired endpoint list and HID subscriptions separately. The update preserves the active provider, system Bluetooth settings and receiver selection.

## Earlier notes

# Device Controller 0.2.29+31 Windows preview

Retry input uses an in-place update. A receiver departure still requests a pause, with a visibility fallback if Windows keeps advertising. Pairings and system radio settings are preserved.

## Earlier versions

# 0.2.28+30 Windows Bluetooth preview

Read CHANGES-0.2.28.md for the current test procedure. Reuse the pinned Flutter and Windows toolchain, run the Flutter suite, each C# helper test, the C++ peer protocol test and tools/check_hid_contract.py. Assemble isolated Windows assets, build the runner, then package and verify the MSI. Keep the existing Android package. Physical radio behavior still requires testing.

Historical notes follow.

# 0.2.27+29 Windows Bluetooth preview

Read CHANGES-0.2.27.md for current behavior and the phone test sequence. Build the Windows preview with the paired Flutter SDK and engine, then package the MSI. Run the Flutter tests, C# helper tests in tools/*_test.cs individually with BluetoothKeyboard.cs, the C++ peer protocol test and tools/check_hid_contract.py. Verify the extracted installer against the bundle. A physical radio test is still required. Android 0.2.25 is unchanged.

Historical notes follow.

# Windows Bluetooth impact review — 0.2.12

The added controls are scoped to this app's BLE HID service. Make discoverable/Hide changes its advertising flags; saved-device connectability stays enabled. Repeating Make discoverable while already visible does not restart advertising. Visibility changes reuse the same service and characteristic objects.

Paired-device refresh queries Windows' cached paired LE and Classic devices. It does not request an inquiry, pair or unpair a device. Radio-name detection only reads local radio information and closes handles opened by that query. No adapter power, Classic discoverability, incoming-connection setting, Bluetooth system service or driver is changed. The installer installs app files/shortcuts and its own installed marker; it has no Bluetooth driver/service actions.

Rename PC opens Windows settings. The app never silently changes the radio/computer name. If the user performs that OS-wide rename, Windows may require a restart and existing receivers may retain their cached name.

Disconnect/Stop releases held input, stops this app's HID advertising and disposes this app's subscription/session resources. It does not remove any bond or shut down Bluetooth. Existing Windows PC services remain managed by Windows, which may still expose a normal PC entry alongside the LE controller on a phone.

Regression review against 0.2.11 confirms identical keyboard/gamepad/Consumer report descriptors, keyboard mapping code, controller/profile model and Android native behavior (apart from the source diagnostic version string). Flutter controller/input regressions pass. This does not constitute a physical radio coexistence test.

On the user's PC, retain a connected mouse/headset while starting, showing/hiding, reconnecting and stopping the controller; verify mouse input/headset audio remain usable. Also test phone file transfer/audio if normally used. Adapter/driver limits and Windows scheduling can only be measured with that hardware.
