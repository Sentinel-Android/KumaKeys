# Settings on Android and Windows, based on 0.2.38

Adds the FTP Server-style Settings gear to the controller toolbar on both platforms. Settings contains Appearance (System, Light, Dark) and Open source licences. System follows the device appearance. Dark uses a black page background and matching dark cards and controls. The theme applies to the existing keyboard, mapping pages, dialogs and licences; custom fullscreen gamepad artwork and saved layout colours retain their configured colours.

The choice is saved separately from controller data: controller_appearance/theme in Android private preferences, and %LOCALAPPDATA%/DeviceController/appearance.txt on Windows. Changes apply immediately and survive app restart. Invalid saved values fall back to System; a failed write restores the last saved choice and shows an error. Concurrent appearance changes are saved in order.

The licence screen exposes the existing bundled Device Controller/Eden/Citra, Skyline/Strato MPL-2.0, DejaVu and Flutter dependency notices. The About action remains available.

This is based directly on the restored 0.2.38+40 source, using the next unused release identity 0.2.45+47 to permit updating previous test installations. It does not include the later companion/RFCOMM receiver, Shizuku, vJoy or own-driver work. Original Bluetooth services, HID descriptors, profiles, mappings and PC Test controls are retained.

Flutter analysis, the controller/widget suites and settings tests are run; APK and MSI are verified against their matching source and existing signing identity. Device Bluetooth behavior, native settings persistence on physical Windows/Android devices and installer use still require physical testing.
