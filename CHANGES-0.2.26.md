# 0.2.26+28 — Stable desktop page width

Windows-only update based on 0.2.25 source. Keep the user-confirmed working Android 0.2.25+27 APK.

The main Windows page previously used a maximum content width of 1,120 logical pixels for Gamepad and 760 for Keyboard. Switching tabs made the page narrow or widen inside the window. Both tabs now share the existing 1,120-pixel desktop maximum and remain responsive to the available window width.

Native window size, saved placement and DPI handling are retained. Switching tabs continues to neutralize gamepad input and release held keys. Bluetooth helpers, controller mappings, keyboard behavior and the phone layout are unchanged.

The existing Windows tab-switch regression check now verifies identical page bounds in both directions at 700, 1,200 and 1,600 logical-pixel window widths, while retaining its input-disarm checks. See build-environment receipts for the full test suite and MSI payload verification. A live Windows UI check remains a device test.
