# Mouse feasibility — assessed only

A separate Mouse mode can provide a relative trackpad and an on-screen cursor stick, both with adjustable sensitivity. The trackpad converts finger displacement to relative X/Y counts; the stick converts deflection to movement rate and stops at neutral. This is real HID mouse input and does not require a receiver companion where the host supports ordinary Bluetooth mice. It cannot create a cursor in games that ignore mouse input.

Android already accepts a composite HID descriptor in BluetoothHidDeviceAppSdpSettings. The API explicitly offers SUBCLASS1_COMBO for keyboard/mouse. An implementation would append a mouse input report and handle report lengths, neutral button releases and report/boot protocol behavior. Source: https://developer.android.com/reference/android/bluetooth/BluetoothHidDevice#SUBCLASS1_COMBO

Windows currently publishes a BLE HID Report Map using GattServiceProvider. A mouse extension would append a mouse collection, create its Report characteristic/reference and subscription/read state, extend the helper/C++ validation and include it in session teardown. Peripheral-mode support remains adapter/driver dependent. This is an engineering feasibility inference from our current publisher and the HOGP report mechanism, not a hardware-tested result. Sources: https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/HOGP_v1.0/out/en/index-en.html and https://learn.microsoft.com/en-us/uwp/api/windows.devices.bluetooth.genericattributeprofile.gattserviceprovider

Mouse packets are relative deltas. Their queued motion must be accumulated or split without losing movement; the current gamepad coalescer cannot simply replace them. Sensitivity scales movement/counts or stick speed; receiver acceleration also affects final cursor motion. Click/drag, scroll, lifecycle cancellation and neutral reports need tests. Hosts may require re-pairing after a HID report-map change.

The user requested assessment only. No descriptor, report ID, mouse UI or native mouse behavior has been changed in version 0.2.4.
