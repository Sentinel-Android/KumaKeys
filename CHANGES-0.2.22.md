# 0.2.22+24 — notification shutdown and uniform Device controls

Based on 0.2.21+23, the user-confirmed working Windows Bluetooth build. Its Windows Bluetooth helper and PowerShell launcher are retained byte-for-byte. No connection, advertising, pairing or HID report format changes are included.

Android's running notification again has a Disconnect action. The explicit immutable PendingIntent targets ControllerService with STOP, so it uses the existing full controller shutdown: release held input, unregister HID, close the profile proxy, restore any temporary Bluetooth name and remove the foreground notification. It does not invoke the receiver-only disconnect operation. The app's existing Stop controller button remains; receiver Disconnect buttons are not reintroduced into the app.

On both phone and PC, all 16 Device controls now flow through one three-column grid with identical key width, height and spacing. Print screen, Calculator, Brightness − and Brightness + follow Search in the existing order. The separate two-column bank and its oversized keys are removed. The current hold/tap/scroll handling, symbols and Consumer usages are unchanged.

Validation includes uniform rendered geometry at phone and desktop widths, existing input/scroll checks, phone and desktop screenshots, production Android compilation, APK update-signature/metadata verification and complete MSI payload comparison. The Android shutdown path is reviewed and its compiled notification action checked; a real notification tap on a connected phone is not claimed as tested on this build.
