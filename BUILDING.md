# Build KumaKeys 0.2.47+49

Use Flutter 3.47.1 and JDK 17 for Android. Run `flutter pub get` once before using offline commands. For Android builds, see [SIGNING.md](SIGNING.md). This repository includes a blank configuration template. Keep all keystores and local credentials private. The Linux cross-build commands below assume a separately restored private toolchain. On a Windows workstation with the Flutter desktop toolchain, use `flutter build windows --release`.

Use these commands from the project directory after activating the toolchain. For Windows preview builds, add the toolchain’s cmake and ninja directory to PATH.

```sh
flutter pub get --offline
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --no-pub --no-tree-shake-icons --target-platform android-arm64
flutter assemble --output=build/windows_assets -dTargetPlatform=windows-x64 -dBuildMode=debug debug_bundle_windows-x64_assets
python3 tools/build_windows_preview.py ../toolchain ../windows-output build/windows_assets/flutter_assets
python3 tools/package_msi.py ../windows-output/bundle ../deliverables
```

For a public Windows release use a native Windows build with the release engine and your own signing process. To set the Microsoft Store product ID for a production Flutter build add `--dart-define=MICROSOFT_STORE_PRODUCT_ID=YOUR_ID` to each platform build command. No product ID is assigned in these previews.

## Additional notes from the base project

# Navigation area and controls 0.2.46

Read CHANGES-0.2.46.md. Android navigation styling follows the app mode; switch/checkbox feedback stays on each control on both platforms. Bluetooth compatibility remains based on 0.2.32.

# Settings 0.2.45 — 0.2.38 base

See CHANGES-0.2.45.md. Both apps add Settings with saved System/Light/Dark appearance and licences. Bluetooth and controller behavior remain from 0.2.38.

# PC Test controls, based on 0.2.32

See CHANGES-0.2.38.md. Test controls activates local key highlighting on the existing gamepad mapping rows. Stop test returns to editing. No receiver is required.

# Device Controller 0.2.32+34 Windows preview

Use the matching build environment and RECOVERY.md with windows_assets32 and windows-output32.

# Device Controller 0.2.31+33 Windows preview

Use the paired build environment and RECOVERY.md. This preview uses windows_assets31 and windows-output31.

## Earlier notes

# Device Controller 0.2.30+32 Windows preview

Use the paired build environment and the commands in RECOVERY.md. Use windows_assets30 and windows-output30 for this build.

## Earlier notes

# Device Controller 0.2.29+31 Windows preview

Use the 0.2.29 build environment with this source. Assemble into build/windows_assets29 and compile into ../windows-output29. See RECOVERY.md in the build archive for the commands.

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

# Build 0.2.22+24 for Android and Windows

Build both platforms for this update. It restores the Android notification shutdown action and merges Device controls into a uniform shared grid. Windows Bluetooth behavior is the confirmed 0.2.21 baseline. See CHANGES-0.2.22.md. Historical Windows-only notes below describe earlier releases.

# Windows-only patch

No Android package is built for 0.2.21; keep Android 0.2.19. See CHANGES-0.2.21.md for the advertising startup repair and its physical testing limit.

# Build 0.2.22+24

Use the included pinned toolchain recovery scripts, source toolchain/ENV.sh and resolve Pub packages offline. Build Android with python3 toolchain/run_build.py. Assemble isolated Windows assets, run tools/build_windows_preview.py, then tools/package_msi.py as below. Versions are aligned to 0.2.22+24. Keep the existing development signing identity for Android updates. Run Flutter analysis/tests, native keyboard/consumer unit tests, and tools/check_hid_contract.py; high consumer bits must be accepted by both native bridges.

## Existing build notes

# Device Controller 0.2.18+20

Rebuilt from 0.2.12. See CHANGES-0.2.18.md for current behavior and verification limits. Both platforms are built; no Disconnect buttons. PC-only automatic hardware check; no manual test inputs. Notes below describe the original baseline.

## Baseline notes

# Build Device Controller Windows 0.2.12+14

Keep pubspec.yaml, source manifest, MSI ProductVersion and runner version macros aligned. Keep the development Android signing identity for continuity. This release supplies Windows only; the installed Android app remains 0.2.10.

## Recover on Linux x64

Extract source and build-environment archives together so device_controller/ and toolchain/ are siblings. Run `python3 toolchain/recover_windows_only.py`, then source `toolchain/ENV.sh`. It restores the pinned Flutter framework/engine, Pub cache, compiler, MSI tools and Mono checker. Android SDK/JDK/Gradle recovery is unnecessary for this Windows patch.

Run `dart pub get --offline` in toolchain/flutter-sdk/flutter/packages/flutter_tools if needed; run `flutter pub get --offline` in device_controller. ENV.sh supplies CI/BOT/analytics settings and compiler/runtime paths.

## Verify

From device_controller:

```sh
flutter analyze --no-pub
flutter test --no-pub
python3 tools/check_hid_contract.py
g++ -std=c++17 tools/window_bounds_test.cpp -o /tmp/controller-window-bounds
/tmp/controller-window-bounds
g++ -std=c++17 tools/peer_protocol_test.cpp -o /tmp/controller-peer-protocol
/tmp/controller-peer-protocol
g++ -std=c++17 tools/hid_keys_test.cpp -o /tmp/controller-hid-keys
/tmp/controller-hid-keys
```

For C# 5 checks, use the pinned Mono checker under toolchain/validation/mono, with MONO_PATH=usr/lib/mono/4.5 and LD_LIBRARY_PATH=usr/lib relative to that Mono root. Compile windows/runner/BluetoothKeyboard.cs together with each of tools/receiver_connection_test.cs (-main:ReceiverConnectionTest), tools/winrt_async_test.cs (-main:WinRtAsyncTest), tools/keyboard_reports_test.cs (-main:KeyboardReportsTest), and tools/advertising_lifecycle_test.cs (-main:AdvertisingLifecycleTest), passing -langversion:5. Run each resulting executable with mono-sgen. These checks exercise pure contracts, not native WinRT or the Bluetooth driver.

## Windows preview

```sh
flutter assemble --output=build/windows_assets -dTargetPlatform=windows-x64 -dBuildMode=debug debug_bundle_windows-x64_assets
python3 tools/build_windows_preview.py ../toolchain ../windows-output22 build/windows_assets/flutter_assets
python3 tools/package_msi.py ../windows-output22/bundle ../deliverables
```

The builder copies the helper, Flutter engine/data, runtime dependencies and licenses. The Windows helper uses inbox Windows PowerShell 5.1 MTA and WinRT reflection; it does not need System.Runtime.WindowsRuntime.dll or a separately installed .NET SDK. The MSI is x64 and per-machine. Extract with msiextract and compare every installed file against the bundle. Verify ProductVersion=0.2.22 and fixed runner version=0.2.22.24.

The delivered Linux-built preview uses a matching Flutter debug engine. For native MSVC/AOT release builds use Windows with Visual Studio C++ tools and `flutter build windows --release`. Windows COM projection, radio behavior and installer UI must be retested on physical Windows.

## Reconnect test on Windows

Enable controller, pair the keyboard/input entry on the receiving phone once, then send input. Disconnect from the receiver, reconnect using that saved entry and send input again; repeat several times without pairing anew. Verify the app names the receiver and reports readiness only after the HID subscription returns. Hide the controller and verify saved-device reconnection, then make discoverable and verify new-device discovery. Normal Windows PC Bluetooth services may also produce a separate entry of the same name; existing phone-side cached entries are not removed by this installer.

Rename PC opens Windows settings, where the user performs the rename and any requested restart. It is an OS name change, not an app-only alias. Verify the name shown after restart and a fresh scan; old pairings can cache the old name.

## Android and artwork

For Android builds, see [SIGNING.md](SIGNING.md). This repository includes a blank configuration template. Keep all keystores and local credentials private.

Original Eden/Citra/Strato artwork, provenance and GPL/MPL/font notices are retained. No emulator core is included. Controller profiles and layout behavior remain as described in README.md.
