# KumaKeys 0.2.47+49 verification

The notes below are from the base project. See the matching build environment for current build checks. Physical devices and Windows installation need separate testing.

# Navigation area and controls 0.2.46

Read CHANGES-0.2.46.md. Android navigation styling follows the app mode; switch/checkbox feedback stays on each control on both platforms. Bluetooth compatibility remains based on 0.2.32.

# Settings 0.2.45 — 0.2.38 base

See CHANGES-0.2.45.md. Both apps add Settings with saved System/Light/Dark appearance and licences. Bluetooth and controller behavior remain from 0.2.38.

# PC Test controls, based on 0.2.32

See CHANGES-0.2.38.md. Test controls activates local key highlighting on the existing gamepad mapping rows. Stop test returns to editing. No receiver is required.

# Device Controller 0.2.32+34 Windows preview

All 100 Flutter tests, 114 advertising checks, 41 link and read checks, simulated subscription and reconnect tests and peer parsing checks passed. The registration code matches 0.2.26. Physical Windows Bluetooth testing is pending.

# Device Controller 0.2.31+33 Windows preview

98 Flutter tests, 105 advertising checks and 35 link and read checks passed. The HID registration and advertising parameters were compared with 0.2.26. Live pairing remains unverified.

## Earlier notes

# Device Controller 0.2.30+32 Windows preview

The Windows helper has 93 advertising checks and 35 link and read checks. The simulated timeline covers a transient abort followed by successful advertising. A physical test is still needed.

## Earlier notes

# Device Controller 0.2.29+31 Windows preview

Flutter analysis passed, along with 96 Flutter tests, 81 advertising checks, 28 link and read checks, receiver tests, C++ peer parsing and report parity. A replay of nine anonymized endpoint snapshots confirmed the timing and retry behavior. Physical Windows and phone testing remains open.

## Earlier versions

# 0.2.28+30 Windows Bluetooth preview

Read CHANGES-0.2.28.md for the current test procedure. Reuse the pinned Flutter and Windows toolchain, run the Flutter suite, each C# helper test, the C++ peer protocol test and tools/check_hid_contract.py. Assemble isolated Windows assets, build the runner, then package and verify the MSI. Keep the existing Android package. Physical radio behavior still requires testing.

Historical notes follow.

# 0.2.27+29 Windows Bluetooth preview

Read CHANGES-0.2.27.md for current behavior and the phone test sequence. Build the Windows preview with the paired Flutter SDK and engine, then package the MSI. Run the Flutter tests, C# helper tests in tools/*_test.cs individually with BluetoothKeyboard.cs, the C++ peer protocol test and tools/check_hid_contract.py. Verify the extracted installer against the bundle. A physical radio test is still required. Android 0.2.25 is unchanged.

Historical notes follow.

# 0.2.26+28 Windows page width fix

Windows-only update. Keep Android 0.2.25. Run Flutter analysis/tests, including Windows tab-switch bounds and input-disarm checks, assemble isolated Windows assets, await native compilation, package MSI and compare every extracted payload file against the completed bundle. Verify installer and runner versions. See CHANGES-0.2.26.md. Historical notes follow.

# 0.2.25+27 Android phone sections and typing

Android-only update; keep the delivered Windows 0.2.23 installer. Run the full Flutter checks, review grouped mapping renders for all three controllers and verify the release APK version and signing identity. New phone typing checks cover transient committed input, composition, paste/newline, repeated Backspace, modifiers and cancelling queued input. See CHANGES-0.2.25.md. Historical notes follow.

# 0.2.24+26 Android phone mappings

Android-only update. Keep Windows 0.2.23 installed. Use the pinned full toolchain recovery and toolchain/run_build.py; retain the existing Android signing identity. Run Flutter analysis/tests and tools/check_hid_contract.py, verify the APK version/signature and inspect the phone mapping renders. See CHANGES-0.2.24.md. Historical instructions follow.

# 0.2.23+25 Windows keyboard gamepad

Windows-only update; retain Android 0.2.22. Verify pc_gamepad_test.dart with the full Flutter suite, inspect the desktop render, and compare the unchanged Bluetooth helper against 0.2.22. Build isolated Windows assets, await the native preview builder, package MSI and compare its extracted payload. See CHANGES-0.2.23.md and EDEN_PC_INPUT_AUDIT.md. Historical notes follow.

# 0.2.22+24

Verify the shared Device controls grid at 360, 432 and 1000 logical pixel widths, render the phone and PC layouts, compile the Android notification action and verify its STOP intent. Compare the Windows Bluetooth helper with the saved 0.2.21 baseline. Final build receipts record the completed checks; physical notification shutdown still requires a device test.

# 0.2.21+23 Windows startup

33 native lifecycle checks passed, including the Created-state regression from the real-PC log, supported/unsupported live visibility updates and a transient startup abort. Existing native receiver, async and report checks passed. Updated app checks and MSI validation are recorded in the paired build-environment archive. Physical Windows discovery remains pending; no new Android APK is supplied. See CHANGES-0.2.21.md.

# 0.2.20+22 Windows-only patch

Flutter analysis and 66 app tests passed. The advertising lifecycle adds 29 checks for delayed native transitions, failures, partial advertising, expiry and concurrent watchdog behavior. Existing native connection, async and HID report checks passed. No physical Windows Bluetooth check is claimed. Android 0.2.19 remains current. See CHANGES-0.2.20.md.

# Device Controller 0.2.18+20

Rebuilt from 0.2.12. See CHANGES-0.2.18.md for current behavior and verification limits. Both platforms are built; no Disconnect buttons. PC-only automatic hardware check; no manual test inputs. Notes below describe the original baseline.

## Baseline notes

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
