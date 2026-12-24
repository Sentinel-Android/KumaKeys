# 0.2.19+21 — brightness controls

Adds Brightness − and Brightness + to Device controls in both apps, together beneath Print screen and Calculator. Existing button order, rounded key style, spacing, keyboard controls and the segmented Function keys / Device controls switch are retained.

The two buttons send standard HID Consumer display brightness decrement (0x70) and increment (0x6F) to the receiver. Existing consumer ownership bits are preserved; two high bits are appended, with matching Dart, Kotlin and C# validation/encoding. Press and release reuse the current key handling; unchanged consumer state is not repeatedly sent by the keyboard heartbeat. The consumer report remains 20 bytes with ten 16-bit usage slots. All keyboard, gamepad and consumer descriptors are unchanged, so no descriptor change is introduced into existing pairings.

0.2.18 connection controls and automatic PC-only hardware diagnostics remain unchanged. No new Android diagnostics or receiver-mode switches are added. The 0.2.18 packages remain available separately for the pending PC test.

Receiver OS/display support determines whether brightness changes. Windows' standard brightness keys normally target integrated laptop/tablet displays, and external monitors may ignore them. Android OEM policy may vary. Software checks verify encoding and UI interaction, not physical brightness behavior.

References:
- https://learn.microsoft.com/en-us/windows-hardware/drivers/hid/display-brightness-control
- https://android.googlesource.com/platform/frameworks/base/+/master/data/keyboards/Generic.kl
